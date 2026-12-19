using Dapper;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SporSalonu.Api.Data;
using SporSalonu.Api.Infrastructure;
using SporSalonu.Api.Models;

namespace SporSalonu.Api.Controllers;

[ApiController]
[Route("api/uyeler")]
[Authorize]
public class UyelerController : ControllerBase
{
    private readonly ISqlBaglantiFabrikasi _db;
    public UyelerController(ISqlBaglantiFabrikasi db) => _db = db;

    /// <summary>Üye listesi (ad, soyad, TC, e-posta, telefon ile arama). Yalnızca yönetici.</summary>
    [HttpGet]
    [Authorize(Roles = Roller.Yonetici)]
    public async Task<IEnumerable<UyeListeDto>> Listele([FromQuery] string? arama, [FromQuery] string? durum)
    {
        const string sql = @"
            SELECT u.uye_id, u.ad, u.soyad, u.tc_no, u.telefon, u.email, u.kayit_tarihi, u.durum,
                   v.paket_adi, v.son_bitis_tarihi, v.kalan_gun, v.uyelik_gecerli
            FROM dbo.UYE u
            JOIN dbo.vw_UyeAktifUyelik v ON v.uye_id = u.uye_id
            WHERE (@Arama IS NULL
                   OR u.ad + N' ' + u.soyad LIKE N'%' + @Arama + N'%'
                   OR u.tc_no LIKE @Arama + '%'
                   OR u.email LIKE N'%' + @Arama + N'%'
                   OR u.telefon LIKE N'%' + @Arama + N'%')
              AND (@Durum IS NULL OR u.durum = @Durum)
            ORDER BY u.kayit_tarihi DESC;";

        using var conn = _db.Olustur();
        return await conn.QueryAsync<UyeListeDto>(sql, new
        {
            Arama = string.IsNullOrWhiteSpace(arama) ? null : arama.Trim(),
            Durum = string.IsNullOrWhiteSpace(durum) ? null : durum
        });
    }

    /// <summary>Üyenin aktif üyeliği ve kalan gün sayısı (vw_UyeAktifUyelik).</summary>
    [HttpGet("{id:int}/durum")]
    public async Task<ActionResult<UyeDurumDto>> Durum(int id)
    {
        User.UyeErisiminiDogrula(id);
        using var conn = _db.Olustur();
        var durum = await conn.QuerySingleOrDefaultAsync<UyeDurumDto>(
            "SELECT * FROM dbo.vw_UyeAktifUyelik WHERE uye_id = @Id", new { Id = id });
        return durum ?? throw ApiHatasi.Bulunamadi("Üye bulunamadı.");
    }

    /// <summary>Üyenin ödeme geçmişi.</summary>
    [HttpGet("{id:int}/odemeler")]
    public async Task<IEnumerable<OdemeDto>> Odemeler(int id)
    {
        User.UyeErisiminiDogrula(id);
        const string sql = @"
            SELECT o.odeme_id, o.uyelik_id, p.paket_adi, o.tutar, o.odeme_tarihi, o.odeme_yontemi, o.durum,
                   m.baslangic_tarihi, m.bitis_tarihi
            FROM dbo.ODEME o
            JOIN dbo.UYELIK m        ON m.uyelik_id = o.uyelik_id
            JOIN dbo.UYELIK_PAKETI p ON p.paket_id  = m.paket_id
            WHERE o.uye_id = @Id
            ORDER BY o.odeme_tarihi DESC;";
        using var conn = _db.Olustur();
        return await conn.QueryAsync<OdemeDto>(sql, new { Id = id });
    }

    /// <summary>Üyenin ders kayıtları.</summary>
    [HttpGet("{id:int}/ders-kayitlari")]
    public async Task<IEnumerable<UyeDersKaydiDto>> DersKayitlari(int id)
    {
        User.UyeErisiminiDogrula(id);
        const string sql = @"
            SELECT k.kayit_id, k.program_id, v.ders_adi, v.antrenor_adi, v.gun_adi,
                   v.baslangic_saati, v.bitis_saati, v.salon_bolumu, k.durum, k.kayit_tarihi
            FROM dbo.DERS_KAYIT k
            JOIN dbo.vw_DersProgrami v ON v.program_id = k.program_id
            WHERE k.uye_id = @Id
            ORDER BY v.gun_sira, v.baslangic_saati;";
        using var conn = _db.Olustur();
        return await conn.QueryAsync<UyeDersKaydiDto>(sql, new { Id = id });
    }

    /// <summary>Üye son salon girişleri.</summary>
    [HttpGet("{id:int}/girisler")]
    public async Task<IEnumerable<SalonGirisDto>> Girisler(int id)
    {
        User.UyeErisiminiDogrula(id);
        const string sql = @"
            SELECT TOP (20) g.giris_id, g.uye_id, u.ad + N' ' + u.soyad AS ad_soyad,
                   g.giris_zamani, g.cikis_zamani, g.turnike_no
            FROM dbo.SALON_GIRIS g JOIN dbo.UYE u ON u.uye_id = g.uye_id
            WHERE g.uye_id = @Id
            ORDER BY g.giris_zamani DESC;";
        using var conn = _db.Olustur();
        return await conn.QueryAsync<SalonGirisDto>(sql, new { Id = id });
    }

    /// <summary>Üye hesap durumunu değiştir (Aktif / Pasif / Dondurulmus). Yalnızca yönetici.</summary>
    [HttpPut("{id:int}/durum")]
    [Authorize(Roles = Roller.Yonetici)]
    public async Task<IActionResult> DurumGuncelle(int id, UyeDurumGuncelleIstegi istek)
    {
        using var conn = _db.Olustur();
        var etkilenen = await conn.ExecuteAsync(
            "UPDATE dbo.UYE SET durum = @Durum WHERE uye_id = @Id", new { Id = id, istek.Durum });
        if (etkilenen == 0) throw ApiHatasi.Bulunamadi("Üye bulunamadı.");
        return NoContent();
    }
}

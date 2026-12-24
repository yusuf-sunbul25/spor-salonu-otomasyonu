using Dapper;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SporSalonu.Api.Data;
using SporSalonu.Api.Infrastructure;
using SporSalonu.Api.Models;
using SporSalonu.Api.Services;

namespace SporSalonu.Api.Controllers;

[ApiController]
[Authorize]
public class AntrenorController : ControllerBase
{
    private readonly ISqlBaglantiFabrikasi _db;
    public AntrenorController(ISqlBaglantiFabrikasi db) => _db = db;

    [HttpGet("api/antrenorler")]
    public async Task<IEnumerable<AntrenorDto>> Listele()
    {
        const string sql = @"
            SELECT a.antrenor_id, a.ad, a.soyad, a.uzmanlik_alani, a.telefon, a.email,
                   a.ise_giris_tarihi, a.aktif_mi,
                   (SELECT COUNT(*) FROM dbo.DERS_PROGRAMI p WHERE p.antrenor_id = a.antrenor_id) AS haftalik_seans
            FROM dbo.ANTRENOR a
            ORDER BY a.aktif_mi DESC, a.ad, a.soyad;";
        using var conn = _db.Olustur();
        return await conn.QueryAsync<AntrenorDto>(sql);
    }

    [HttpPost("api/antrenorler")]
    [Authorize(Roles = Roller.Yonetici)]
    public async Task<ActionResult<AntrenorDto>> Ekle(AntrenorIstegi istek)
    {
        SifrePolitikasi.DogrulaVeyaHataFirlat(istek.Sifre,
            new SifreBaglami(istek.Ad, istek.Soyad, istek.Email, Telefon: istek.Telefon));

        const string sql = @"
            INSERT INTO dbo.ANTRENOR (ad, soyad, uzmanlik_alani, telefon, email, sifre_hash)
            OUTPUT INSERTED.antrenor_id, INSERTED.ad, INSERTED.soyad, INSERTED.uzmanlik_alani, INSERTED.telefon,
                   INSERTED.email, INSERTED.ise_giris_tarihi, INSERTED.aktif_mi, 0 AS haftalik_seans
            VALUES (@Ad, @Soyad, @UzmanlikAlani, @Telefon, @Email, @SifreHash);";
        using var conn = _db.Olustur();
        var antrenor = await conn.QuerySingleAsync<AntrenorDto>(sql, new
        {
            Ad = istek.Ad.Trim(), Soyad = istek.Soyad.Trim(), istek.UzmanlikAlani, istek.Telefon,
            Email = istek.Email.Trim().ToLowerInvariant(),
            SifreHash = SifrePolitikasi.Hashle(istek.Sifre)
        });
        return Ok(antrenor);
    }

    /// <summary>
    /// Antrenörün haftalık dersleri ve her derse kayıtlı üyeler (yoklama listesi).
    /// İki sorgu tek seferde (QueryMultiple) çalıştırılıp C# tarafında gruplanır.
    /// </summary>
    [HttpGet("api/antrenor/{id:int}/derslerim")]
    [Authorize(Roles = Roller.YoneticiVeAntrenor)]
    public async Task<IEnumerable<AntrenorDersDto>> Derslerim(int id)
    {
        if (User.AntrenorMu() && User.KullaniciId() != id)
            throw ApiHatasi.Yasak("Yalnızca kendi derslerinizi görüntüleyebilirsiniz.");

        const string sql = @"
            SELECT * FROM dbo.vw_DersProgrami
            WHERE antrenor_id = @Id
            ORDER BY gun_sira, baslangic_saati;

            SELECT k.program_id, k.kayit_id, u.uye_id, u.ad, u.soyad, u.telefon, u.email, k.kayit_tarihi,
                   v.uyelik_gecerli, v.kalan_gun
            FROM dbo.DERS_KAYIT k
            JOIN dbo.DERS_PROGRAMI p     ON p.program_id = k.program_id
            JOIN dbo.UYE u               ON u.uye_id     = k.uye_id
            JOIN dbo.vw_UyeAktifUyelik v ON v.uye_id     = u.uye_id
            WHERE p.antrenor_id = @Id AND k.durum = N'Aktif'
            ORDER BY u.ad, u.soyad;";

        using var conn = _db.Olustur();
        using var sonuc = await conn.QueryMultipleAsync(sql, new { Id = id });
        var dersler = (await sonuc.ReadAsync<AntrenorDersDto>()).ToList();
        var uyeler = (await sonuc.ReadAsync<KayitliUyeDto>()).ToLookup(u => u.ProgramId);

        foreach (var d in dersler) d.Uyeler = uyeler[d.ProgramId].ToList();
        return dersler;
    }
}

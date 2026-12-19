using System.Data;
using Dapper;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SporSalonu.Api.Data;
using SporSalonu.Api.Infrastructure;
using SporSalonu.Api.Models;

namespace SporSalonu.Api.Controllers;

[ApiController]
public class PaketlerController : ControllerBase
{
    private readonly ISqlBaglantiFabrikasi _db;
    public PaketlerController(ISqlBaglantiFabrikasi db) => _db = db;

    /// <summary>Satıştaki paketler. Yönetici ?tumu=true ile pasif paketleri de görür.</summary>
    [HttpGet("api/paketler")]
    [AllowAnonymous]
    public async Task<IEnumerable<PaketDto>> Listele([FromQuery] bool tumu = false)
    {
        const string sql = @"
            SELECT p.paket_id, p.paket_adi, p.sure_gun, p.ucret, p.aciklama, p.aktif_mi,
                   (SELECT COUNT(*) FROM dbo.UYELIK u WHERE u.paket_id = p.paket_id) AS satis_adedi
            FROM dbo.UYELIK_PAKETI p
            WHERE (@Tumu = 1 OR p.aktif_mi = 1)
            ORDER BY p.sure_gun, p.ucret;";

        using var conn = _db.Olustur();
        var tumunuGoster = tumu && User.Identity?.IsAuthenticated == true && User.YoneticiMi();
        return await conn.QueryAsync<PaketDto>(sql, new { Tumu = tumunuGoster });
    }

    [HttpPost("api/paketler")]
    [Authorize(Roles = Roller.Yonetici)]
    public async Task<ActionResult<PaketDto>> Ekle(PaketIstegi istek)
    {
        const string sql = @"
            INSERT INTO dbo.UYELIK_PAKETI (paket_adi, sure_gun, ucret, aciklama, aktif_mi)
            OUTPUT INSERTED.paket_id, INSERTED.paket_adi, INSERTED.sure_gun, INSERTED.ucret,
                   INSERTED.aciklama, INSERTED.aktif_mi, 0 AS satis_adedi
            VALUES (@PaketAdi, @SureGun, @Ucret, @Aciklama, @AktifMi);";

        using var conn = _db.Olustur();
        var paket = await conn.QuerySingleAsync<PaketDto>(sql, istek);
        return CreatedAtAction(nameof(Listele), new { }, paket);
    }

    [HttpPut("api/paketler/{id:int}")]
    [Authorize(Roles = Roller.Yonetici)]
    public async Task<IActionResult> Guncelle(int id, PaketIstegi istek)
    {
        const string sql = @"
            UPDATE dbo.UYELIK_PAKETI
            SET paket_adi = @PaketAdi, sure_gun = @SureGun, ucret = @Ucret,
                aciklama = @Aciklama, aktif_mi = @AktifMi
            WHERE paket_id = @Id;";

        using var conn = _db.Olustur();
        var etkilenen = await conn.ExecuteAsync(sql, new
        {
            Id = id, istek.PaketAdi, istek.SureGun, istek.Ucret, istek.Aciklama, istek.AktifMi
        });
        if (etkilenen == 0) throw ApiHatasi.Bulunamadi("Paket bulunamadı.");
        return NoContent();
    }

    /// <summary>
    /// Üyelik satın alma / yenileme. sp_UyelikSatinAl prosedürü UYELIK + ODEME kayıtlarını
    /// tek bir transaction içinde oluşturur. Üye kendisi için, yönetici herhangi bir üye için satın alabilir.
    /// </summary>
    [HttpPost("api/uyelik/satin-al")]
    [Authorize(Roles = Roller.YoneticiVeUye)]
    public async Task<ActionResult<SatinAlmaSonucu>> SatinAl(UyelikSatinAlIstegi istek)
    {
        int uyeId;
        if (User.UyeMi()) uyeId = User.KullaniciId();
        else uyeId = istek.UyeId ?? throw ApiHatasi.Gecersiz("Satış yapılacak üyeyi seçiniz.");

        var p = new DynamicParameters();
        p.Add("@uye_id", uyeId);
        p.Add("@paket_id", istek.PaketId);
        p.Add("@odeme_yontemi", istek.OdemeYontemi);
        p.Add("@baslangic_tarihi", istek.BaslangicTarihi?.Date, DbType.Date);

        using var conn = _db.Olustur();
        // SP içindeki THROW 5002x hataları -> middleware -> 400/404 Türkçe mesaj
        var sonuc = await conn.QuerySingleAsync<SatinAlmaSonucu>(
            "dbo.sp_UyelikSatinAl", p, commandType: CommandType.StoredProcedure);
        return Ok(sonuc);
    }
}

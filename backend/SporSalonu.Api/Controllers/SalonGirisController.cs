using Dapper;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using SporSalonu.Api.Data;
using SporSalonu.Api.Infrastructure;
using SporSalonu.Api.Middleware;
using SporSalonu.Api.Models;

namespace SporSalonu.Api.Controllers;

/// <summary>Turnike / salon giriş işlemleri.</summary>
[ApiController]
[Route("api/salon-giris")]
[Authorize]
public class SalonGirisController : ControllerBase
{
    private readonly ISqlBaglantiFabrikasi _db;
    public SalonGirisController(ISqlBaglantiFabrikasi db) => _db = db;

    /// <summary>
    /// Turnikeden giriş. Üyelik kontrolü SQL tarafında trg_SalonGiris_UyelikKontrol trigger'ı ile yapılır.
    /// Trigger THROW 50001/50002 fırlatırsa istemciye 403 + trigger'ın Türkçe mesajı döner.
    /// Yönetici (resepsiyon) Üye ID / TC / e-posta ile, üye ise kendisi için giriş yapar.
    /// </summary>
    [HttpPost]
    [Authorize(Roles = Roller.YoneticiVeUye)]
    public async Task<ActionResult<GirisSonucuDto>> GirisYap(SalonGirisIstegi istek)
    {
        using var conn = _db.Olustur();

        int uyeId = User.UyeMi() ? User.KullaniciId() : await UyeBul(conn, istek.Anahtar);
        var uye = await conn.QuerySingleAsync<UyeDurumDto>(
            "SELECT * FROM dbo.vw_UyeAktifUyelik WHERE uye_id = @Id", new { Id = uyeId });

        (int GirisId, DateTime GirisZamani) giris;
        try
        {
            // Not: Tabloda trigger olduğu için OUTPUT yerine SCOPE_IDENTITY() kullanılır
            giris = await conn.QuerySingleAsync<(int, DateTime)>(@"
                INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (@UyeId, @TurnikeNo);
                SELECT giris_id, giris_zamani FROM dbo.SALON_GIRIS WHERE giris_id = SCOPE_IDENTITY();",
                new { UyeId = uyeId, istek.TurnikeNo });
        }
        catch (SqlException ex)
        {
            // Trigger hatasını üye bilgisiyle zenginleştirip turnike ekranına gönder
            var (durum, mesaj, kod) = HataYonetimiMiddleware.SqlHatasiniCevir(ex);
            var sonBitis = await conn.ExecuteScalarAsync<DateTime?>(
                "SELECT MAX(bitis_tarihi) FROM dbo.UYELIK WHERE uye_id = @Id", new { Id = uyeId });
            throw new ApiHatasi(durum, mesaj, kod, new
            {
                uye.UyeId,
                AdSoyad = $"{uye.Ad} {uye.Soyad}",
                uye.UyeDurum,
                SonUyelikBitis = sonBitis
            });
        }

        return Ok(new GirisSonucuDto
        {
            GirisId = giris.GirisId,
            GirisZamani = giris.GirisZamani,
            Mesaj = $"Hoş geldin {uye.Ad}! Üyeliğinin bitmesine {uye.KalanGun} gün var.",
            Uye = uye
        });
    }

    /// <summary>Salondan çıkış (son açık girişi kapatır).</summary>
    [HttpPost("{girisId:int}/cikis")]
    [Authorize(Roles = Roller.YoneticiVeUye)]
    public async Task<IActionResult> CikisYap(int girisId)
    {
        using var conn = _db.Olustur();
        var etkilenen = await conn.ExecuteAsync(@"
            UPDATE dbo.SALON_GIRIS SET cikis_zamani = dbo.fn_Simdi()
            WHERE giris_id = @Id AND cikis_zamani IS NULL AND (@UyeId IS NULL OR uye_id = @UyeId);",
            new { Id = girisId, UyeId = User.UyeMi() ? User.KullaniciId() : (int?)null });
        if (etkilenen == 0) throw ApiHatasi.Bulunamadi("Açık giriş kaydı bulunamadı.");
        return Ok(new { mesaj = "Çıkış kaydedildi." });
    }

    /// <summary>Son turnike hareketleri.</summary>
    [HttpGet("son-girisler")]
    [Authorize(Roles = Roller.Yonetici)]
    public async Task<IEnumerable<SalonGirisDto>> SonGirisler([FromQuery] int adet = 20)
    {
        const string sql = @"
            SELECT TOP (@Adet) g.giris_id, g.uye_id, u.ad + N' ' + u.soyad AS ad_soyad,
                   g.giris_zamani, g.cikis_zamani, g.turnike_no
            FROM dbo.SALON_GIRIS g
            JOIN dbo.UYE u ON u.uye_id = g.uye_id
            ORDER BY g.giris_zamani DESC, g.giris_id DESC;";
        using var conn = _db.Olustur();
        return await conn.QueryAsync<SalonGirisDto>(sql, new { Adet = Math.Clamp(adet, 1, 200) });
    }

    /// <summary>Anahtar: sayı ise üye ID, 11 hane ise TC, '@' içeriyorsa e-posta.</summary>
    private static async Task<int> UyeBul(System.Data.IDbConnection conn, string? anahtar)
    {
        anahtar = anahtar?.Trim();
        if (string.IsNullOrEmpty(anahtar)) throw ApiHatasi.Gecersiz("Üye ID, TC kimlik no veya e-posta giriniz.");

        string sql;
        object param;
        if (anahtar.Contains('@'))
        { sql = "SELECT uye_id FROM dbo.UYE WHERE email = @A"; param = new { A = anahtar }; }
        else if (anahtar.Length == 11 && anahtar.All(char.IsDigit))
        { sql = "SELECT uye_id FROM dbo.UYE WHERE tc_no = @A"; param = new { A = anahtar }; }
        else if (int.TryParse(anahtar, out var id))
        { sql = "SELECT uye_id FROM dbo.UYE WHERE uye_id = @A"; param = new { A = id }; }
        else throw ApiHatasi.Gecersiz("Geçersiz anahtar. Üye ID, 11 haneli TC veya e-posta giriniz.");

        return await conn.ExecuteScalarAsync<int?>(sql, param)
               ?? throw ApiHatasi.Bulunamadi("Bu bilgilere sahip bir üye bulunamadı.");
    }
}

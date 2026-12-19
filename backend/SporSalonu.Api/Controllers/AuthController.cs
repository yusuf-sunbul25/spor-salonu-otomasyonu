using Dapper;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SporSalonu.Api.Data;
using SporSalonu.Api.Infrastructure;
using SporSalonu.Api.Models;
using SporSalonu.Api.Services;

namespace SporSalonu.Api.Controllers;

[ApiController]
[Route("api/auth")]
public class AuthController : ControllerBase
{
    private readonly ISqlBaglantiFabrikasi _db;
    private readonly ITokenServisi _token;

    public AuthController(ISqlBaglantiFabrikasi db, ITokenServisi token)
    {
        _db = db;
        _token = token;
    }

    /// <summary>Üye, Antrenör veya Yönetici girişi. Rol hangi tabloda arama yapılacağını belirler.</summary>
    [HttpPost("login")]
    [AllowAnonymous]
    public async Task<ActionResult<GirisYaniti>> Login(GirisIstegi istek)
    {
        var sql = istek.Rol switch
        {
            Roller.Uye => @"SELECT uye_id AS Id, ad, soyad, email, sifre_hash,
                                   CAST(CASE WHEN durum <> N'Pasif' THEN 1 ELSE 0 END AS BIT) AS Aktif, durum
                            FROM dbo.UYE WHERE email = @Email",
            Roller.Antrenor => @"SELECT antrenor_id AS Id, ad, soyad, email, sifre_hash, aktif_mi AS Aktif
                                 FROM dbo.ANTRENOR WHERE email = @Email",
            _ => @"SELECT yonetici_id AS Id, ad, soyad, email, sifre_hash, aktif_mi AS Aktif
                   FROM dbo.YONETICI WHERE email = @Email"
        };

        using var conn = _db.Olustur();
        var kayit = await conn.QuerySingleOrDefaultAsync<KimlikSatiri>(sql, new { Email = istek.Email.Trim() });

        // Kullanıcı yoksa da hash doğrulama yapılarak zamanlama farkı azaltılır
        var hash = kayit?.SifreHash ?? "$2a$10$0000000000000000000000000000000000000000000000000000";
        var sifreDogru = SifreDogrula(istek.Sifre, hash);

        if (kayit is null || !sifreDogru)
            throw new ApiHatasi(401, "E-posta, şifre veya rol hatalı.");
        if (!kayit.Aktif)
            throw new ApiHatasi(403, "Hesabınız pasif durumda. Lütfen resepsiyonla iletişime geçin.");

        return _token.TokenUret(new KullaniciBilgisi(kayit.Id, kayit.Ad, kayit.Soyad, kayit.Email, istek.Rol));
    }

    /// <summary>Yeni üye kaydı. Şifre BCrypt ile hash'lenip saklanır. Kayıt sonrası otomatik giriş token'ı döner.</summary>
    [HttpPost("register-uye")]
    [AllowAnonymous]
    public async Task<ActionResult<GirisYaniti>> RegisterUye(UyeKayitIstegi istek)
    {
        const string sql = @"
            INSERT INTO dbo.UYE (ad, soyad, tc_no, telefon, email, dogum_tarihi, sifre_hash)
            OUTPUT INSERTED.uye_id
            VALUES (@Ad, @Soyad, @TcNo, @Telefon, @Email, @DogumTarihi, @SifreHash);";

        using var conn = _db.Olustur();
        // UNIQUE (email / tc_no) ihlali -> SqlException 2627 -> middleware 409 + Türkçe mesaj
        var uyeId = await conn.ExecuteScalarAsync<int>(sql, new
        {
            Ad = istek.Ad.Trim(),
            Soyad = istek.Soyad.Trim(),
            istek.TcNo,
            Telefon = string.IsNullOrWhiteSpace(istek.Telefon) ? null : istek.Telefon.Trim(),
            Email = istek.Email.Trim().ToLowerInvariant(),
            DogumTarihi = istek.DogumTarihi?.Date,
            SifreHash = BCrypt.Net.BCrypt.HashPassword(istek.Sifre, workFactor: 10)
        });

        var yanit = _token.TokenUret(new KullaniciBilgisi(uyeId, istek.Ad.Trim(), istek.Soyad.Trim(),
            istek.Email.Trim().ToLowerInvariant(), Roller.Uye));
        return Created($"/api/uyeler/{uyeId}/durum", yanit);
    }

    /// <summary>Token'daki kullanıcı bilgisi (sayfa yenilemede oturum kontrolü için).</summary>
    [HttpGet("ben")]
    [Authorize]
    public IActionResult Ben() => Ok(new
    {
        id = User.KullaniciId(),
        rol = User.Rol(),
        adSoyad = User.Identity?.Name
    });

    private static bool SifreDogrula(string sifre, string hash)
    {
        try { return BCrypt.Net.BCrypt.Verify(sifre, hash); }
        catch (BCrypt.Net.SaltParseException) { return false; }
    }
}

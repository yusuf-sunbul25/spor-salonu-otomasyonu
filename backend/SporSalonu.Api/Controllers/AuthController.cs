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
        var hash = kayit?.SifreHash ?? SahteHash;
        var sifreDogru = SifreDogrula(istek.Sifre, hash);

        if (kayit is null || !sifreDogru)
            throw new ApiHatasi(401, "E-posta, şifre veya rol hatalı.");
        if (!kayit.Aktif)
            throw new ApiHatasi(403, "Hesabınız pasif durumda. Lütfen resepsiyonla iletişime geçin.");

        // Eski düşük maliyetli (ör. cost 10) hash'ler başarılı girişte cost 12 ile yenilenir
        if (SifrePolitikasi.YenidenHashGerekli(kayit.SifreHash))
        {
            var guncelle = istek.Rol switch
            {
                Roller.Uye => "UPDATE dbo.UYE SET sifre_hash = @Hash WHERE uye_id = @Id",
                Roller.Antrenor => "UPDATE dbo.ANTRENOR SET sifre_hash = @Hash WHERE antrenor_id = @Id",
                _ => "UPDATE dbo.YONETICI SET sifre_hash = @Hash WHERE yonetici_id = @Id"
            };
            await conn.ExecuteAsync(guncelle, new { Hash = SifrePolitikasi.Hashle(istek.Sifre), kayit.Id });
        }

        return _token.TokenUret(new KullaniciBilgisi(kayit.Id, kayit.Ad, kayit.Soyad, kayit.Email, istek.Rol));
    }

    /// <summary>
    /// Yeni üye kaydı. Şifre önce parola politikasından geçer (ad, TC, doğum yılı vb. içeremez),
    /// ardından BCrypt (cost 12, tuzlu) ile hash'lenip saklanır. Kayıt sonrası otomatik giriş token'ı döner.
    /// </summary>
    [HttpPost("register-uye")]
    [AllowAnonymous]
    public async Task<ActionResult<GirisYaniti>> RegisterUye(UyeKayitIstegi istek)
    {
        SifrePolitikasi.DogrulaVeyaHataFirlat(istek.Sifre,
            new SifreBaglami(istek.Ad, istek.Soyad, istek.Email, istek.TcNo, istek.DogumTarihi, istek.Telefon));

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
            SifreHash = SifrePolitikasi.Hashle(istek.Sifre)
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

    // Kullanıcı bulunamadığında da aynı maliyette doğrulama yapılsın diye geçerli formatta sahte hash
    private static readonly string SahteHash = SifrePolitikasi.Hashle(Guid.NewGuid().ToString());

    private static bool SifreDogrula(string sifre, string hash)
    {
        try { return BCrypt.Net.BCrypt.Verify(sifre, hash); }
        catch (BCrypt.Net.SaltParseException) { return false; }
    }
}

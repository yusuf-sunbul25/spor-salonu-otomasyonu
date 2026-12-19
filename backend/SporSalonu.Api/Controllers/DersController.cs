using Dapper;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SporSalonu.Api.Data;
using SporSalonu.Api.Infrastructure;
using SporSalonu.Api.Models;

namespace SporSalonu.Api.Controllers;

/// <summary>Ders tanımları, haftalık ders programı ve ders kayıtları.</summary>
[ApiController]
[Authorize]
public class DersController : ControllerBase
{
    private static readonly string[] Gunler =
        ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"];

    private readonly ISqlBaglantiFabrikasi _db;
    public DersController(ISqlBaglantiFabrikasi db) => _db = db;

    // ------------------------------------------------------------ DERSLER
    [HttpGet("api/dersler")]
    [AllowAnonymous]
    public async Task<IEnumerable<DersDto>> Dersler()
    {
        using var conn = _db.Olustur();
        return await conn.QueryAsync<DersDto>(
            "SELECT ders_id, ders_adi, kategori, aciklama, varsayilan_kontenjan, sure_dakika FROM dbo.DERS ORDER BY ders_adi");
    }

    [HttpPost("api/dersler")]
    [Authorize(Roles = Roller.Yonetici)]
    public async Task<ActionResult<DersDto>> DersEkle(DersIstegi istek)
    {
        const string sql = @"
            INSERT INTO dbo.DERS (ders_adi, kategori, aciklama, varsayilan_kontenjan, sure_dakika)
            OUTPUT INSERTED.ders_id, INSERTED.ders_adi, INSERTED.kategori, INSERTED.aciklama,
                   INSERTED.varsayilan_kontenjan, INSERTED.sure_dakika
            VALUES (@DersAdi, @Kategori, @Aciklama, @VarsayilanKontenjan, @SureDakika);";
        using var conn = _db.Olustur();
        return Ok(await conn.QuerySingleAsync<DersDto>(sql, istek));
    }

    // ------------------------------------------------------------ DERS PROGRAMI
    /// <summary>Haftalık program. ?gun=Salı ve/veya ?antrenorId=2 ile filtrelenebilir.</summary>
    [HttpGet("api/program")]
    public async Task<IEnumerable<ProgramDto>> Program([FromQuery] string? gun, [FromQuery] int? antrenorId)
    {
        const string sql = @"
            SELECT v.*,
                   CAST(CASE WHEN @UyeId IS NOT NULL AND EXISTS (
                            SELECT 1 FROM dbo.DERS_KAYIT k
                            WHERE k.program_id = v.program_id AND k.uye_id = @UyeId AND k.durum = N'Aktif')
                        THEN 1 ELSE 0 END AS BIT) AS benim_kaydim
            FROM dbo.vw_DersProgrami v
            WHERE (@Gun IS NULL OR v.gun_adi = @Gun)
              AND (@AntrenorId IS NULL OR v.antrenor_id = @AntrenorId)
            ORDER BY v.gun_sira, v.baslangic_saati;";

        using var conn = _db.Olustur();
        return await conn.QueryAsync<ProgramDto>(sql, new
        {
            Gun = string.IsNullOrWhiteSpace(gun) ? null : gun,
            AntrenorId = antrenorId,
            UyeId = User.UyeMi() ? User.KullaniciId() : (int?)null
        });
    }

    /// <summary>Programa yeni seans ekle. Antrenör yalnızca kendi adına ekleyebilir.</summary>
    [HttpPost("api/program")]
    [Authorize(Roles = Roller.YoneticiVeAntrenor)]
    public async Task<ActionResult<ProgramDto>> ProgramEkle(ProgramIstegi istek)
    {
        if (!Gunler.Contains(istek.GunAdi))
            throw ApiHatasi.Gecersiz("Gün adı Pazartesi ... Pazar olmalıdır.");
        if (!TimeSpan.TryParse(istek.BaslangicSaati, out var bas) || !TimeSpan.TryParse(istek.BitisSaati, out var bit))
            throw ApiHatasi.Gecersiz("Saatler SS:dd biçiminde olmalıdır (örn. 18:30).");

        var antrenorId = User.AntrenorMu()
            ? User.KullaniciId()
            : istek.AntrenorId ?? throw ApiHatasi.Gecersiz("Antrenör seçiniz.");

        // Kontenjan boşsa dersin varsayılan kontenjanı kullanılır (ISNULL)
        const string sql = @"
            INSERT INTO dbo.DERS_PROGRAMI (ders_id, antrenor_id, salon_bolumu, gun_adi, baslangic_saati, bitis_saati, kontenjan)
            OUTPUT INSERTED.program_id
            SELECT @DersId, @AntrenorId, @SalonBolumu, @GunAdi, @Bas, @Bit, ISNULL(@Kontenjan, d.varsayilan_kontenjan)
            FROM dbo.DERS d WHERE d.ders_id = @DersId;";

        using var conn = _db.Olustur();
        var programId = await conn.ExecuteScalarAsync<int?>(sql, new
        {
            istek.DersId, AntrenorId = antrenorId, SalonBolumu = istek.SalonBolumu.Trim(),
            istek.GunAdi, Bas = bas, Bit = bit, istek.Kontenjan
        }) ?? throw ApiHatasi.Bulunamadi("Ders bulunamadı.");

        var eklenen = await conn.QuerySingleAsync<ProgramDto>(
            "SELECT * FROM dbo.vw_DersProgrami WHERE program_id = @Id", new { Id = programId });
        return Created($"/api/program/{programId}", eklenen);
    }

    [HttpDelete("api/program/{id:int}")]
    [Authorize(Roles = Roller.YoneticiVeAntrenor)]
    public async Task<IActionResult> ProgramSil(int id)
    {
        using var conn = _db.Olustur();
        // Antrenör yalnızca kendi seansını silebilir
        var etkilenen = await conn.ExecuteAsync(
            "DELETE FROM dbo.DERS_PROGRAMI WHERE program_id = @Id AND (@AntrenorId IS NULL OR antrenor_id = @AntrenorId)",
            new { Id = id, AntrenorId = User.AntrenorMu() ? User.KullaniciId() : (int?)null });
        if (etkilenen == 0) throw ApiHatasi.Bulunamadi("Ders programı bulunamadı.");
        return NoContent();
    }

    // ------------------------------------------------------------ DERS KAYIT
    /// <summary>
    /// Derse kayıt. Kontenjan ve aktif üyelik kontrolü SQL tarafında trg_DersKayit_KontenjanKontrol
    /// trigger'ı ile yapılır; trigger'ın THROW ettiği hata middleware'de HTTP 400'e çevrilir.
    /// Daha önce iptal edilmiş kayıt varsa yeniden 'Aktif'e çekilir (trigger UPDATE'te de çalışır).
    /// </summary>
    [HttpPost("api/ders-kayit")]
    [Authorize(Roles = Roller.YoneticiVeUye)]
    public async Task<IActionResult> DersKayit(DersKayitIstegi istek)
    {
        var uyeId = User.UyeMi()
            ? User.KullaniciId()
            : istek.UyeId ?? throw ApiHatasi.Gecersiz("Kayıt yapılacak üyeyi seçiniz.");

        const string sql = @"
            SET XACT_ABORT ON;
            BEGIN TRANSACTION;
                DECLARE @mevcut NVARCHAR(10) =
                    (SELECT durum FROM dbo.DERS_KAYIT WITH (UPDLOCK, HOLDLOCK)
                     WHERE program_id = @ProgramId AND uye_id = @UyeId);

                IF @mevcut = N'Aktif'
                BEGIN
                    ROLLBACK TRANSACTION;
                    SELECT CAST(-1 AS INT);  -- zaten kayıtlı
                    RETURN;
                END;

                IF @mevcut = N'Iptal'
                    UPDATE dbo.DERS_KAYIT
                    SET durum = N'Aktif', kayit_tarihi = dbo.fn_Simdi()
                    WHERE program_id = @ProgramId AND uye_id = @UyeId;
                ELSE
                    INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (@ProgramId, @UyeId);
            COMMIT TRANSACTION;
            SELECT kayit_id FROM dbo.DERS_KAYIT WHERE program_id = @ProgramId AND uye_id = @UyeId;";

        using var conn = _db.Olustur();
        var kayitId = await conn.ExecuteScalarAsync<int>(sql, new { istek.ProgramId, UyeId = uyeId });
        if (kayitId == -1) throw new ApiHatasi(409, "Bu derse zaten kayıtlısınız.");

        return Ok(new { kayitId, mesaj = "Derse kaydınız oluşturuldu." });
    }

    /// <summary>Ders kaydını iptal et (durum = 'Iptal').</summary>
    [HttpDelete("api/ders-kayit/{programId:int}")]
    [Authorize(Roles = Roller.YoneticiVeUye)]
    public async Task<IActionResult> DersKayitIptal(int programId, [FromQuery] int? uyeId)
    {
        var hedefUye = User.UyeMi()
            ? User.KullaniciId()
            : uyeId ?? throw ApiHatasi.Gecersiz("Üye seçiniz.");

        using var conn = _db.Olustur();
        var etkilenen = await conn.ExecuteAsync(@"
            UPDATE dbo.DERS_KAYIT SET durum = N'Iptal'
            WHERE program_id = @ProgramId AND uye_id = @UyeId AND durum = N'Aktif';",
            new { ProgramId = programId, UyeId = hedefUye });
        if (etkilenen == 0) throw ApiHatasi.Bulunamadi("Aktif ders kaydı bulunamadı.");
        return Ok(new { mesaj = "Ders kaydınız iptal edildi." });
    }
}

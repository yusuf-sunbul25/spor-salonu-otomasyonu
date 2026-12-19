using System.Data;
using Dapper;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SporSalonu.Api.Data;
using SporSalonu.Api.Infrastructure;
using SporSalonu.Api.Models;

namespace SporSalonu.Api.Controllers;

/// <summary>Yönetici raporları. Tüm hesaplamalar SQL tarafında (VIEW / Stored Procedure).</summary>
[ApiController]
[Route("api/raporlar")]
[Authorize(Roles = Roller.Yonetici)]
public class RaporlarController : ControllerBase
{
    private readonly ISqlBaglantiFabrikasi _db;
    public RaporlarController(ISqlBaglantiFabrikasi db) => _db = db;

    /// <summary>sp_AylikGelirRaporu: 1. sonuç kümesi aylık özet, 2. sonuç kümesi paket dağılımı.</summary>
    [HttpGet("aylik-gelir")]
    public async Task<AylikGelirRaporu> AylikGelir([FromQuery] int? yil, [FromQuery] int? ay)
    {
        using var conn = _db.Olustur();
        using var sonuc = await conn.QueryMultipleAsync("dbo.sp_AylikGelirRaporu",
            new { yil, ay }, commandType: CommandType.StoredProcedure);

        var ozet = (await sonuc.ReadAsync<AylikGelirOzetDto>()).ToList();
        var paketler = (await sonuc.ReadAsync<PaketGelirDto>()).ToList();
        return new AylikGelirRaporu(ozet, paketler);
    }

    /// <summary>vw_EnDoluDersler: seans bazında doluluk, en doludan en boşa.</summary>
    [HttpGet("en-dolu-dersler")]
    public async Task<IEnumerable<DolulukDto>> EnDoluDersler([FromQuery] int? ilk)
    {
        const string sql = @"
            SELECT TOP (@Ilk) * FROM dbo.vw_EnDoluDersler
            ORDER BY doluluk_sirasi, ders_adi;";
        using var conn = _db.Olustur();
        return await conn.QueryAsync<DolulukDto>(sql, new { Ilk = ilk ?? 1000 });
    }

    /// <summary>vw_DersBazliDoluluk: dersin tüm seansları birlikte.</summary>
    [HttpGet("ders-bazli-doluluk")]
    public async Task<IEnumerable<DersBazliDolulukDto>> DersBazli()
    {
        using var conn = _db.Olustur();
        return await conn.QueryAsync<DersBazliDolulukDto>(
            "SELECT * FROM dbo.vw_DersBazliDoluluk ORDER BY doluluk_orani DESC, toplam_kayit DESC");
    }

    /// <summary>Dashboard KPI'ları (tek round-trip, çoklu sonuç kümesi).</summary>
    [HttpGet("ozet")]
    public async Task<OzetDto> Ozet()
    {
        const string sql = @"
            DECLARE @bugun DATE = CAST(dbo.fn_Simdi() AS DATE);
            DECLARE @ayBasi DATE = DATEFROMPARTS(YEAR(@bugun), MONTH(@bugun), 1);
            DECLARE @gecenAyBasi DATE = DATEADD(MONTH, -1, @ayBasi);

            SELECT
                (SELECT COUNT(*) FROM dbo.vw_UyeAktifUyelik WHERE uyelik_gecerli = 1)        AS aktif_uye_sayisi,
                (SELECT COUNT(*) FROM dbo.UYE)                                              AS toplam_uye_sayisi,
                (SELECT COUNT(*) FROM dbo.SALON_GIRIS
                  WHERE giris_zamani >= @bugun AND giris_zamani < DATEADD(DAY, 1, @bugun))   AS bugunku_giris_sayisi,
                (SELECT COUNT(*) FROM dbo.SALON_GIRIS
                  WHERE giris_zamani >= @bugun AND cikis_zamani IS NULL)                     AS su_an_salondaki,
                (SELECT ISNULL(SUM(tutar), 0) FROM dbo.ODEME
                  WHERE durum = N'Tamamlandi' AND odeme_tarihi >= @ayBasi)                   AS bu_ay_gelir,
                (SELECT ISNULL(SUM(tutar), 0) FROM dbo.ODEME
                  WHERE durum = N'Tamamlandi' AND odeme_tarihi >= @gecenAyBasi
                    AND odeme_tarihi < @ayBasi)                                              AS gecen_ay_gelir;

            SELECT TOP (1) * FROM dbo.vw_DersBazliDoluluk ORDER BY toplam_kayit DESC, doluluk_orani DESC;

            SELECT * FROM dbo.vw_SuresiYaklasanUyelikler ORDER BY kalan_gun, ad;";

        using var conn = _db.Olustur();
        using var sonuc = await conn.QueryMultipleAsync(sql);
        var ozet = await sonuc.ReadSingleAsync<OzetDto>();
        ozet.EnPopulerDers = await sonuc.ReadSingleOrDefaultAsync<DersBazliDolulukDto>();
        ozet.SuresiYaklasanlar = (await sonuc.ReadAsync<SuresiYaklasanDto>()).ToList();
        return ozet;
    }
}

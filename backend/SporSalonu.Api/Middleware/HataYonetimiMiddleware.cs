using System.Text.Encodings.Web;
using System.Text.Json;
using Microsoft.Data.SqlClient;
using SporSalonu.Api.Infrastructure;

namespace SporSalonu.Api.Middleware;

/// <summary>
/// Merkezi hata yönetimi.
///  - ApiHatasi            -> kendi durum kodu ve mesajı
///  - SqlException 50001+  -> Trigger / Stored Procedure'ün THROW ettiği iş kuralı hatası (Türkçe mesaj aynen iletilir)
///  - SqlException 2627/2601 (UNIQUE), 547 (CHECK / FK) -> kısıt adına göre anlaşılır Türkçe mesaj
///  - Bağlantı hataları   -> 503
/// Yanıt biçimi: { "hata": "...", "kod": 50001, "durum": 403, "detay": {...} }
/// </summary>
public class HataYonetimiMiddleware
{
    private readonly RequestDelegate _next;
    private readonly ILogger<HataYonetimiMiddleware> _logger;

    // Trigger / SP hata kodu -> HTTP durum kodu
    private static readonly Dictionary<int, int> IsKuraliDurumKodlari = new()
    {
        [50001] = StatusCodes.Status403Forbidden,  // üyelik süresi dolmuş -> turnike engeli
        [50002] = StatusCodes.Status403Forbidden,  // üye pasif / dondurulmuş
        [50003] = StatusCodes.Status400BadRequest, // gelecek tarihli giriş
        [50004] = StatusCodes.Status409Conflict,   // üye zaten salonda
        [50010] = StatusCodes.Status400BadRequest, // kontenjan dolu
        [50011] = StatusCodes.Status400BadRequest, // aktif üyelik yok -> derse kayıt yok
        [50020] = StatusCodes.Status404NotFound,   // üye bulunamadı
        [50021] = StatusCodes.Status400BadRequest,
        [50022] = StatusCodes.Status400BadRequest,
        [50023] = StatusCodes.Status400BadRequest,
        [50024] = StatusCodes.Status400BadRequest,
    };

    // Kısıt adı -> kullanıcı dostu mesaj
    private static readonly Dictionary<string, string> KisitMesajlari = new(StringComparer.OrdinalIgnoreCase)
    {
        ["UQ_UYE_email"] = "Bu e-posta adresiyle kayıtlı bir üye zaten var.",
        ["UQ_UYE_tc"] = "Bu TC kimlik numarasıyla kayıtlı bir üye zaten var.",
        ["UQ_ANTRENOR_email"] = "Bu e-posta adresiyle kayıtlı bir antrenör zaten var.",
        ["UQ_YONETICI_email"] = "Bu e-posta adresiyle kayıtlı bir yönetici zaten var.",
        ["UQ_PAKET_adi"] = "Bu isimde bir üyelik paketi zaten var.",
        ["UQ_DERS_adi"] = "Bu isimde bir ders zaten tanımlı.",
        ["UQ_KAYIT_program_uye"] = "Bu derse zaten kayıtlısınız.",
        ["UQ_PROGRAM_antrenor_zaman"] = "Antrenörün aynı gün ve saatte başka bir dersi var.",
        ["UQ_PROGRAM_salon_zaman"] = "Bu salon bölümü aynı gün ve saatte dolu.",
        ["CK_UYE_tc"] = "TC kimlik numarası 11 haneli olmalı ve 0 ile başlamamalıdır.",
        ["CK_UYE_email"] = "Geçerli bir e-posta adresi giriniz.",
        ["CK_ANTRENOR_email"] = "Geçerli bir e-posta adresi giriniz.",
        ["CK_UYE_durum"] = "Üye durumu Aktif, Pasif veya Dondurulmus olmalıdır.",
        ["CK_PAKET_ucret"] = "Paket ücreti 0'dan büyük olmalıdır.",
        ["CK_PAKET_sure"] = "Paket süresi 0'dan büyük olmalıdır.",
        ["CK_PROGRAM_saat"] = "Bitiş saati başlangıç saatinden sonra olmalıdır.",
        ["CK_PROGRAM_kontenjan"] = "Kontenjan 0'dan büyük olmalıdır.",
        ["CK_PROGRAM_gun"] = "Geçersiz gün adı.",
        ["CK_DERS_kontenjan"] = "Varsayılan kontenjan 0'dan büyük olmalıdır.",
        ["CK_DERS_sure"] = "Ders süresi 10-240 dakika arasında olmalıdır.",
        ["CK_UYELIK_tarih"] = "Üyelik bitiş tarihi başlangıçtan sonra olmalıdır.",
        ["FK_PROGRAM_DERS"] = "Seçilen ders bulunamadı.",
        ["FK_PROGRAM_ANTRENOR"] = "Seçilen antrenör bulunamadı.",
        ["FK_KAYIT_PROGRAM"] = "Ders programı bulunamadı.",
        ["FK_KAYIT_UYE"] = "Üye bulunamadı.",
        ["FK_GIRIS_UYE"] = "Üye bulunamadı.",
        ["FK_UYELIK_PAKET"] = "Bu paket satılmış üyeliklerde kullanıldığı için silinemez.",
    };

    private static readonly JsonSerializerOptions JsonAyar = new(JsonSerializerDefaults.Web)
    {
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping // Türkçe karakterler kaçışsız yazılsın
    };

    public HataYonetimiMiddleware(RequestDelegate next, ILogger<HataYonetimiMiddleware> logger)
    {
        _next = next;
        _logger = logger;
    }

    public async Task InvokeAsync(HttpContext context)
    {
        try
        {
            await _next(context);
        }
        catch (ApiHatasi ex)
        {
            await YazAsync(context, ex.DurumKodu, ex.Message, ex.HataKodu, ex.Detay);
        }
        catch (SqlException ex)
        {
            var (durum, mesaj, kod) = SqlHatasiniCevir(ex);
            if (durum >= 500) _logger.LogError(ex, "SQL hatası");
            else _logger.LogInformation("İş kuralı / kısıt hatası {Kod}: {Mesaj}", kod, mesaj);
            await YazAsync(context, durum, mesaj, kod);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Beklenmeyen hata");
            await YazAsync(context, StatusCodes.Status500InternalServerError,
                "Beklenmeyen bir sunucu hatası oluştu.");
        }
    }

    public static (int durum, string mesaj, int kod) SqlHatasiniCevir(SqlException ex)
    {
        // Trigger içinde ROLLBACK sonrası SQL Server 3609 ("transaction ended in the trigger") de ekleyebilir;
        // asıl iş kuralı hatası 50000+ numaralı olandır.
        var hatalar = ex.Errors.Cast<SqlError>().ToList();
        var isKurali = hatalar.FirstOrDefault(e => e.Number >= 50000);
        if (isKurali is not null)
        {
            var durum = IsKuraliDurumKodlari.GetValueOrDefault(isKurali.Number, StatusCodes.Status400BadRequest);
            return (durum, isKurali.Message, isKurali.Number);
        }

        var ilk = hatalar.FirstOrDefault() ?? throw ex;
        switch (ilk.Number)
        {
            case 2627: // UNIQUE / PK ihlali
            case 2601: // UNIQUE index ihlali
                return (StatusCodes.Status409Conflict,
                        KisitMesaji(ilk.Message) ?? "Bu kayıt zaten mevcut.", ilk.Number);
            case 547:  // CHECK veya FOREIGN KEY ihlali
                return (StatusCodes.Status400BadRequest,
                        KisitMesaji(ilk.Message) ?? "Girilen veri veritabanı kurallarına uymuyor.", ilk.Number);
            case 8152:
            case 2628: // string or binary data would be truncated
                return (StatusCodes.Status400BadRequest, "Girilen metin izin verilen uzunluğu aşıyor.", ilk.Number);
            case -2:   // timeout
            case 53:   // sunucu bulunamadı
            case 4060: // veritabanı açılamadı
            case 18456:// login başarısız
                return (StatusCodes.Status503ServiceUnavailable,
                        "Veritabanına bağlanılamadı. SQL Server'ın çalıştığından emin olun.", ilk.Number);
            default:
                return (StatusCodes.Status500InternalServerError, "Veritabanı işlemi sırasında hata oluştu.", ilk.Number);
        }
    }

    private static string? KisitMesaji(string sqlMesaji) =>
        KisitMesajlari.FirstOrDefault(k => sqlMesaji.Contains($"\"{k.Key}\"") || sqlMesaji.Contains($"'{k.Key}'")).Value;

    private static async Task YazAsync(HttpContext context, int durum, string mesaj, int? kod = null, object? detay = null)
    {
        if (context.Response.HasStarted) return;
        // Not: Response.Clear() çağrılmaz; CORS başlıkları korunmalı ki tarayıcı hata mesajını okuyabilsin.
        context.Response.StatusCode = durum;
        context.Response.ContentType = "application/json; charset=utf-8";
        await context.Response.WriteAsync(JsonSerializer.Serialize(new { hata = mesaj, kod, durum, detay }, JsonAyar));
    }
}

using System.Security.Claims;

namespace SporSalonu.Api.Infrastructure;

/// <summary>Controller'ların istemciye anlamlı HTTP durum kodu + Türkçe mesaj döndürmek için fırlattığı hata.</summary>
public class ApiHatasi : Exception
{
    public int DurumKodu { get; }
    public int? HataKodu { get; }
    public object? Detay { get; }

    public ApiHatasi(int durumKodu, string mesaj, int? hataKodu = null, object? detay = null) : base(mesaj)
    {
        DurumKodu = durumKodu;
        HataKodu = hataKodu;
        Detay = detay;
    }

    public static ApiHatasi Bulunamadi(string mesaj) => new(StatusCodes.Status404NotFound, mesaj);
    public static ApiHatasi Gecersiz(string mesaj) => new(StatusCodes.Status400BadRequest, mesaj);
    public static ApiHatasi Yasak(string mesaj = "Bu işlem için yetkiniz yok.") => new(StatusCodes.Status403Forbidden, mesaj);
}

public static class Roller
{
    public const string Uye = "Uye";
    public const string Antrenor = "Antrenor";
    public const string Yonetici = "Yonetici";

    public const string YoneticiVeAntrenor = "Yonetici,Antrenor";
    public const string YoneticiVeUye = "Yonetici,Uye";
}

public static class KullaniciUzantilari
{
    public static int KullaniciId(this ClaimsPrincipal user) =>
        int.Parse(user.FindFirstValue("sub") ?? throw ApiHatasi.Yasak("Oturum bilgisi bulunamadı."));

    public static string Rol(this ClaimsPrincipal user) => user.FindFirstValue("role") ?? string.Empty;

    public static bool UyeMi(this ClaimsPrincipal user) => user.Rol() == Roller.Uye;
    public static bool AntrenorMu(this ClaimsPrincipal user) => user.Rol() == Roller.Antrenor;
    public static bool YoneticiMi(this ClaimsPrincipal user) => user.Rol() == Roller.Yonetici;

    /// <summary>Üye rolündeki kullanıcı yalnızca kendi verisine erişebilir.</summary>
    public static void UyeErisiminiDogrula(this ClaimsPrincipal user, int uyeId)
    {
        if (user.UyeMi() && user.KullaniciId() != uyeId)
            throw ApiHatasi.Yasak("Başka bir üyenin bilgilerine erişemezsiniz.");
    }
}

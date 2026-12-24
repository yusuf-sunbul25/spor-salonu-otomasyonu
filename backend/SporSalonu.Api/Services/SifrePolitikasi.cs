using System.Globalization;
using System.Text;
using SporSalonu.Api.Infrastructure;

namespace SporSalonu.Api.Services;

/// <summary>Şifrenin kişisel bilgilerle karşılaştırılması için kullanıcının bilgileri.</summary>
public record SifreBaglami(
    string? Ad = null,
    string? Soyad = null,
    string? Email = null,
    string? TcNo = null,
    DateTime? DogumTarihi = null,
    string? Telefon = null);

/// <summary>
/// Parola politikası + saklama yöntemi.
///
/// SAKLAMA: Parola veritabanına asla düz metin yazılmaz. BCrypt (cost 12) ile, her kullanıcıya
/// özel rastgele tuz (salt) eklenerek tek yönlü hash'lenir. Veritabanındaki CHECK kısıtı
/// (CK_*_sifre_hash) da yalnızca BCrypt formatındaki 60 karakterlik değeri kabul eder.
///
/// POLİTİKA: Şifre; uzunluk ve karakter çeşitliliği kurallarının yanında kullanıcının adını, soyadını,
/// e-posta adını, TC kimlik numarasından art arda haneleri, doğum yılını / gün-ayını, telefon
/// numarasını, ardışık dizileri (1234, abcd, qwer) ve yaygın kelimeleri içeremez.
/// Aynı kurallar arayüzde (frontend/src/utils/sifrePolitikasi.js) anlık olarak da gösterilir.
/// </summary>
public static class SifrePolitikasi
{
    public const int MinUzunluk = 10;
    public const int MaxUzunluk = 64;
    public const int BcryptMaliyet = 12;

    /// <summary>Tahmin edilebilir, sözlük saldırısında ilk denenen kelimeler (normalize edilmiş halde).</summary>
    private static readonly string[] YayginKelimeler =
    {
        "sifre", "parola", "password", "passw", "qwerty", "asdf", "zxcv", "123456", "654321", "abc123",
        "admin", "yonetici", "kullanici", "user", "login", "giris", "welcome", "iloveyou", "letmein",
        "spor", "salon", "fitness", "gym", "ironpulse", "uyelik",
        "galatasaray", "fenerbahce", "besiktas", "trabzonspor", "istanbul", "ankara", "izmir", "turkiye",
        "seviyorum", "sevgilim"
    };

    private static readonly string[] KlavyeSiralari =
    {
        "1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm", "abcdefghijklmnopqrstuvwxyz"
    };

    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    /// <summary>Kurallara uymayan her madde için Türkçe bir açıklama döner; boş liste = şifre geçerli.</summary>
    public static List<string> Denetle(string? sifre, SifreBaglami b)
    {
        var hatalar = new List<string>();
        sifre ??= "";

        if (sifre.Length < MinUzunluk) hatalar.Add($"En az {MinUzunluk} karakter olmalı.");
        if (sifre.Length > MaxUzunluk) hatalar.Add($"En fazla {MaxUzunluk} karakter olabilir.");
        if (!sifre.Any(char.IsUpper)) hatalar.Add("En az bir büyük harf içermeli.");
        if (!sifre.Any(char.IsLower)) hatalar.Add("En az bir küçük harf içermeli.");
        if (!sifre.Any(char.IsDigit)) hatalar.Add("En az bir rakam içermeli.");
        if (!sifre.Any(c => !char.IsLetterOrDigit(c) && !char.IsWhiteSpace(c)))
            hatalar.Add("En az bir özel karakter (! @ # $ % . - _ vb.) içermeli.");
        if (sifre.Any(char.IsWhiteSpace)) hatalar.Add("Boşluk içeremez.");

        var duz = Normalize(sifre);          // "Ayşe" -> "ayse"
        var leet = LeetCoz(duz);             // "4y5e" -> "ayse"
        bool Icerir(string parca) => parca.Length > 0 && (duz.Contains(parca) || leet.Contains(parca));

        // Ad / soyad (3+ harfli her parça; "Ayşe Nur" -> "ayse", "nur")
        var isimParcalari = Parcala(b.Ad).Concat(Parcala(b.Soyad)).Where(p => p.Length >= 3);
        if (isimParcalari.Any(Icerir)) hatalar.Add("Adınızı veya soyadınızı içeremez.");

        // E-posta kullanıcı adı (ayse.demir@... -> "ayse", "demir")
        var epostaAdi = (b.Email ?? "").Split('@')[0];
        var epostaParcalari = Parcala(epostaAdi.Replace('.', ' ').Replace('_', ' ').Replace('-', ' '))
            .Where(p => p.Length >= 3);
        if (epostaParcalari.Any(Icerir)) hatalar.Add("E-posta adresinizdeki kullanıcı adını içeremez.");

        // TC kimlik no: art arda 3 veya daha fazla hane
        var tc = Rakamlar(b.TcNo);
        if (tc.Length >= 3 && Pencereler(tc, 3).Any(sifre.Contains))
            hatalar.Add("TC kimlik numaranızdan art arda 3 veya daha fazla hane içeremez.");

        // Doğum tarihi: yıl (1995), gün+ay (2308 / 0823), yılın son iki hanesiyle gün/ay (230895)
        if (b.DogumTarihi is DateTime d)
        {
            var kaliplar = new[]
            {
                d.ToString("yyyy"), d.ToString("ddMM"), d.ToString("MMdd"), d.ToString("ddMMyy"), d.ToString("yyMMdd")
            };
            if (kaliplar.Any(sifre.Contains)) hatalar.Add("Doğum yılınızı veya doğum gün/ayınızı içeremez.");
        }

        // Telefon: art arda 4 hane (başındaki 0 / 90 atılarak)
        var tel = Rakamlar(b.Telefon).TrimStart('0');
        if (tel.StartsWith("90") && tel.Length > 10) tel = tel[2..];
        if (tel.Length >= 4 && Pencereler(tel, 4).Any(sifre.Contains))
            hatalar.Add("Telefon numaranızdan art arda 4 hane içeremez.");

        // Ardışık diziler: 1234, 4321, abcd, qwer ...
        if (ArdisikVar(duz)) hatalar.Add("Ardışık karakter dizisi (1234, abcd, qwer gibi) içeremez.");

        // Aynı karakter tekrarı: aaa, 111
        for (var i = 2; i < duz.Length; i++)
            if (duz[i] == duz[i - 1] && duz[i] == duz[i - 2])
            {
                hatalar.Add("Aynı karakteri art arda 3 kez kullanamaz (aaa, 111 gibi).");
                break;
            }

        if (YayginKelimeler.Any(Icerir))
            hatalar.Add("Yaygın veya tahmin edilebilir kelime içeremez (şifre, parola, 123456, spor, salon...).");

        return hatalar;
    }

    /// <summary>Kurallara uymayan şifrede 400 döndürür (frontend kurallar listesini <c>detay</c> içinden gösterir).</summary>
    public static void DogrulaVeyaHataFirlat(string? sifre, SifreBaglami b)
    {
        var hatalar = Denetle(sifre, b);
        if (hatalar.Count > 0)
            throw new ApiHatasi(StatusCodes.Status400BadRequest,
                "Şifre güvenlik kurallarını karşılamıyor: " + string.Join(" ", hatalar),
                detay: new { kurallar = hatalar });
    }

    public static string Hashle(string sifre) => BCrypt.Net.BCrypt.HashPassword(sifre, workFactor: BcryptMaliyet);

    /// <summary>Eski (düşük maliyetli) hash'ler girişte yeni maliyetle yeniden hash'lenir.</summary>
    public static bool YenidenHashGerekli(string hash)
    {
        try { return BCrypt.Net.BCrypt.PasswordNeedsRehash(hash, BcryptMaliyet); }
        catch { return false; }
    }

    // -----------------------------------------------------------------

    /// <summary>Türkçe küçük harfe çevirir ve aksanları atar: "PESCİ" -> "pesci", "Oğuz" -> "oguz".</summary>
    public static string Normalize(string? metin)
    {
        if (string.IsNullOrEmpty(metin)) return "";
        var sb = new StringBuilder(metin.Length);
        foreach (var c in metin.ToLower(Tr))
        {
            sb.Append(c switch
            {
                'ç' => 'c', 'ğ' => 'g', 'ı' => 'i', 'ö' => 'o', 'ş' => 's', 'ü' => 'u',
                'â' => 'a', 'î' => 'i', 'û' => 'u',
                _ => c
            });
        }
        return sb.ToString();
    }

    private static string LeetCoz(string s)
    {
        var sb = new StringBuilder(s.Length);
        foreach (var c in s)
            sb.Append(c switch
            {
                '0' => 'o', '1' => 'i', '!' => 'i', '3' => 'e', '4' => 'a', '@' => 'a',
                '5' => 's', '$' => 's', '7' => 't', '9' => 'g', '|' => 'l',
                _ => c
            });
        return sb.ToString();
    }

    private static IEnumerable<string> Parcala(string? metin) =>
        Normalize(metin).Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

    private static string Rakamlar(string? metin) => new((metin ?? "").Where(char.IsDigit).ToArray());

    private static IEnumerable<string> Pencereler(string s, int n)
    {
        for (var i = 0; i + n <= s.Length; i++) yield return s.Substring(i, n);
    }

    private static bool ArdisikVar(string s)
    {
        const int n = 4;
        for (var i = 0; i + n <= s.Length; i++)
        {
            var parca = s.Substring(i, n);
            var ters = new string(parca.Reverse().ToArray());
            if (KlavyeSiralari.Any(sira => sira.Contains(parca) || sira.Contains(ters))) return true;
        }
        return false;
    }
}

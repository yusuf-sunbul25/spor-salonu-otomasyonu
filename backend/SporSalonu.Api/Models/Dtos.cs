using System.ComponentModel.DataAnnotations;

namespace SporSalonu.Api.Models;

// =====================================================================
//  İSTEK (REQUEST) MODELLERİ
// =====================================================================

public class GirisIstegi
{
    [Required(ErrorMessage = "E-posta zorunludur.")]
    [EmailAddress(ErrorMessage = "Geçerli bir e-posta giriniz.")]
    public string Email { get; set; } = "";

    [Required(ErrorMessage = "Şifre zorunludur.")]
    public string Sifre { get; set; } = "";

    /// <summary>Uye | Antrenor | Yonetici</summary>
    [Required(ErrorMessage = "Rol seçiniz.")]
    [RegularExpression("^(Uye|Antrenor|Yonetici)$", ErrorMessage = "Rol Uye, Antrenor veya Yonetici olmalıdır.")]
    public string Rol { get; set; } = "Uye";
}

public class UyeKayitIstegi
{
    [Required(ErrorMessage = "Ad zorunludur."), StringLength(50)]
    public string Ad { get; set; } = "";

    [Required(ErrorMessage = "Soyad zorunludur."), StringLength(50)]
    public string Soyad { get; set; } = "";

    [Required(ErrorMessage = "TC kimlik no zorunludur.")]
    [RegularExpression("^[1-9][0-9]{10}$", ErrorMessage = "TC kimlik no 11 haneli olmalı ve 0 ile başlamamalıdır.")]
    public string TcNo { get; set; } = "";

    [StringLength(15)]
    public string? Telefon { get; set; }

    [Required(ErrorMessage = "E-posta zorunludur.")]
    [EmailAddress(ErrorMessage = "Geçerli bir e-posta giriniz."), StringLength(120)]
    public string Email { get; set; } = "";

    public DateTime? DogumTarihi { get; set; }

    [Required(ErrorMessage = "Şifre zorunludur.")]
    [MinLength(10, ErrorMessage = "Şifre en az 10 karakter olmalıdır.")]
    public string Sifre { get; set; } = "";
}

public class UyelikSatinAlIstegi
{
    /// <summary>Yönetici başka bir üyeye satış yapıyorsa doldurur; üye kendisi alıyorsa boş bırakılır.</summary>
    public int? UyeId { get; set; }

    [Range(1, int.MaxValue, ErrorMessage = "Paket seçiniz.")]
    public int PaketId { get; set; }

    [Required]
    [RegularExpression("^(Kredi Karti|Nakit|Havale)$", ErrorMessage = "Ödeme yöntemi Kredi Karti, Nakit veya Havale olmalıdır.")]
    public string OdemeYontemi { get; set; } = "Kredi Karti";

    public DateTime? BaslangicTarihi { get; set; }
}

public class PaketIstegi
{
    [Required(ErrorMessage = "Paket adı zorunludur."), StringLength(100)]
    public string PaketAdi { get; set; } = "";

    [Range(1, 3650, ErrorMessage = "Süre 1-3650 gün arasında olmalıdır.")]
    public int SureGun { get; set; }

    [Range(0.01, 1_000_000, ErrorMessage = "Ücret 0'dan büyük olmalıdır.")]
    public decimal Ucret { get; set; }

    [StringLength(500)]
    public string? Aciklama { get; set; }

    public bool AktifMi { get; set; } = true;
}

public class AntrenorIstegi
{
    [Required(ErrorMessage = "Ad zorunludur."), StringLength(50)]
    public string Ad { get; set; } = "";

    [Required(ErrorMessage = "Soyad zorunludur."), StringLength(50)]
    public string Soyad { get; set; } = "";

    [StringLength(100)]
    public string? UzmanlikAlani { get; set; }

    [StringLength(15)]
    public string? Telefon { get; set; }

    [Required, EmailAddress(ErrorMessage = "Geçerli bir e-posta giriniz."), StringLength(120)]
    public string Email { get; set; } = "";

    [Required, MinLength(10, ErrorMessage = "Şifre en az 10 karakter olmalıdır.")]
    public string Sifre { get; set; } = "";
}

public class DersIstegi
{
    [Required(ErrorMessage = "Ders adı zorunludur."), StringLength(100)]
    public string DersAdi { get; set; } = "";

    [Required(ErrorMessage = "Kategori zorunludur."), StringLength(50)]
    public string Kategori { get; set; } = "";

    [StringLength(500)]
    public string? Aciklama { get; set; }

    [Range(1, 500)]
    public int VarsayilanKontenjan { get; set; } = 20;

    [Range(10, 240)]
    public int SureDakika { get; set; } = 60;
}

public class ProgramIstegi
{
    [Range(1, int.MaxValue, ErrorMessage = "Ders seçiniz.")]
    public int DersId { get; set; }

    /// <summary>Antrenör rolüyle çağrılırsa yok sayılır, token'daki antrenör kullanılır.</summary>
    public int? AntrenorId { get; set; }

    [Required(ErrorMessage = "Salon bölümü zorunludur."), StringLength(50)]
    public string SalonBolumu { get; set; } = "";

    [Required(ErrorMessage = "Gün seçiniz.")]
    public string GunAdi { get; set; } = "";

    /// <summary>"HH:mm" biçiminde</summary>
    [Required(ErrorMessage = "Başlangıç saati zorunludur.")]
    public string BaslangicSaati { get; set; } = "";

    [Required(ErrorMessage = "Bitiş saati zorunludur.")]
    public string BitisSaati { get; set; } = "";

    /// <summary>Boş bırakılırsa dersin varsayılan kontenjanı kullanılır.</summary>
    [Range(1, 500)]
    public int? Kontenjan { get; set; }
}

public class DersKayitIstegi
{
    [Range(1, int.MaxValue, ErrorMessage = "Ders programı seçiniz.")]
    public int ProgramId { get; set; }

    /// <summary>Yönetici başka üye adına kayıt yapıyorsa doldurur.</summary>
    public int? UyeId { get; set; }
}

public class SalonGirisIstegi
{
    /// <summary>Üye ID, 11 haneli TC kimlik no veya e-posta. Üye rolüyle çağrılırsa boş bırakılabilir.</summary>
    public string? Anahtar { get; set; }

    [Range(1, 10)]
    public byte TurnikeNo { get; set; } = 1;
}

public class UyeDurumGuncelleIstegi
{
    [Required]
    [RegularExpression("^(Aktif|Pasif|Dondurulmus)$", ErrorMessage = "Durum Aktif, Pasif veya Dondurulmus olmalıdır.")]
    public string Durum { get; set; } = "Aktif";
}

// =====================================================================
//  YANIT (RESPONSE) MODELLERİ  — sütun adları Dapper ile snake_case'den eşlenir
// =====================================================================

public record KullaniciBilgisi(int Id, string Ad, string Soyad, string Email, string Rol);

public record GirisYaniti(string Token, DateTime GecerlilikBitisi, KullaniciBilgisi Kullanici);

/// <summary>Login sırasında üç tablodan ortak okunan satır</summary>
public class KimlikSatiri
{
    public int Id { get; set; }
    public string Ad { get; set; } = "";
    public string Soyad { get; set; } = "";
    public string Email { get; set; } = "";
    public string SifreHash { get; set; } = "";
    public bool Aktif { get; set; }
    public string? Durum { get; set; }
}

public class PaketDto
{
    public int PaketId { get; set; }
    public string PaketAdi { get; set; } = "";
    public int SureGun { get; set; }
    public decimal Ucret { get; set; }
    public string? Aciklama { get; set; }
    public bool AktifMi { get; set; }
    public int SatisAdedi { get; set; }
}

public class SatinAlmaSonucu
{
    public int UyelikId { get; set; }
    public int OdemeId { get; set; }
    public DateTime BaslangicTarihi { get; set; }
    public DateTime BitisTarihi { get; set; }
    public decimal Tutar { get; set; }
}

public class UyeDurumDto
{
    public int UyeId { get; set; }
    public string Ad { get; set; } = "";
    public string Soyad { get; set; } = "";
    public string Email { get; set; } = "";
    public string TcNo { get; set; } = "";
    public string UyeDurum { get; set; } = "";
    public int? UyelikId { get; set; }
    public int? PaketId { get; set; }
    public string? PaketAdi { get; set; }
    public DateTime? BaslangicTarihi { get; set; }
    public DateTime? BitisTarihi { get; set; }
    public DateTime? SonBitisTarihi { get; set; }
    public int KalanGun { get; set; }
    public bool UyelikGecerli { get; set; }
}

public class UyeListeDto
{
    public int UyeId { get; set; }
    public string Ad { get; set; } = "";
    public string Soyad { get; set; } = "";
    public string TcNo { get; set; } = "";
    public string? Telefon { get; set; }
    public string Email { get; set; } = "";
    public DateTime KayitTarihi { get; set; }
    public string Durum { get; set; } = "";
    public string? PaketAdi { get; set; }
    public DateTime? SonBitisTarihi { get; set; }
    public int KalanGun { get; set; }
    public bool UyelikGecerli { get; set; }
}

public class OdemeDto
{
    public int OdemeId { get; set; }
    public int UyelikId { get; set; }
    public string PaketAdi { get; set; } = "";
    public decimal Tutar { get; set; }
    public DateTime OdemeTarihi { get; set; }
    public string OdemeYontemi { get; set; } = "";
    public string Durum { get; set; } = "";
    public DateTime BaslangicTarihi { get; set; }
    public DateTime BitisTarihi { get; set; }
}

public class AntrenorDto
{
    public int AntrenorId { get; set; }
    public string Ad { get; set; } = "";
    public string Soyad { get; set; } = "";
    public string? UzmanlikAlani { get; set; }
    public string? Telefon { get; set; }
    public string Email { get; set; } = "";
    public DateTime IseGirisTarihi { get; set; }
    public bool AktifMi { get; set; }
    public int HaftalikSeans { get; set; }
}

public class DersDto
{
    public int DersId { get; set; }
    public string DersAdi { get; set; } = "";
    public string Kategori { get; set; } = "";
    public string? Aciklama { get; set; }
    public int VarsayilanKontenjan { get; set; }
    public int SureDakika { get; set; }
}

public class ProgramDto
{
    public int ProgramId { get; set; }
    public int DersId { get; set; }
    public string DersAdi { get; set; } = "";
    public string Kategori { get; set; } = "";
    public int AntrenorId { get; set; }
    public string AntrenorAdi { get; set; } = "";
    public string SalonBolumu { get; set; } = "";
    public string GunAdi { get; set; } = "";
    public int GunSira { get; set; }
    public TimeSpan BaslangicSaati { get; set; }
    public TimeSpan BitisSaati { get; set; }
    public int Kontenjan { get; set; }
    public int KayitliUyeSayisi { get; set; }
    public int BosYer { get; set; }
    /// <summary>Çağıran üye bu derse kayıtlı mı (yalnızca Uye rolünde dolu)</summary>
    public bool BenimKaydim { get; set; }
}

public class KayitliUyeDto
{
    public int ProgramId { get; set; }
    public int KayitId { get; set; }
    public int UyeId { get; set; }
    public string Ad { get; set; } = "";
    public string Soyad { get; set; } = "";
    public string? Telefon { get; set; }
    public string Email { get; set; } = "";
    public DateTime KayitTarihi { get; set; }
    public bool UyelikGecerli { get; set; }
    public int KalanGun { get; set; }
}

public class AntrenorDersDto : ProgramDto
{
    public List<KayitliUyeDto> Uyeler { get; set; } = new();
}

public class UyeDersKaydiDto
{
    public int KayitId { get; set; }
    public int ProgramId { get; set; }
    public string DersAdi { get; set; } = "";
    public string AntrenorAdi { get; set; } = "";
    public string GunAdi { get; set; } = "";
    public TimeSpan BaslangicSaati { get; set; }
    public TimeSpan BitisSaati { get; set; }
    public string SalonBolumu { get; set; } = "";
    public string Durum { get; set; } = "";
    public DateTime KayitTarihi { get; set; }
}

public class SalonGirisDto
{
    public int GirisId { get; set; }
    public int UyeId { get; set; }
    public string AdSoyad { get; set; } = "";
    public DateTime GirisZamani { get; set; }
    public DateTime? CikisZamani { get; set; }
    public byte TurnikeNo { get; set; }
}

public class GirisSonucuDto
{
    public int GirisId { get; set; }
    public DateTime GirisZamani { get; set; }
    public string Mesaj { get; set; } = "";
    public UyeDurumDto Uye { get; set; } = new();
}

public class AylikGelirOzetDto
{
    public int Yil { get; set; }
    public int Ay { get; set; }
    public decimal ToplamGelir { get; set; }
    public int OdemeAdedi { get; set; }
    public decimal? OrtalamaOdeme { get; set; }
    public decimal IadeTutari { get; set; }
}

public class PaketGelirDto
{
    public int Yil { get; set; }
    public int Ay { get; set; }
    public int PaketId { get; set; }
    public string PaketAdi { get; set; } = "";
    public int OdemeAdedi { get; set; }
    public decimal ToplamTutar { get; set; }
    public decimal GelirPayi { get; set; }
}

public record AylikGelirRaporu(IEnumerable<AylikGelirOzetDto> Ozet, IEnumerable<PaketGelirDto> PaketDagilimi);

public class DolulukDto
{
    public int ProgramId { get; set; }
    public int DersId { get; set; }
    public string DersAdi { get; set; } = "";
    public string Kategori { get; set; } = "";
    public string AntrenorAdi { get; set; } = "";
    public string SalonBolumu { get; set; } = "";
    public string GunAdi { get; set; } = "";
    public TimeSpan BaslangicSaati { get; set; }
    public TimeSpan BitisSaati { get; set; }
    public int Kontenjan { get; set; }
    public int KayitliUyeSayisi { get; set; }
    public int BosYer { get; set; }
    public decimal DolulukOrani { get; set; }
    public long DolulukSirasi { get; set; }
}

public class DersBazliDolulukDto
{
    public int DersId { get; set; }
    public string DersAdi { get; set; } = "";
    public string Kategori { get; set; } = "";
    public int SeansSayisi { get; set; }
    public int ToplamKontenjan { get; set; }
    public int ToplamKayit { get; set; }
    public decimal DolulukOrani { get; set; }
}

public class SuresiYaklasanDto
{
    public int UyeId { get; set; }
    public string Ad { get; set; } = "";
    public string Soyad { get; set; } = "";
    public string Email { get; set; } = "";
    public string? PaketAdi { get; set; }
    public DateTime BitisTarihi { get; set; }
    public int KalanGun { get; set; }
}

public class OzetDto
{
    public int AktifUyeSayisi { get; set; }
    public int ToplamUyeSayisi { get; set; }
    public int BugunkuGirisSayisi { get; set; }
    public int SuAnSalondaki { get; set; }
    public decimal BuAyGelir { get; set; }
    public decimal GecenAyGelir { get; set; }
    public DersBazliDolulukDto? EnPopulerDers { get; set; }
    public IEnumerable<SuresiYaklasanDto> SuresiYaklasanlar { get; set; } = [];
}

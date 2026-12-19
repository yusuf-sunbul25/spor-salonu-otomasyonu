using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Data.SqlClient;

namespace SporSalonu.Api.Services;

/// <summary>
/// İsteğe bağlı tek seferlik veritabanı kurulumu.
/// sqlcmd ile 1433 portuna erişilemeyen ortamlarda (ör. yalnızca HTTPS çıkışı olan
/// bir bilgisayardan Azure'a kurulum) SporSalonuDB.sql'i uygulamanın kendisi çalıştırır.
///
/// Etkinleştirme: VERITABANI_KUR=1 ortam değişkeni ve yayın paketinde kurulum/SporSalonuDB.sql.
/// Script 'GO' satırlarından bölünür, her batch sırayla çalıştırılır; PRINT çıktıları
/// GET /api/kurulum/rapor adresinden okunur (yalnızca VERITABANI_KUR=1 iken açıktır).
/// </summary>
public static class VeritabaniKurulumu
{
    public static readonly StringBuilder Rapor = new();
    public static string Durum { get; private set; } = "bekliyor";

    public static bool Etkin(IConfiguration config) => config["VERITABANI_KUR"] == "1";

    public static async Task CalistirAsync(string baglanti, string dosya, ILogger logger)
    {
        Durum = "calisiyor";
        try
        {
            var metin = await File.ReadAllTextAsync(dosya, Encoding.UTF8);

            // Azure SQL'de CREATE DATABASE / USE kullanılamaz: scriptin "1. VERİTABANI" bölümü atlanır
            metin = Regex.Replace(metin, @"^IF DB_ID\(N'SporSalonuDB'\) IS NULL.*?^USE SporSalonuDB;\s*$", "",
                RegexOptions.Singleline | RegexOptions.Multiline);

            var batchler = Regex.Split(metin, @"^\s*GO\s*$", RegexOptions.Multiline)
                .Where(b => !string.IsNullOrWhiteSpace(b)).ToList();

            await using var conn = new SqlConnection(baglanti);
            conn.InfoMessage += (_, e) => { lock (Rapor) Rapor.AppendLine(e.Message); };

            // Serverless veritabanı uyurken ilk bağlantı gecikebilir
            for (var deneme = 1; ; deneme++)
            {
                try { await conn.OpenAsync(); break; }
                catch (SqlException) when (deneme < 5)
                {
                    lock (Rapor) Rapor.AppendLine($"Bağlantı denemesi {deneme} başarısız, tekrar deneniyor...");
                    await Task.Delay(TimeSpan.FromSeconds(15));
                }
            }

            for (var i = 0; i < batchler.Count; i++)
            {
                await using var cmd = new SqlCommand(batchler[i], conn) { CommandTimeout = 300 };
                await cmd.ExecuteNonQueryAsync(); // SELECT sonuçları atılır, PRINT'ler InfoMessage ile gelir
            }

            Durum = "tamamlandi";
            lock (Rapor) Rapor.AppendLine($"[{batchler.Count} batch çalıştırıldı]");
            logger.LogInformation("Veritabanı kurulumu tamamlandı");
        }
        catch (Exception ex)
        {
            Durum = "hata";
            lock (Rapor) Rapor.AppendLine("HATA: " + ex.Message);
            logger.LogError(ex, "Veritabanı kurulumu başarısız");
        }
    }
}

# IRONPULSE · Spor Salonu Otomasyonu

Veritabanı Yönetimi dersi projesi. **MSSQL (T-SQL)** + **ASP.NET Core 8 Web API (Dapper)** + **React (Vite, Tailwind, Recharts)**.
Tarayıcıda hiçbir sahte veri yoktur; tüm veri SQL Server'dan gelir. Tarayıcıda yalnızca JWT token saklanır.

```
SporSalonu/
├── docker-compose.yml          SQL Server 2022 (+ tek seferlik db-init servisi)
├── azure/
│   └── azure-deploy.sh         Tek komutla Azure kurulumu (Azure SQL + App Service)
├── database/
│   ├── SporSalonuDB.sql        Tablolar, kısıtlar, index, trigger, view, SP, örnek veri, testler
│   └── SunumSorgulari.sql      Hocaya canlı gösterim: nesneler, kodlar, raporlar, trigger demoları
├── backend/SporSalonu.Api/     ASP.NET Core Web API
│   ├── Program.cs              JWT, CORS, Swagger, middleware
│   ├── appsettings.json        Connection string + JWT ayarları
│   ├── Data/                   SqlBaglantiFabrikasi (Microsoft.Data.SqlClient)
│   ├── Middleware/             HataYonetimiMiddleware (SqlException -> Türkçe HTTP hata)
│   ├── Infrastructure/         ApiHatasi, roller, kullanıcı yardımcıları
│   ├── Models/Dtos.cs          İstek / yanıt modelleri
│   ├── Services/TokenServisi   JWT üretimi
│   └── Controllers/            Auth, Paketler, Uyeler, Ders, Antrenor, SalonGiris, Raporlar
└── frontend/                   React + Vite
    └── src/ api/ context/ components/ pages/ utils/
```

## 1. Veritabanı (Docker)

M4 Mac'te Docker Desktop → **Settings → General → "Use Rosetta for x86_64/amd64 emulation"** açık olmalı.
(Azure SQL Edge'in desteği Eylül 2025'te sona erdi. Bu yüzden Rosetta ile çalışan SQL Server 2022 kullanılıyor. Script iki ortamla da uyumludur.)

```bash
docker compose up -d mssql
```

```bash
docker compose --profile init run --rm db-init
```

İkinci komut `SporSalonuDB.sql`'i çalıştırır. Çıktıda `TEST 1 OK … TEST 9 OK`, `GÜVENLİK 1–5 OK`, `İŞLEM 1–2 OK` ve `YEDEK OK` satırlarını görmelisiniz.
Script'i Azure Data Studio veya VS Code'daki **SQL Server (mssql)** eklentisiyle de çalıştırabilirsiniz
(Sunucu: `localhost,1433`, kullanıcı: `sa`, şifre: `Spor.Salonu2026!`, "Trust server certificate" açık).

> Script tabloları **silip yeniden kurar**. Her çalıştırmada temiz örnek veriye dönersiniz.

## 2. Backend

```bash
cd backend/SporSalonu.Api
```

```bash
dotnet run
```

API `http://localhost:5080` adresinde açılır, Swagger arayüzü `http://localhost:5080/swagger` adresindedir.
Projeyi sıfırdan kurmak isterseniz kullanılan paketler şunlardır:

```bash
dotnet new webapi -n SporSalonu.Api --use-controllers -f net8.0
```

```bash
dotnet add package Dapper && dotnet add package Microsoft.Data.SqlClient --version 5.2.2 && dotnet add package BCrypt.Net-Next && dotnet add package Microsoft.AspNetCore.Authentication.JwtBearer --version 8.0.34
```

## 3. Frontend

```bash
cd frontend
```

```bash
npm install
```

```bash
npm run dev
```

Uygulama `http://localhost:5173` adresinde açılır. API adresi `frontend/.env` dosyasındaki `VITE_API_URL` değişkeninden okunur.
Sıfırdan kurulum: `npm create vite@latest frontend -- --template react`, ardından
`npm i react-router-dom axios recharts lucide-react` ve `npm i -D tailwindcss @tailwindcss/vite`.

## 4. Azure'a kurulum (kalıcı adres)

Kurulan kaynaklar: **Azure SQL Database** (ücretsiz teklif, serverless) ve **App Service F1** (ücretsiz).
React arayüzü API ile birlikte aynı App Service'ten yayınlanır: `https://sporsalonu-xxxxxx.azurewebsites.net`.

```bash
brew install azure-cli sqlcmd node
```

```bash
az login
```

```bash
./azure/azure-deploy.sh
```

- Script SQL sunucusunu ve veritabanını oluşturur, `SporSalonuDB.sql`'i **Azure SQL'in içine** yükler, API ile arayüzü derleyip yayınlar ve en sonda adresi yazar.
- Oluşturulan isimler ve SQL şifresi `azure/.azure-deploy.env` dosyasına kaydedilir. Bu dosya git'e eklenmez.
- Kodu değiştirdikten sonra aynı komutu tekrar çalıştırın; veriler korunur. Veriyi sıfırlamak için `--reset-db`, her şeyi silmek için `--sil` parametresini kullanın.
- Bölge `westeurope` olarak ayarlı. "Azure for Students" bu bölgeye izin vermezse `LOCATION=northeurope ./azure/azure-deploy.sh` ile başka bir bölge deneyin.
- Ücretsiz veritabanı teklifi abonelik başına birdir. Kullanılamazsa script Basic katmana (~5 USD/ay) geçmeden önce onay ister.
- F1 planında uygulama boşta kalınca uyur; ilk açılış 20-30 saniye sürebilir.
- Tüm tarih hesapları `dbo.fn_Simdi()` ile Türkiye saatine (UTC+03:00) göre yapılır. Azure SQL sunucu saati UTC olduğu için bu gereklidir.

## 5. Sunumda SQL kodlarını gösterme

Tüm tablolar, trigger'lar, view'lar ve prosedürler yorum satırlarıyla birlikte veritabanının içinde saklanır.

- **Azure Portal:** SQL veritabanları → `SporSalonuDB` → **Query editor** → SQL kullanıcısıyla giriş (kullanıcı adı ve şifre `azure/.azure-deploy.env` dosyasında). Portal giriş yaptığınız IP adresini güvenlik duvarına eklemeyi önerirse kabul edin.
- **SSMS / Azure Data Studio / VS Code mssql:** Sunucu `sporsalonu-sql-xxxxxx.database.windows.net`, aynı kullanıcı ve şifre. Programmability → Stored Procedures / Views / Tables → Triggers altında kodları açabilirsiniz.
- `database/SunumSorgulari.sql` dosyasını açıp bölüm bölüm çalıştırın: nesne listesi, kısıtlar, trigger kodları, aylık gelir ve en dolu ders raporları ile trigger ve transaction demoları. Demolar `ROLLBACK` ile geri alınır, veri değişmez.

## Örnek hesaplar (şifre hepsinde `Kuvvet#Hedef47`)

| Rol | E-posta | Not |
|---|---|---|
| Yönetici | admin@sporsalonu.com | Bedirhan PESCİ — dashboard, turnike, tüm yönetim |
| Antrenör | ece.karaca@sporsalonu.com | 5 seans, yoklama listesi |
| Üye | ayse.demir@ornek.com | Aktif 3 aylık üyelik |
| Üye | can.aydin@ornek.com | Süresi 7 gün içinde doluyor |
| Üye | gizem.erdogan@ornek.com | **Süresi dolmuş**: turnike ve ders kaydı engellenir |

Turnikede denemek için: `22334455667` (Oğuz, süresi dolmuş → kırmızı), `14` (Merve, dondurulmuş → kırmızı), `9` (Can, aktif → yeşil).

## Üyelik paketleri

| Paket | Süre | Ücret |
|---|---|---|
| Öğrenci Aylık | 30 gün | 2.500 ₺ |
| Aylık Standart | 30 gün | 3.000 ₺ |
| 3 Aylık | 90 gün | 5.000 ₺ |
| 6 Aylık | 180 gün | 9.000 ₺ |
| Yıllık | 365 gün | 10.000 ₺ |
| Premium Yıllık | 365 gün | 15.000 ₺ |

## Parola güvenliği

**Saklama:** Parolalar hiçbir zaman düz metin saklanmaz. BCrypt ile, her kullanıcıya özel rastgele tuz (salt) eklenerek ve
cost 12 (2¹² tur) ile tek yönlü hash'lenir. Daha eski düşük maliyetli bir hash ile giriş yapan kullanıcının hash'i otomatik olarak
cost 12'ye yenilenir. Veritabanında `CK_UYE_sifre_hash`, `CK_ANTRENOR_sifre_hash` ve `CK_YONETICI_sifre_hash` kısıtları
yalnızca 60 karakterlik BCrypt formatını kabul eder (TEST 9). Bu yüzden uygulama hatalı yazılsa bile düz metin parola kaydedilemez.

**Politika** (`Services/SifrePolitikasi.cs`, arayüzde `utils/sifrePolitikasi.js` ile anlık kontrol listesi):

- En az 10, en fazla 64 karakter; büyük harf, küçük harf, rakam ve özel karakter içermeli, boşluk içermemeli
- Ad, soyad ve e-posta kullanıcı adını içeremez. Türkçe karakterler (`Ayşe` → `ayse`) ve leet yazım (`4y5e`) da yakalanır
- TC kimlik numarasından art arda 3 veya daha fazla hane içeremez
- Doğum yılını (`1998`), gün-ayını (`1407`, `0714`) veya `140798` gibi tarih kalıplarını içeremez
- Telefon numarasından art arda 4 hane içeremez
- Ardışık dizi (`1234`, `abcd`, `qwer`) ve aynı karakterin 3 kez tekrarı (`aaa`, `111`) yasak
- Yaygın kelimeler (`şifre`, `parola`, `123456`, `spor`, `salon`, takım ve şehir adları...) yasak

Kurallara uymayan şifrede API `400` döner ve ihlal edilen kuralları `detay.kurallar` listesinde verir.

## Ders kriterleri nerede karşılanıyor?

| İster | Nesne |
|---|---|
| Üyeliği bitmiş üyenin girişini engelle | `trg_SalonGiris_UyelikKontrol` (AFTER INSERT + ROLLBACK + THROW 50001/50002/50004) |
| Kontenjan kontrolü | `trg_DersKayit_KontenjanKontrol` (INSERT/UPDATE, THROW 50010/50011) |
| Aylık gelir | `vw_AylikGelir` + `sp_AylikGelirRaporu` (özet + paket dağılımı) |
| En dolu ders | `vw_EnDoluDersler` (seans), `vw_DersBazliDoluluk` (ders) |
| Atomik üyelik satışı | `sp_UyelikSatinAl` (UYELIK + ODEME tek transaction) |
| Güvenli parola saklama | BCrypt cost 12 + `CK_*_sifre_hash` CHECK kısıtları + parola politikası |
| UPDATE / DELETE örnekleri | Betiğin 10. bölümü (öncesi / sonrası listelenir) |
| Sorgular | S1–S12 (11. bölüm): 6 çok tablolu birleştirme (2 LEFT JOIN), 6 GROUP BY (2 HAVING), 3 alt sorgulu, metin ve tarih fonksiyonları |
| Kullanıcı tanımlı fonksiyon | `fn_KalanGun(@uye_id)`, `fn_Simdi()` |
| Rol / kullanıcı / yetki | `rol_Resepsiyon`, `rol_Antrenor`, `rol_Raporlama`; `usr_*` kullanıcıları; GRANT / DENY / REVOKE (12. bölüm) |
| İşlem yönetimi | Ders değiştirme: COMMIT ve ROLLBACK örnekleri (13. bölüm) |
| Yedekleme | `BACKUP DATABASE` → `RESTORE VERIFYONLY` → `SporSalonuDB_Geri` olarak `RESTORE` (14. bölüm) |
| 3NF | Her tablo tek varlık. `ODEME.uye_id` bileşik FK `(uyelik_id, uye_id)` ile UYELIK'e bağlıdır, tutarsızlık oluşamaz. VKİ kalıcı olmayan hesaplanmış sütundur |

SQL hata kodlarının HTTP karşılığı `HataYonetimiMiddleware` içinde tanımlıdır: 50001/50002 → 403, 50010/50011 → 400,
50004 → 409, UNIQUE ihlali → 409, CHECK/FK ihlali → 400. Yanıt biçimi: `{ "hata": "Türkçe mesaj", "kod": 50001, "durum": 403 }`.

> Geliştirme ortamı içindir: `appsettings.json`'daki SA şifresini ve JWT anahtarını gerçek bir kurulumda değiştirin.

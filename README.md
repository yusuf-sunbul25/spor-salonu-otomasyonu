# IRONPULSE · Spor Salonu Otomasyonu

Veritabanı Yönetimi dersi projesi. **MSSQL (T-SQL)** + **ASP.NET Core 8 Web API (Dapper)** + **React (Vite, Tailwind, Recharts)**.
Tarayıcıda hiçbir sahte veri yoktur; tüm veri SQL Server'dan gelir. Tarayıcıda yalnızca JWT token saklanır.

```
SporSalonu/
├── docker-compose.yml          SQL Server 2022 (+ tek seferlik db-init servisi)
├── database/
│   └── SporSalonuDB.sql        Tablolar, kısıtlar, index, trigger, view, SP, örnek veri, testler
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

İkinci komut `SporSalonuDB.sql`'i çalıştırır. Çıktıda `TEST 1 OK … TEST 8 OK` satırlarını görmelisiniz.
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

## Örnek hesaplar (şifre hepsinde `Sifre123!`)

| Rol | E-posta | Not |
|---|---|---|
| Yönetici | admin@sporsalonu.com | Dashboard, turnike, tüm yönetim |
| Antrenör | ece.karaca@sporsalonu.com | 5 seans, yoklama listesi |
| Üye | ayse.demir@ornek.com | Aktif 3 aylık üyelik |
| Üye | can.aydin@ornek.com | Süresi 7 gün içinde doluyor |
| Üye | gizem.erdogan@ornek.com | **Süresi dolmuş**: turnike ve ders kaydı engellenir |

Turnikede denemek için: `22334455667` (Oğuz, süresi dolmuş → kırmızı), `14` (Merve, dondurulmuş → kırmızı), `9` (Can, aktif → yeşil).

## Ders kriterleri nerede karşılanıyor?

| İster | Nesne |
|---|---|
| Üyeliği bitmiş üyenin girişini engelle | `trg_SalonGiris_UyelikKontrol` (AFTER INSERT + ROLLBACK + THROW 50001/50002/50004) |
| Kontenjan kontrolü | `trg_DersKayit_KontenjanKontrol` (INSERT/UPDATE, THROW 50010/50011) |
| Aylık gelir | `vw_AylikGelir` + `sp_AylikGelirRaporu` (özet + paket dağılımı) |
| En dolu ders | `vw_EnDoluDersler` (seans), `vw_DersBazliDoluluk` (ders) |
| Atomik üyelik satışı | `sp_UyelikSatinAl` (UYELIK + ODEME tek transaction) |
| 3NF | Her tablo tek varlık. `ODEME.uye_id` bileşik FK `(uyelik_id, uye_id)` ile UYELIK'e bağlıdır, tutarsızlık oluşamaz. VKİ kalıcı olmayan hesaplanmış sütundur |

SQL hata kodlarının HTTP karşılığı `HataYonetimiMiddleware` içinde tanımlıdır: 50001/50002 → 403, 50010/50011 → 400,
50004 → 409, UNIQUE ihlali → 409, CHECK/FK ihlali → 400. Yanıt biçimi: `{ "hata": "Türkçe mesaj", "kod": 50001, "durum": 403 }`.

> Geliştirme ortamı içindir: `appsettings.json`'daki SA şifresini ve JWT anahtarını gerçek bir kurulumda değiştirin.

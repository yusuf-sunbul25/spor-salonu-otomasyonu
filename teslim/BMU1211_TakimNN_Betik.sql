/* =====================================================================
   SPOR SALONU OTOMASYONU - MSSQL KURULUM SCRIPTI
   Veritabanı : SporSalonuDB
   Uyumluluk  : SQL Server 2019/2022, Azure SQL Database, Azure SQL Edge (T-SQL)
   Normal form: 3NF
   ---------------------------------------------------------------------
   İçerik:
     1. Veritabanı oluşturma
     2. Eski nesneleri temizleme (DİKKAT: tüm tablolar silinip yeniden kurulur)
     3. Tablolar + PK / FK / UNIQUE / CHECK / DEFAULT kısıtları
     4. Index'ler
     5. Trigger'lar  (üyelik bitmiş giriş engeli, kontenjan kontrolü)
     6. View'lar     (aylık gelir, en dolu dersler, aktif üyelik ...)
     7. Stored Procedure'ler (sp_UyelikSatinAl, sp_AylikGelirRaporu ...)
     7.4 Kullanıcı tanımlı fonksiyon (fn_KalanGun)
     8. Örnek veriler (INSERT)
     9. Test sorguları (iş kurallarının sınanması)
    10. Veri işleme örnekleri (UPDATE / DELETE)
    11. Sorgular (S1 - S12)
    12. Güvenlik (ROLE / USER / GRANT / DENY / REVOKE)
    13. İşlem yönetimi (BEGIN TRAN / COMMIT / ROLLBACK)
    14. Yedekleme ve geri yükleme (BACKUP / RESTORE)
   Betik boş bir sunucuda baştan sona tek seferde (F5) hatasız çalışır.
   Örnek kullanıcıların şifresi: Kuvvet#Hedef47   (BCrypt, cost 12, tuzlu hash)
   ===================================================================== */

/* ---------------------------------------------------------------------
   1. VERİTABANI
   --------------------------------------------------------------------- */
IF DB_ID(N'SporSalonuDB') IS NULL
    CREATE DATABASE SporSalonuDB COLLATE Turkish_CI_AS;
GO

USE SporSalonuDB;
GO

SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------------
   2. ESKİ NESNELERİ TEMİZLE (bağımlılık sırasına göre)
   --------------------------------------------------------------------- */
DROP VIEW IF EXISTS dbo.vw_AylikGelir, dbo.vw_EnDoluDersler, dbo.vw_DersBazliDoluluk,
                    dbo.vw_UyeAktifUyelik, dbo.vw_SuresiYaklasanUyelikler, dbo.vw_DersProgrami;
DROP PROCEDURE IF EXISTS dbo.sp_UyelikSatinAl, dbo.sp_AylikGelirRaporu, dbo.sp_SuresiDolanUyelikleriKapat;
DROP FUNCTION IF EXISTS dbo.fn_KalanGun;

-- Güvenlik nesneleri (12. bölümde yeniden oluşturulur)
DROP USER IF EXISTS usr_resepsiyon;
DROP USER IF EXISTS usr_antrenor;
DROP USER IF EXISTS usr_rapor;
DROP ROLE IF EXISTS rol_Resepsiyon;
DROP ROLE IF EXISTS rol_Antrenor;
DROP ROLE IF EXISTS rol_Raporlama;

DROP TABLE IF EXISTS dbo.OLCUM_KAYDI;
DROP TABLE IF EXISTS dbo.ODEME;
DROP TABLE IF EXISTS dbo.SALON_GIRIS;
DROP TABLE IF EXISTS dbo.DERS_KAYIT;
DROP TABLE IF EXISTS dbo.DERS_PROGRAMI;
DROP TABLE IF EXISTS dbo.DERS;
DROP TABLE IF EXISTS dbo.UYELIK;
DROP TABLE IF EXISTS dbo.ANTRENOR;
DROP TABLE IF EXISTS dbo.UYE;
DROP TABLE IF EXISTS dbo.UYELIK_PAKETI;
DROP TABLE IF EXISTS dbo.YONETICI;
DROP FUNCTION IF EXISTS dbo.fn_Simdi;
GO

/* ---------------------------------------------------------------------
   2.1 TÜRKİYE SAATİ FONKSİYONU
   Sunucu saat dilimi ne olursa olsun (Azure SQL her zaman UTC'dir) tüm
   "şimdi / bugün" hesapları Türkiye saatiyle (UTC+03:00) yapılır.
   Tüm DEFAULT'lar, trigger'lar, view'lar ve prosedürler bu fonksiyonu kullanır.
   --------------------------------------------------------------------- */
CREATE FUNCTION dbo.fn_Simdi()
RETURNS DATETIME2(0)
AS
BEGIN
    RETURN CAST(SWITCHOFFSET(SYSDATETIMEOFFSET(), '+03:00') AS DATETIME2(0));
END;
GO

/* ---------------------------------------------------------------------
   3. TABLOLAR
   --------------------------------------------------------------------- */

-- 3.1 Üyelik paketleri (süre ve ücret tanımı)
CREATE TABLE dbo.UYELIK_PAKETI (
    paket_id     INT IDENTITY(1,1) NOT NULL,
    paket_adi    NVARCHAR(100)     NOT NULL,
    sure_gun     INT               NOT NULL,
    ucret        DECIMAL(10,2)     NOT NULL,
    aciklama     NVARCHAR(500)     NULL,
    aktif_mi     BIT               NOT NULL CONSTRAINT DF_PAKET_aktif DEFAULT (1),
    CONSTRAINT PK_UYELIK_PAKETI PRIMARY KEY (paket_id),
    CONSTRAINT UQ_PAKET_adi     UNIQUE (paket_adi),
    CONSTRAINT CK_PAKET_sure    CHECK (sure_gun > 0),
    CONSTRAINT CK_PAKET_ucret   CHECK (ucret > 0)
);

-- 3.2 Üyeler
CREATE TABLE dbo.UYE (
    uye_id        INT IDENTITY(1,1) NOT NULL,
    ad            NVARCHAR(50)      NOT NULL,
    soyad         NVARCHAR(50)      NOT NULL,
    tc_no         CHAR(11)          NOT NULL,
    telefon       VARCHAR(15)       NULL,
    email         NVARCHAR(120)     NOT NULL,
    dogum_tarihi  DATE              NULL,
    sifre_hash    VARCHAR(100)      NOT NULL,
    kayit_tarihi  DATETIME2(0)      NOT NULL CONSTRAINT DF_UYE_kayit DEFAULT (dbo.fn_Simdi()),
    durum         NVARCHAR(20)      NOT NULL CONSTRAINT DF_UYE_durum DEFAULT (N'Aktif'),
    CONSTRAINT PK_UYE        PRIMARY KEY (uye_id),
    CONSTRAINT UQ_UYE_tc     UNIQUE (tc_no),
    CONSTRAINT UQ_UYE_email  UNIQUE (email),
    CONSTRAINT CK_UYE_tc     CHECK (LEN(tc_no) = 11 AND tc_no NOT LIKE '%[^0-9]%' AND LEFT(tc_no,1) <> '0'),
    CONSTRAINT CK_UYE_email  CHECK (email LIKE N'%_@_%._%'),
    CONSTRAINT CK_UYE_dogum  CHECK (dogum_tarihi IS NULL OR dogum_tarihi > '1900-01-01'),
    CONSTRAINT CK_UYE_durum  CHECK (durum IN (N'Aktif', N'Pasif', N'Dondurulmus')),
    -- Parola ASLA düz metin saklanmaz: yalnızca 60 karakterlik BCrypt hash formatı kabul edilir
    CONSTRAINT CK_UYE_sifre_hash CHECK (sifre_hash LIKE '$2[aby]$[1-3][0-9]$%' AND LEN(sifre_hash) = 60)
);

-- 3.3 Üyelikler (üye + paket + geçerlilik aralığı)
--     aktif_mi = 0 : üyelik iptal edilmiş / dondurulmuş veya süresi dolup kapatılmış
CREATE TABLE dbo.UYELIK (
    uyelik_id         INT IDENTITY(1,1) NOT NULL,
    uye_id            INT               NOT NULL,
    paket_id          INT               NOT NULL,
    baslangic_tarihi  DATE              NOT NULL,
    bitis_tarihi      DATE              NOT NULL,
    aktif_mi          BIT               NOT NULL CONSTRAINT DF_UYELIK_aktif DEFAULT (1),
    CONSTRAINT PK_UYELIK         PRIMARY KEY (uyelik_id),
    -- ODEME tablosundaki (uyelik_id, uye_id) bileşik FK'sı için hedef anahtar
    CONSTRAINT UQ_UYELIK_uyelik_uye UNIQUE (uyelik_id, uye_id),
    CONSTRAINT FK_UYELIK_UYE     FOREIGN KEY (uye_id)   REFERENCES dbo.UYE(uye_id),
    CONSTRAINT FK_UYELIK_PAKET   FOREIGN KEY (paket_id) REFERENCES dbo.UYELIK_PAKETI(paket_id),
    CONSTRAINT CK_UYELIK_tarih   CHECK (bitis_tarihi > baslangic_tarihi)
);

-- 3.4 Antrenörler
CREATE TABLE dbo.ANTRENOR (
    antrenor_id       INT IDENTITY(1,1) NOT NULL,
    ad                NVARCHAR(50)      NOT NULL,
    soyad             NVARCHAR(50)      NOT NULL,
    uzmanlik_alani    NVARCHAR(100)     NULL,
    telefon           VARCHAR(15)       NULL,
    email             NVARCHAR(120)     NOT NULL,
    sifre_hash        VARCHAR(100)      NOT NULL,
    ise_giris_tarihi  DATE              NOT NULL CONSTRAINT DF_ANTRENOR_giris DEFAULT (CAST(dbo.fn_Simdi() AS DATE)),
    aktif_mi          BIT               NOT NULL CONSTRAINT DF_ANTRENOR_aktif DEFAULT (1),
    CONSTRAINT PK_ANTRENOR       PRIMARY KEY (antrenor_id),
    CONSTRAINT UQ_ANTRENOR_email UNIQUE (email),
    CONSTRAINT CK_ANTRENOR_email CHECK (email LIKE N'%_@_%._%'),
    CONSTRAINT CK_ANTRENOR_sifre_hash CHECK (sifre_hash LIKE '$2[aby]$[1-3][0-9]$%' AND LEN(sifre_hash) = 60)
);

-- 3.5 Dersler (ders tanımı; zaman bilgisi DERS_PROGRAMI'ndadır)
CREATE TABLE dbo.DERS (
    ders_id               INT IDENTITY(1,1) NOT NULL,
    ders_adi              NVARCHAR(100)     NOT NULL,
    kategori              NVARCHAR(50)      NOT NULL,
    aciklama              NVARCHAR(500)     NULL,
    varsayilan_kontenjan  INT               NOT NULL CONSTRAINT DF_DERS_kontenjan DEFAULT (20),
    sure_dakika           INT               NOT NULL CONSTRAINT DF_DERS_sure DEFAULT (60),
    CONSTRAINT PK_DERS            PRIMARY KEY (ders_id),
    CONSTRAINT UQ_DERS_adi        UNIQUE (ders_adi),
    CONSTRAINT CK_DERS_kontenjan  CHECK (varsayilan_kontenjan > 0),
    CONSTRAINT CK_DERS_sure       CHECK (sure_dakika BETWEEN 10 AND 240)
);

-- 3.6 Haftalık ders programı
CREATE TABLE dbo.DERS_PROGRAMI (
    program_id       INT IDENTITY(1,1) NOT NULL,
    ders_id          INT               NOT NULL,
    antrenor_id      INT               NOT NULL,
    salon_bolumu     NVARCHAR(50)      NOT NULL,
    gun_adi          NVARCHAR(10)      NOT NULL,
    baslangic_saati  TIME(0)           NOT NULL,
    bitis_saati      TIME(0)           NOT NULL,
    kontenjan        INT               NOT NULL,
    CONSTRAINT PK_DERS_PROGRAMI   PRIMARY KEY (program_id),
    CONSTRAINT FK_PROGRAM_DERS     FOREIGN KEY (ders_id)     REFERENCES dbo.DERS(ders_id),
    CONSTRAINT FK_PROGRAM_ANTRENOR FOREIGN KEY (antrenor_id) REFERENCES dbo.ANTRENOR(antrenor_id),
    CONSTRAINT CK_PROGRAM_gun      CHECK (gun_adi IN (N'Pazartesi', N'Salı', N'Çarşamba', N'Perşembe', N'Cuma', N'Cumartesi', N'Pazar')),
    CONSTRAINT CK_PROGRAM_saat     CHECK (bitis_saati > baslangic_saati),
    CONSTRAINT CK_PROGRAM_kontenjan CHECK (kontenjan > 0),
    -- Bir antrenör aynı gün aynı saatte iki ders başlatamaz
    CONSTRAINT UQ_PROGRAM_antrenor_zaman UNIQUE (antrenor_id, gun_adi, baslangic_saati),
    -- Aynı salon bölümünde aynı gün aynı saatte iki ders başlatılamaz
    CONSTRAINT UQ_PROGRAM_salon_zaman    UNIQUE (salon_bolumu, gun_adi, baslangic_saati)
);

-- 3.7 Ders kayıtları
CREATE TABLE dbo.DERS_KAYIT (
    kayit_id      INT IDENTITY(1,1) NOT NULL,
    program_id    INT               NOT NULL,
    uye_id        INT               NOT NULL,
    kayit_tarihi  DATETIME2(0)      NOT NULL CONSTRAINT DF_KAYIT_tarih DEFAULT (dbo.fn_Simdi()),
    durum         NVARCHAR(10)      NOT NULL CONSTRAINT DF_KAYIT_durum DEFAULT (N'Aktif'),
    CONSTRAINT PK_DERS_KAYIT     PRIMARY KEY (kayit_id),
    CONSTRAINT FK_KAYIT_PROGRAM  FOREIGN KEY (program_id) REFERENCES dbo.DERS_PROGRAMI(program_id) ON DELETE CASCADE,
    CONSTRAINT FK_KAYIT_UYE      FOREIGN KEY (uye_id)     REFERENCES dbo.UYE(uye_id),
    CONSTRAINT UQ_KAYIT_program_uye UNIQUE (program_id, uye_id),
    CONSTRAINT CK_KAYIT_durum    CHECK (durum IN (N'Aktif', N'Iptal'))
);

-- 3.8 Salon (turnike) girişleri
CREATE TABLE dbo.SALON_GIRIS (
    giris_id      INT IDENTITY(1,1) NOT NULL,
    uye_id        INT               NOT NULL,
    giris_zamani  DATETIME2(0)      NOT NULL CONSTRAINT DF_GIRIS_zaman DEFAULT (dbo.fn_Simdi()),
    cikis_zamani  DATETIME2(0)      NULL,
    turnike_no    TINYINT           NOT NULL CONSTRAINT DF_GIRIS_turnike DEFAULT (1),
    CONSTRAINT PK_SALON_GIRIS  PRIMARY KEY (giris_id),
    CONSTRAINT FK_GIRIS_UYE    FOREIGN KEY (uye_id) REFERENCES dbo.UYE(uye_id),
    CONSTRAINT CK_GIRIS_cikis  CHECK (cikis_zamani IS NULL OR cikis_zamani > giris_zamani),
    CONSTRAINT CK_GIRIS_turnike CHECK (turnike_no BETWEEN 1 AND 10)
);

-- 3.9 Ödemeler
--     (uyelik_id, uye_id) bileşik FK: ödemenin üyesi, ödemenin ait olduğu üyeliğin üyesiyle
--     aynı olmak zorundadır. Böylece spec'te istenen uye_id sütunu tutarsızlık üretemez.
CREATE TABLE dbo.ODEME (
    odeme_id       INT IDENTITY(1,1) NOT NULL,
    uye_id         INT               NOT NULL,
    uyelik_id      INT               NOT NULL,
    tutar          DECIMAL(10,2)     NOT NULL,
    odeme_tarihi   DATETIME2(0)      NOT NULL CONSTRAINT DF_ODEME_tarih DEFAULT (dbo.fn_Simdi()),
    odeme_yontemi  NVARCHAR(20)      NOT NULL,
    durum          NVARCHAR(15)      NOT NULL CONSTRAINT DF_ODEME_durum DEFAULT (N'Tamamlandi'),
    CONSTRAINT PK_ODEME          PRIMARY KEY (odeme_id),
    CONSTRAINT FK_ODEME_UYE      FOREIGN KEY (uye_id) REFERENCES dbo.UYE(uye_id),
    CONSTRAINT FK_ODEME_UYELIK   FOREIGN KEY (uyelik_id, uye_id) REFERENCES dbo.UYELIK(uyelik_id, uye_id),
    CONSTRAINT CK_ODEME_tutar    CHECK (tutar > 0),
    CONSTRAINT CK_ODEME_yontem   CHECK (odeme_yontemi IN (N'Kredi Karti', N'Nakit', N'Havale')),
    CONSTRAINT CK_ODEME_durum    CHECK (durum IN (N'Tamamlandi', N'Beklemede', N'Iade'))
);

-- 3.10 Yöneticiler
CREATE TABLE dbo.YONETICI (
    yonetici_id    INT IDENTITY(1,1) NOT NULL,
    ad             NVARCHAR(50)      NOT NULL,
    soyad          NVARCHAR(50)      NOT NULL,
    email          NVARCHAR(120)     NOT NULL,
    sifre_hash     VARCHAR(100)      NOT NULL,
    aktif_mi       BIT               NOT NULL CONSTRAINT DF_YONETICI_aktif DEFAULT (1),
    CONSTRAINT PK_YONETICI       PRIMARY KEY (yonetici_id),
    CONSTRAINT UQ_YONETICI_email UNIQUE (email),
    CONSTRAINT CK_YONETICI_sifre_hash CHECK (sifre_hash LIKE '$2[aby]$[1-3][0-9]$%' AND LEN(sifre_hash) = 60)
);

-- 3.11 Vücut ölçüm / gelişim takibi
--      vki (vücut kitle indeksi) kalıcı olmayan hesaplanmış sütundur; saklanmadığı için 3NF'yi bozmaz.
CREATE TABLE dbo.OLCUM_KAYDI (
    olcum_id      INT IDENTITY(1,1) NOT NULL,
    uye_id        INT               NOT NULL,
    antrenor_id   INT               NULL,
    olcum_tarihi  DATE              NOT NULL CONSTRAINT DF_OLCUM_tarih DEFAULT (CAST(dbo.fn_Simdi() AS DATE)),
    kilo_kg       DECIMAL(5,2)      NOT NULL,
    boy_cm        DECIMAL(5,2)      NOT NULL,
    yag_orani     DECIMAL(4,2)      NULL,
    notlar        NVARCHAR(300)     NULL,
    vki AS CAST(kilo_kg / ((boy_cm / 100.0) * (boy_cm / 100.0)) AS DECIMAL(5,2)),
    CONSTRAINT PK_OLCUM_KAYDI     PRIMARY KEY (olcum_id),
    CONSTRAINT FK_OLCUM_UYE       FOREIGN KEY (uye_id)      REFERENCES dbo.UYE(uye_id),
    CONSTRAINT FK_OLCUM_ANTRENOR  FOREIGN KEY (antrenor_id) REFERENCES dbo.ANTRENOR(antrenor_id),
    CONSTRAINT CK_OLCUM_kilo      CHECK (kilo_kg BETWEEN 20 AND 400),
    CONSTRAINT CK_OLCUM_boy       CHECK (boy_cm BETWEEN 100 AND 250),
    CONSTRAINT CK_OLCUM_yag       CHECK (yag_orani IS NULL OR yag_orani BETWEEN 2 AND 70)
);
GO

/* ---------------------------------------------------------------------
   4. INDEX'LER (sık sorgulanan / FK sütunları)
   --------------------------------------------------------------------- */
CREATE INDEX IX_UYELIK_uye_bitis     ON dbo.UYELIK (uye_id, bitis_tarihi) INCLUDE (baslangic_tarihi, aktif_mi, paket_id);
CREATE INDEX IX_UYELIK_paket         ON dbo.UYELIK (paket_id);
CREATE INDEX IX_PROGRAM_antrenor     ON dbo.DERS_PROGRAMI (antrenor_id);
CREATE INDEX IX_PROGRAM_ders         ON dbo.DERS_PROGRAMI (ders_id);
CREATE INDEX IX_PROGRAM_gun          ON dbo.DERS_PROGRAMI (gun_adi, baslangic_saati);
CREATE INDEX IX_KAYIT_program_durum  ON dbo.DERS_KAYIT (program_id, durum);
CREATE INDEX IX_KAYIT_uye            ON dbo.DERS_KAYIT (uye_id);
CREATE INDEX IX_GIRIS_uye_zaman      ON dbo.SALON_GIRIS (uye_id, giris_zamani DESC);
CREATE INDEX IX_GIRIS_zaman          ON dbo.SALON_GIRIS (giris_zamani DESC);
CREATE INDEX IX_ODEME_tarih          ON dbo.ODEME (odeme_tarihi) INCLUDE (tutar, durum, uyelik_id);
CREATE INDEX IX_ODEME_uye            ON dbo.ODEME (uye_id);
CREATE INDEX IX_OLCUM_uye_tarih      ON dbo.OLCUM_KAYDI (uye_id, olcum_tarihi DESC);
GO

/* ---------------------------------------------------------------------
   5. TRIGGER'LAR
   --------------------------------------------------------------------- */

/* 5.1 ÜYELİĞİ BİTMİŞ ÜYENİN SALONA GİRİŞİNİ ENGELLE
   Kural: Girişin yapıldığı gün (giris_zamani'nın tarihi; canlı kullanımda dbo.fn_Simdi())
   üyenin aktif_mi = 1 ve baslangic_tarihi <= gün <= bitis_tarihi olan bir UYELIK
   kaydı olmalı ve üyenin durumu 'Aktif' olmalıdır. Aksi halde işlem geri alınır.
   Hata kodları (API bunları yakalar):
     50001 : üyelik yok / süresi dolmuş
     50002 : üye hesabı pasif / dondurulmuş
     50003 : gelecek tarihli giriş
     50004 : üye zaten salonda (bugünkü girişinin çıkışı yapılmamış)                  */
CREATE OR ALTER TRIGGER dbo.trg_SalonGiris_UyelikKontrol
ON dbo.SALON_GIRIS
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (SELECT 1 FROM inserted WHERE giris_zamani > DATEADD(MINUTE, 5, dbo.fn_Simdi()))
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50003, N'Gelecek tarihli salon girişi kaydedilemez.', 1;
    END;

    IF EXISTS (SELECT 1 FROM inserted i
               JOIN dbo.UYE u ON u.uye_id = i.uye_id
               WHERE u.durum <> N'Aktif')
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50002, N'Erişim engellendi: Üye hesabı pasif veya dondurulmuş durumda.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.UYELIK m
            WHERE m.uye_id = i.uye_id
              AND m.aktif_mi = 1
              AND m.baslangic_tarihi <= CAST(i.giris_zamani AS DATE)
              AND m.bitis_tarihi     >= CAST(i.giris_zamani AS DATE)
        )
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50001, N'Erişim engellendi: Üyelik süresi dolmuş veya aktif bir üyelik bulunamadı.', 1;
    END;

    -- Aynı gün içinde çıkış yapmadan ikinci giriş (kart paylaşımı / turnike hatası) engellenir
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.SALON_GIRIS g
          ON g.uye_id = i.uye_id
         AND g.giris_id <> i.giris_id
         AND g.cikis_zamani IS NULL
         AND CAST(g.giris_zamani AS DATE) = CAST(i.giris_zamani AS DATE)
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'Üye zaten salonda: Önce çıkış yapılmalıdır.', 1;
    END;
END;
GO

/* 5.2 DERS KONTENJAN KONTROLÜ
   DERS_KAYIT'a INSERT yapılırken ya da iptal edilmiş bir kayıt tekrar 'Aktif'e
   çekilirken (UPDATE) çalışır.
     50010 : ders kontenjanı dolu
     50011 : aktif üyeliği olmayan üye derse kayıt olamaz                             */
CREATE OR ALTER TRIGGER dbo.trg_DersKayit_KontenjanKontrol
ON dbo.DERS_KAYIT
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted WHERE durum = N'Aktif') RETURN;

    DECLARE @bugun DATE = CAST(dbo.fn_Simdi() AS DATE);

    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.durum = N'Aktif'
          AND NOT EXISTS (SELECT 1 FROM dbo.UYELIK m
                          WHERE m.uye_id = i.uye_id AND m.aktif_mi = 1
                            AND m.baslangic_tarihi <= @bugun AND m.bitis_tarihi >= @bugun)
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50011, N'Derse kayıt yapılamaz: Üyenin aktif bir üyeliği bulunmuyor.', 1;
    END;

    -- Etkilenen her program için aktif kayıt sayısı kontenjanı aşıyor mu?
    IF EXISTS (
        SELECT 1
        FROM dbo.DERS_PROGRAMI p
        JOIN (SELECT DISTINCT program_id FROM inserted WHERE durum = N'Aktif') x
             ON x.program_id = p.program_id
        WHERE (SELECT COUNT(*) FROM dbo.DERS_KAYIT k
               WHERE k.program_id = p.program_id AND k.durum = N'Aktif') > p.kontenjan
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50010, N'Derse kayıt yapılamaz: Ders kontenjanı dolu.', 1;
    END;
END;
GO

/* ---------------------------------------------------------------------
   6. VIEW'LAR
   --------------------------------------------------------------------- */

-- 6.1 Ders programı (gün sıralaması ve anlık doluluk ile)
CREATE OR ALTER VIEW dbo.vw_DersProgrami
AS
SELECT  p.program_id,
        p.ders_id,
        d.ders_adi,
        d.kategori,
        p.antrenor_id,
        a.ad + N' ' + a.soyad                         AS antrenor_adi,
        p.salon_bolumu,
        p.gun_adi,
        CASE p.gun_adi WHEN N'Pazartesi' THEN 1 WHEN N'Salı' THEN 2 WHEN N'Çarşamba' THEN 3
                       WHEN N'Perşembe' THEN 4 WHEN N'Cuma' THEN 5 WHEN N'Cumartesi' THEN 6
                       ELSE 7 END                     AS gun_sira,
        p.baslangic_saati,
        p.bitis_saati,
        p.kontenjan,
        ISNULL(k.kayitli, 0)                          AS kayitli_uye_sayisi,
        p.kontenjan - ISNULL(k.kayitli, 0)            AS bos_yer
FROM dbo.DERS_PROGRAMI p
JOIN dbo.DERS     d ON d.ders_id     = p.ders_id
JOIN dbo.ANTRENOR a ON a.antrenor_id = p.antrenor_id
LEFT JOIN (SELECT program_id, COUNT(*) AS kayitli
           FROM dbo.DERS_KAYIT WHERE durum = N'Aktif'
           GROUP BY program_id) k ON k.program_id = p.program_id;
GO

-- 6.2 EN DOLU DERSLER (seans bazında). View içinde ORDER BY kullanılamadığı için
--     doluluk_sirasi sütunu verilir; sorguda ORDER BY doluluk_sirasi ile sıralanır.
CREATE OR ALTER VIEW dbo.vw_EnDoluDersler
AS
SELECT  v.program_id,
        v.ders_id,
        v.ders_adi,
        v.kategori,
        v.antrenor_adi,
        v.salon_bolumu,
        v.gun_adi,
        v.baslangic_saati,
        v.bitis_saati,
        v.kontenjan,
        v.kayitli_uye_sayisi,
        v.bos_yer,
        CAST(100.0 * v.kayitli_uye_sayisi / v.kontenjan AS DECIMAL(5,2)) AS doluluk_orani,
        DENSE_RANK() OVER (ORDER BY CAST(100.0 * v.kayitli_uye_sayisi / v.kontenjan AS DECIMAL(5,2)) DESC,
                                    v.kayitli_uye_sayisi DESC)            AS doluluk_sirasi
FROM dbo.vw_DersProgrami v;
GO

-- 6.3 Ders bazında toplam doluluk (bir dersin tüm seansları birlikte)
CREATE OR ALTER VIEW dbo.vw_DersBazliDoluluk
AS
SELECT  d.ders_id,
        d.ders_adi,
        d.kategori,
        COUNT(v.program_id)                          AS seans_sayisi,
        ISNULL(SUM(v.kontenjan), 0)                  AS toplam_kontenjan,
        ISNULL(SUM(v.kayitli_uye_sayisi), 0)         AS toplam_kayit,
        CAST(CASE WHEN SUM(v.kontenjan) > 0
                  THEN 100.0 * SUM(v.kayitli_uye_sayisi) / SUM(v.kontenjan) ELSE 0 END
             AS DECIMAL(5,2))                        AS doluluk_orani
FROM dbo.DERS d
LEFT JOIN dbo.vw_DersProgrami v ON v.ders_id = d.ders_id
GROUP BY d.ders_id, d.ders_adi, d.kategori;
GO

-- 6.4 AYLIK GELİR (yıl / ay / paket kırılımı) - sadece tamamlanan ödemeler
CREATE OR ALTER VIEW dbo.vw_AylikGelir
AS
SELECT  YEAR(o.odeme_tarihi)   AS yil,
        MONTH(o.odeme_tarihi)  AS ay,
        p.paket_id,
        p.paket_adi,
        COUNT(*)               AS odeme_adedi,
        SUM(o.tutar)           AS toplam_tutar
FROM dbo.ODEME o
JOIN dbo.UYELIK        u ON u.uyelik_id = o.uyelik_id
JOIN dbo.UYELIK_PAKETI p ON p.paket_id  = u.paket_id
WHERE o.durum = N'Tamamlandi'
GROUP BY YEAR(o.odeme_tarihi), MONTH(o.odeme_tarihi), p.paket_id, p.paket_adi;
GO

-- 6.5 Her üyenin güncel üyelik durumu ve kalan gün sayısı
--     son_bitis_tarihi: ileri tarihli yenilemeler dahil en son geçerli gün
CREATE OR ALTER VIEW dbo.vw_UyeAktifUyelik
AS
SELECT  u.uye_id,
        u.ad,
        u.soyad,
        u.email,
        u.tc_no,
        u.durum                                   AS uye_durum,
        g.uyelik_id,
        g.paket_id,
        g.paket_adi,
        g.baslangic_tarihi,
        g.bitis_tarihi,
        s.son_bitis_tarihi,
        CASE WHEN g.uyelik_id IS NULL THEN 0
             ELSE DATEDIFF(DAY, CAST(dbo.fn_Simdi() AS DATE), s.son_bitis_tarihi) END AS kalan_gun,
        CAST(CASE WHEN g.uyelik_id IS NOT NULL AND u.durum = N'Aktif' THEN 1 ELSE 0 END AS BIT) AS uyelik_gecerli
FROM dbo.UYE u
OUTER APPLY (
    SELECT TOP (1) m.uyelik_id, m.paket_id, p.paket_adi, m.baslangic_tarihi, m.bitis_tarihi
    FROM dbo.UYELIK m
    JOIN dbo.UYELIK_PAKETI p ON p.paket_id = m.paket_id
    WHERE m.uye_id = u.uye_id AND m.aktif_mi = 1
      AND m.baslangic_tarihi <= CAST(dbo.fn_Simdi() AS DATE)
      AND m.bitis_tarihi     >= CAST(dbo.fn_Simdi() AS DATE)
    ORDER BY m.bitis_tarihi DESC
) g
OUTER APPLY (
    SELECT MAX(m.bitis_tarihi) AS son_bitis_tarihi
    FROM dbo.UYELIK m
    WHERE m.uye_id = u.uye_id AND m.aktif_mi = 1
      AND m.bitis_tarihi >= CAST(dbo.fn_Simdi() AS DATE)
) s;
GO

-- 6.6 Süresi 7 gün içinde dolacak üyelikler
CREATE OR ALTER VIEW dbo.vw_SuresiYaklasanUyelikler
AS
SELECT uye_id, ad, soyad, email, paket_adi, son_bitis_tarihi AS bitis_tarihi, kalan_gun
FROM dbo.vw_UyeAktifUyelik
WHERE uyelik_gecerli = 1 AND kalan_gun BETWEEN 0 AND 7;
GO

/* ---------------------------------------------------------------------
   7. STORED PROCEDURE'LER
   --------------------------------------------------------------------- */

/* 7.1 ÜYELİK SATIN AL / YENİLE  (UYELIK + ODEME tek transaction'da)
   @baslangic_tarihi verilmezse: üyenin süren bir üyeliği varsa onun bitişinin
   ertesi günü (yenileme), yoksa bugün başlar.
   Hata kodları: 50020-50024                                                        */
CREATE OR ALTER PROCEDURE dbo.sp_UyelikSatinAl
    @uye_id           INT,
    @paket_id         INT,
    @odeme_yontemi    NVARCHAR(20),
    @baslangic_tarihi DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;   -- herhangi bir hatada transaction otomatik geri alınır

    DECLARE @bugun DATE = CAST(dbo.fn_Simdi() AS DATE),
            @sure_gun INT, @ucret DECIMAL(10,2), @bitis DATE,
            @uyelik_id INT, @odeme_id INT;

    IF NOT EXISTS (SELECT 1 FROM dbo.UYE WHERE uye_id = @uye_id)
        THROW 50020, N'Üye bulunamadı.', 1;

    IF EXISTS (SELECT 1 FROM dbo.UYE WHERE uye_id = @uye_id AND durum = N'Pasif')
        THROW 50021, N'Pasif durumdaki üyeye paket satılamaz.', 1;

    SELECT @sure_gun = sure_gun, @ucret = ucret
    FROM dbo.UYELIK_PAKETI
    WHERE paket_id = @paket_id AND aktif_mi = 1;

    IF @sure_gun IS NULL
        THROW 50022, N'Paket bulunamadı veya satışta değil.', 1;

    IF @odeme_yontemi NOT IN (N'Kredi Karti', N'Nakit', N'Havale')
        THROW 50023, N'Geçersiz ödeme yöntemi. (Kredi Karti / Nakit / Havale)', 1;

    IF @baslangic_tarihi IS NULL
        SELECT @baslangic_tarihi = ISNULL(DATEADD(DAY, 1, MAX(bitis_tarihi)), @bugun)
        FROM dbo.UYELIK
        WHERE uye_id = @uye_id AND aktif_mi = 1 AND bitis_tarihi >= @bugun;

    IF @baslangic_tarihi < @bugun
        THROW 50024, N'Üyelik başlangıç tarihi geçmiş bir tarih olamaz.', 1;

    SET @bitis = DATEADD(DAY, @sure_gun, @baslangic_tarihi);

    BEGIN TRY
        BEGIN TRANSACTION;

            INSERT INTO dbo.UYELIK (uye_id, paket_id, baslangic_tarihi, bitis_tarihi, aktif_mi)
            VALUES (@uye_id, @paket_id, @baslangic_tarihi, @bitis, 1);
            SET @uyelik_id = SCOPE_IDENTITY();

            INSERT INTO dbo.ODEME (uye_id, uyelik_id, tutar, odeme_tarihi, odeme_yontemi, durum)
            VALUES (@uye_id, @uyelik_id, @ucret, dbo.fn_Simdi(), @odeme_yontemi, N'Tamamlandi');
            SET @odeme_id = SCOPE_IDENTITY();

            -- Dondurulmuş üye yeni paket aldığında hesabı tekrar aktifleşir
            UPDATE dbo.UYE SET durum = N'Aktif' WHERE uye_id = @uye_id AND durum = N'Dondurulmus';

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @uyelik_id        AS uyelik_id,
           @odeme_id         AS odeme_id,
           @baslangic_tarihi AS baslangic_tarihi,
           @bitis            AS bitis_tarihi,
           @ucret            AS tutar;
END;
GO

/* 7.2 AYLIK GELİR RAPORU
   İki sonuç kümesi döner:
     1) Ay bazında özet  : yil, ay, toplam_gelir, odeme_adedi, ortalama_odeme, iade_tutari
     2) Paket dağılımı   : yil, ay, paket_adi, odeme_adedi, toplam_tutar, gelir_payi (%)
   @yil / @ay NULL ise tüm dönemler listelenir.                                       */
CREATE OR ALTER PROCEDURE dbo.sp_AylikGelirRaporu
    @yil INT = NULL,
    @ay  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT  YEAR(o.odeme_tarihi)                                         AS yil,
            MONTH(o.odeme_tarihi)                                        AS ay,
            SUM(CASE WHEN o.durum = N'Tamamlandi' THEN o.tutar ELSE 0 END) AS toplam_gelir,
            SUM(CASE WHEN o.durum = N'Tamamlandi' THEN 1 ELSE 0 END)       AS odeme_adedi,
            CAST(AVG(CASE WHEN o.durum = N'Tamamlandi' THEN o.tutar END) AS DECIMAL(10,2)) AS ortalama_odeme,
            SUM(CASE WHEN o.durum = N'Iade' THEN o.tutar ELSE 0 END)       AS iade_tutari
    FROM dbo.ODEME o
    WHERE (@yil IS NULL OR YEAR(o.odeme_tarihi)  = @yil)
      AND (@ay  IS NULL OR MONTH(o.odeme_tarihi) = @ay)
    GROUP BY YEAR(o.odeme_tarihi), MONTH(o.odeme_tarihi)
    ORDER BY yil, ay;

    SELECT  g.yil, g.ay, g.paket_id, g.paket_adi, g.odeme_adedi, g.toplam_tutar,
            CAST(100.0 * g.toplam_tutar / SUM(g.toplam_tutar) OVER (PARTITION BY g.yil, g.ay)
                 AS DECIMAL(5,2)) AS gelir_payi
    FROM dbo.vw_AylikGelir g
    WHERE (@yil IS NULL OR g.yil = @yil)
      AND (@ay  IS NULL OR g.ay  = @ay)
    ORDER BY g.yil, g.ay, g.toplam_tutar DESC;
END;
GO

/* 7.3 Süresi dolan üyelikleri kapat (gece çalışacak bakım işi olarak düşünülebilir) */
CREATE OR ALTER PROCEDURE dbo.sp_SuresiDolanUyelikleriKapat
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.UYELIK
    SET aktif_mi = 0
    WHERE aktif_mi = 1 AND bitis_tarihi < CAST(dbo.fn_Simdi() AS DATE);

    SELECT @@ROWCOUNT AS kapatilan_uyelik_sayisi;
END;
GO

/* 7.4 KULLANICI TANIMLI FONKSİYON: üyenin kalan üyelik günü
   Üyenin süren ve ileri tarihli (yenileme) aktif üyeliklerinin en son bitiş
   gününe kaç gün kaldığını döndürür; geçerli üyeliği yoksa 0 döner.
   Kalan gün tabloda saklanmaz (hesaplanabilen değer), her sorguda bu fonksiyonla bulunur. */
CREATE OR ALTER FUNCTION dbo.fn_KalanGun (@uye_id INT)
RETURNS INT
AS
BEGIN
    DECLARE @bugun DATE = CAST(dbo.fn_Simdi() AS DATE),
            @son   DATE;

    SELECT @son = MAX(bitis_tarihi)
    FROM dbo.UYELIK
    WHERE uye_id = @uye_id
      AND aktif_mi = 1
      AND bitis_tarihi >= @bugun
      AND EXISTS (SELECT 1 FROM dbo.UYELIK s           -- bugün geçerli bir üyelik olmalı
                  WHERE s.uye_id = @uye_id AND s.aktif_mi = 1
                    AND @bugun BETWEEN s.baslangic_tarihi AND s.bitis_tarihi);

    RETURN ISNULL(DATEDIFF(DAY, @bugun, @son), 0);
END;
GO

/* ---------------------------------------------------------------------
   8. ÖRNEK VERİLER
   Tarihler bugüne göre (dbo.fn_Simdi) hesaplanır; script ne zaman çalışırsa
   çalışsın aktif / süresi dolmuş üyeler doğru kurulur.
   Tüm örnek kullanıcıların şifresi: Kuvvet#Hedef47
   (Parola politikasına uygundur; BCrypt cost 12 ile hash'lenmiş hali saklanır.)
   --------------------------------------------------------------------- */
DECLARE @h VARCHAR(100) = '$2a$12$QW8XBCYQURfhS3O633N.eeqT13Gm/KZaMv6EnIVc.pSpu9ciNMPnm';
DECLARE @b DATE = CAST(dbo.fn_Simdi() AS DATE);
DECLARE @simdi DATETIME2(0) = dbo.fn_Simdi();

-- 8.1 Yöneticiler ve personel hesapları (10 kayıt; biri işten ayrılmış: aktif_mi = 0)
INSERT INTO dbo.YONETICI (ad, soyad, email, sifre_hash, aktif_mi) VALUES
 (N'Bedirhan', N'PESCİ',    N'admin@sporsalonu.com',          @h, 1),
 (N'Kerem',    N'Doğan',    N'resepsiyon@sporsalonu.com',     @h, 1),
 (N'Sevgi',    N'Uçar',     N'sevgi.ucar@sporsalonu.com',     @h, 1),
 (N'Onur',     N'Tekin',    N'onur.tekin@sporsalonu.com',     @h, 1),
 (N'Pınar',    N'Ateş',     N'pinar.ates@sporsalonu.com',     @h, 1),
 (N'Hakan',    N'Ekinci',   N'hakan.ekinci@sporsalonu.com',   @h, 1),
 (N'Buse',     N'Turan',    N'buse.turan@sporsalonu.com',     @h, 1),
 (N'Serkan',   N'Işık',     N'serkan.isik@sporsalonu.com',    @h, 1),
 (N'Nazlı',    N'Kılıç',    N'nazli.kilic@sporsalonu.com',    @h, 1),
 (N'Volkan',   N'Sarı',     N'volkan.sari@sporsalonu.com',    @h, 0);

-- 8.2 Paketler
INSERT INTO dbo.UYELIK_PAKETI (paket_adi, sure_gun, ucret, aciklama, aktif_mi) VALUES
 (N'Öğrenci Aylık',   30,   2500.00, N'Öğrenci belgesi ile geçerli aylık paket', 1),
 (N'Aylık Standart',  30,   3000.00, N'Fitness alanı + grup dersleri', 1),
 (N'3 Aylık',         90,   5000.00, N'Üç aylık dönem paketi', 1),
 (N'6 Aylık',         180,  9000.00, N'Altı aylık paket + 1 ücretsiz ölçüm', 1),
 (N'Yıllık',          365, 10000.00, N'Bir yıl boyunca sınırsız salon girişi', 1),
 (N'Premium Yıllık',  365, 15000.00, N'Sınırsız giriş, tüm dersler, aylık ölçüm', 1);

-- 8.3 Üyeler (15 kişi)
INSERT INTO dbo.UYE (ad, soyad, tc_no, telefon, email, dogum_tarihi, sifre_hash, kayit_tarihi, durum) VALUES
 (N'Ahmet',   N'Yılmaz',   '12345678901', '05321112233', N'ahmet.yilmaz@ornek.com',  '1992-04-12', @h, DATEADD(DAY,-200,@simdi), N'Aktif'),
 (N'Ayşe',    N'Demir',    '23456789012', '05332223344', N'ayse.demir@ornek.com',    '1995-08-23', @h, DATEADD(DAY,-60, @simdi), N'Aktif'),
 (N'Mehmet',  N'Kaya',     '34567890123', '05343334455', N'mehmet.kaya@ornek.com',   '1988-01-30', @h, DATEADD(DAY,-20, @simdi), N'Aktif'),
 (N'Zeynep',  N'Çelik',    '45678901234', '05354445566', N'zeynep.celik@ornek.com',  '1999-11-05', @h, DATEADD(DAY,-100,@simdi), N'Aktif'),
 (N'Emre',    N'Şahin',    '56789012345', '05365556677', N'emre.sahin@ornek.com',    '1990-06-17', @h, DATEADD(DAY,-27, @simdi), N'Aktif'),
 (N'Elif',    N'Arslan',   '67890123456', '05376667788', N'elif.arslan@ornek.com',   '2003-02-14', @h, DATEADD(DAY,-5,  @simdi), N'Aktif'),
 (N'Burak',   N'Öztürk',   '78901234567', '05387778899', N'burak.ozturk@ornek.com',  '1985-09-09', @h, DATEADD(DAY,-150,@simdi), N'Aktif'),
 (N'Selin',   N'Koç',      '89012345678', '05398889900', N'selin.koc@ornek.com',     '1997-12-01', @h, DATEADD(DAY,-300,@simdi), N'Aktif'),
 (N'Can',     N'Aydın',    '90123456789', '05301234567', N'can.aydin@ornek.com',     '1993-03-27', @h, DATEADD(DAY,-55, @simdi), N'Aktif'),
 (N'Deniz',   N'Kurt',     '11223344556', '05312345678', N'deniz.kurt@ornek.com',    '2000-07-19', @h, DATEADD(DAY,-170,@simdi), N'Aktif'),
 (N'Oğuz',    N'Polat',    '22334455667', '05323456789', N'oguz.polat@ornek.com',    '1991-10-10', @h, DATEADD(DAY,-90, @simdi), N'Aktif'),   -- süresi dolmuş
 (N'Gizem',   N'Erdoğan',  '33445566778', '05334567890', N'gizem.erdogan@ornek.com', '1996-05-03', @h, DATEADD(DAY,-130,@simdi), N'Aktif'),   -- süresi dolmuş
 (N'Kaan',    N'Güneş',    '44556677889', '05345678901', N'kaan.gunes@ornek.com',    '2001-01-21', @h, DATEADD(DAY,-40, @simdi), N'Aktif'),   -- öğrenci paketi bitmiş
 (N'Merve',   N'Yıldız',   '55667788990', '05356789012', N'merve.yildiz@ornek.com',  '1994-08-08', @h, DATEADD(DAY,-10, @simdi), N'Dondurulmus'), -- dondurulmuş
 (N'Tolga',   N'Aksoy',    '66778899001', '05367890123', N'tolga.aksoy@ornek.com',   '1998-04-04', @h, DATEADD(DAY,-1,  @simdi), N'Aktif');   -- hiç paket almamış

-- 8.4 Antrenörler (10 kişi; 5-10 numaralılara henüz seans atanmadı, biri ayrıldı)
INSERT INTO dbo.ANTRENOR (ad, soyad, uzmanlik_alani, telefon, email, sifre_hash, ise_giris_tarihi) VALUES
 (N'Cem',    N'Tunç',    N'Fonksiyonel Antrenman & CrossFit', '05441112233', N'cem.tunc@sporsalonu.com',    @h, '2021-03-01'),
 (N'Ece',    N'Karaca',  N'Yoga & Pilates',                   '05442223344', N'ece.karaca@sporsalonu.com',  @h, '2022-06-15'),
 (N'Murat',  N'Bulut',   N'Kickboks & Kondisyon',             '05443334455', N'murat.bulut@sporsalonu.com', @h, '2020-09-01'),
 (N'Derya',  N'Sönmez',  N'Spinning & Dans',                  '05444445566', N'derya.sonmez@sporsalonu.com',@h, '2023-01-10'),
 (N'Alper',  N'Yavuz',   N'Vücut Geliştirme',                 '05445556677', N'alper.yavuz@sporsalonu.com', @h, '2024-02-01'),
 (N'İrem',   N'Başaran', N'Pilates',                          '05446667788', N'irem.basaran@sporsalonu.com',@h, '2024-09-16'),
 (N'Kadir',  N'Özdemir', N'Kuvvet & Kondisyon',               '05447778899', N'kadir.ozdemir@sporsalonu.com',@h,'2025-03-03'),
 (N'Sinem',  N'Acar',    N'Fizyoterapi & Rehabilitasyon',     '05448889900', N'sinem.acar@sporsalonu.com',  @h, '2025-07-21'),
 (N'Tuna',   N'Erdem',   N'Yüzme & Kardiyo',                  '05449990011', N'tuna.erdem@sporsalonu.com',  @h, '2026-01-12'),
 (N'Gökhan', N'Yücel',   N'Kickboks',                         '05440001122', N'gokhan.yucel@sporsalonu.com',@h, '2019-05-06');
UPDATE dbo.ANTRENOR SET aktif_mi = 0 WHERE email = N'gokhan.yucel@sporsalonu.com';   -- işten ayrılmış antrenör

-- 8.5 Dersler (6 adet)
INSERT INTO dbo.DERS (ders_adi, kategori, aciklama, varsayilan_kontenjan, sure_dakika) VALUES
 (N'CrossFit WOD',     N'Fonksiyonel', N'Yüksek yoğunluklu fonksiyonel antrenman', 12, 60),
 (N'Vinyasa Yoga',     N'Zihin-Beden', N'Akışkan yoga serisi, esneklik ve nefes',  15, 60),
 (N'Reformer Pilates', N'Zihin-Beden', N'Reformer aletiyle core güçlendirme',        4, 50),
 (N'Spinning',         N'Kardiyo',     N'Ritimli bisiklet antrenmanı',              20, 45),
 (N'Kickboks',         N'Dövüş',       N'Teknik + kondisyon odaklı kickboks',       14, 60),
 (N'Zumba',            N'Dans',        N'Latin ritimleriyle eğlenceli kardiyo',     25, 50);

-- 8.6 Haftalık ders programı (14 seans)
INSERT INTO dbo.DERS_PROGRAMI (ders_id, antrenor_id, salon_bolumu, gun_adi, baslangic_saati, bitis_saati, kontenjan) VALUES
 (1, 1, N'Fonksiyonel Alan', N'Pazartesi', '18:00', '19:00', 12),
 (4, 4, N'Spinning Stüdyosu', N'Pazartesi', '19:30', '20:15', 20),
 (2, 2, N'Stüdyo A',          N'Salı',      '08:00', '09:00', 15),
 (5, 3, N'Dövüş Salonu',      N'Salı',      '19:00', '20:00', 14),
 (3, 2, N'Pilates Odası',     N'Çarşamba',  '10:00', '10:50', 3),   -- küçük kontenjan (trigger testi)
 (1, 1, N'Fonksiyonel Alan',  N'Çarşamba',  '18:00', '19:00', 12),
 (6, 4, N'Stüdyo A',          N'Çarşamba',  '20:00', '20:50', 25),
 (4, 4, N'Spinning Stüdyosu', N'Perşembe',  '07:00', '07:45', 20),
 (2, 2, N'Stüdyo A',          N'Perşembe',  '19:00', '20:00', 15),
 (5, 3, N'Dövüş Salonu',      N'Cuma',      '18:30', '19:30', 14),
 (3, 2, N'Pilates Odası',     N'Cuma',      '11:00', '11:50', 4),
 (1, 1, N'Fonksiyonel Alan',  N'Cumartesi', '11:00', '12:00', 12),
 (6, 4, N'Stüdyo A',          N'Cumartesi', '14:00', '14:50', 25),
 (2, 2, N'Stüdyo A',          N'Pazar',     '10:00', '11:00', 15);

-- 8.7 Üyelikler (geçmiş + güncel)
--      uyelik_id sırası yorumlarda belirtilmiştir.
INSERT INTO dbo.UYELIK (uye_id, paket_id, baslangic_tarihi, bitis_tarihi, aktif_mi) VALUES
 ( 1, 2, DATEADD(DAY,-200,@b), DATEADD(DAY,-170,@b), 1),  -- 1  Ahmet  eski aylık
 ( 1, 5, DATEADD(DAY,-169,@b), DATEADD(DAY, 196,@b), 1),  -- 2  Ahmet  yıllık (aktif)
 ( 2, 3, DATEADD(DAY,-60, @b), DATEADD(DAY, 30, @b), 1),  -- 3  Ayşe   3 aylık (aktif)
 ( 3, 2, DATEADD(DAY,-20, @b), DATEADD(DAY, 10, @b), 1),  -- 4  Mehmet aylık (aktif)
 ( 4, 4, DATEADD(DAY,-100,@b), DATEADD(DAY, 80, @b), 1),  -- 5  Zeynep 6 aylık (aktif)
 ( 5, 2, DATEADD(DAY,-27, @b), DATEADD(DAY, 3,  @b), 1),  -- 6  Emre   aylık (3 gün kaldı)
 ( 6, 1, DATEADD(DAY,-5,  @b), DATEADD(DAY, 25, @b), 1),  -- 7  Elif   öğrenci aylık (aktif)
 ( 7, 3, DATEADD(DAY,-150,@b), DATEADD(DAY,-60, @b), 1),  -- 8  Burak  eski 3 aylık
 ( 7, 3, DATEADD(DAY,-59, @b), DATEADD(DAY, 31, @b), 1),  -- 9  Burak  yenileme (aktif)
 ( 8, 6, DATEADD(DAY,-300,@b), DATEADD(DAY, 65, @b), 1),  -- 10 Selin  premium yıllık (aktif)
 ( 9, 2, DATEADD(DAY,-55, @b), DATEADD(DAY,-25, @b), 1),  -- 11 Can    eski aylık
 ( 9, 2, DATEADD(DAY,-24, @b), DATEADD(DAY, 6,  @b), 1),  -- 12 Can    yenileme (6 gün kaldı)
 (10, 4, DATEADD(DAY,-170,@b), DATEADD(DAY, 10, @b), 1),  -- 13 Deniz  6 aylık (aktif)
 (11, 2, DATEADD(DAY,-90, @b), DATEADD(DAY,-60, @b), 1),  -- 14 Oğuz   SÜRESİ DOLMUŞ
 (12, 3, DATEADD(DAY,-130,@b), DATEADD(DAY,-40, @b), 1),  -- 15 Gizem  SÜRESİ DOLMUŞ
 (13, 1, DATEADD(DAY,-40, @b), DATEADD(DAY,-10, @b), 1),  -- 16 Kaan   öğrenci aylık, SÜRESİ DOLMUŞ
 (14, 2, DATEADD(DAY,-10, @b), DATEADD(DAY, 20, @b), 0);  -- 17 Merve  DONDURULMUŞ (aktif_mi = 0)

-- 8.8 Ödemeler (her üyelik için; biri iade)
INSERT INTO dbo.ODEME (uye_id, uyelik_id, tutar, odeme_tarihi, odeme_yontemi, durum) VALUES
 ( 1,  1,  3000.00, DATEADD(HOUR, 10, CAST(DATEADD(DAY,-200,@b) AS DATETIME2(0))), N'Nakit',       N'Tamamlandi'),
 ( 1,  2, 10000.00, DATEADD(HOUR, 11, CAST(DATEADD(DAY,-169,@b) AS DATETIME2(0))), N'Kredi Karti', N'Tamamlandi'),
 ( 2,  3,  5000.00, DATEADD(HOUR, 18, CAST(DATEADD(DAY,-60, @b) AS DATETIME2(0))), N'Kredi Karti', N'Tamamlandi'),
 ( 3,  4,  3000.00, DATEADD(HOUR,  9, CAST(DATEADD(DAY,-20, @b) AS DATETIME2(0))), N'Havale',      N'Tamamlandi'),
 ( 4,  5,  9000.00, DATEADD(HOUR, 14, CAST(DATEADD(DAY,-100,@b) AS DATETIME2(0))), N'Kredi Karti', N'Tamamlandi'),
 ( 5,  6,  3000.00, DATEADD(HOUR, 19, CAST(DATEADD(DAY,-27, @b) AS DATETIME2(0))), N'Nakit',       N'Tamamlandi'),
 ( 6,  7,  2500.00, DATEADD(HOUR, 12, CAST(DATEADD(DAY,-5,  @b) AS DATETIME2(0))), N'Kredi Karti', N'Tamamlandi'),
 ( 7,  8,  5000.00, DATEADD(HOUR, 17, CAST(DATEADD(DAY,-150,@b) AS DATETIME2(0))), N'Havale',      N'Tamamlandi'),
 ( 7,  9,  5000.00, DATEADD(HOUR, 17, CAST(DATEADD(DAY,-59, @b) AS DATETIME2(0))), N'Havale',      N'Tamamlandi'),
 ( 8, 10, 15000.00, DATEADD(HOUR, 10, CAST(DATEADD(DAY,-300,@b) AS DATETIME2(0))), N'Kredi Karti', N'Tamamlandi'),
 ( 9, 11,  3000.00, DATEADD(HOUR, 20, CAST(DATEADD(DAY,-55, @b) AS DATETIME2(0))), N'Nakit',       N'Tamamlandi'),
 ( 9, 12,  3000.00, DATEADD(HOUR, 20, CAST(DATEADD(DAY,-24, @b) AS DATETIME2(0))), N'Nakit',       N'Tamamlandi'),
 (10, 13,  9000.00, DATEADD(HOUR, 15, CAST(DATEADD(DAY,-170,@b) AS DATETIME2(0))), N'Kredi Karti', N'Tamamlandi'),
 (11, 14,  3000.00, DATEADD(HOUR, 16, CAST(DATEADD(DAY,-90, @b) AS DATETIME2(0))), N'Nakit',       N'Tamamlandi'),
 (12, 15,  5000.00, DATEADD(HOUR, 13, CAST(DATEADD(DAY,-130,@b) AS DATETIME2(0))), N'Kredi Karti', N'Tamamlandi'),
 (13, 16,  2500.00, DATEADD(HOUR,  8, CAST(DATEADD(DAY,-40, @b) AS DATETIME2(0))), N'Nakit',       N'Tamamlandi'),
 (14, 17,  3000.00, DATEADD(HOUR, 18, CAST(DATEADD(DAY,-10, @b) AS DATETIME2(0))), N'Kredi Karti', N'Iade');

-- 8.9 Ders kayıtları (yalnızca aktif üyeler; trigger bunu zaten zorunlu kılar)
INSERT INTO dbo.DERS_KAYIT (program_id, uye_id, kayit_tarihi, durum) VALUES
 (1, 1, DATEADD(DAY,-30,@simdi), N'Aktif'), (1, 3, DATEADD(DAY,-12,@simdi), N'Aktif'),
 (1, 7, DATEADD(DAY,-40,@simdi), N'Aktif'), (1, 9, DATEADD(DAY,-10,@simdi), N'Aktif'),
 (1,10, DATEADD(DAY,-50,@simdi), N'Aktif'), (1, 5, DATEADD(DAY,-20,@simdi), N'Aktif'),
 (1, 8, DATEADD(DAY,-90,@simdi), N'Aktif'), (1, 4, DATEADD(DAY,-60,@simdi), N'Aktif'),
 (1, 2, DATEADD(DAY,-30,@simdi), N'Aktif'), (1, 6, DATEADD(DAY,-3, @simdi), N'Aktif'),
 (2, 2, DATEADD(DAY,-45,@simdi), N'Aktif'), (2, 6, DATEADD(DAY,-4, @simdi), N'Aktif'),
 (2, 8, DATEADD(DAY,-80,@simdi), N'Aktif'), (2, 5, DATEADD(DAY,-15,@simdi), N'Aktif'),
 (3, 2, DATEADD(DAY,-50,@simdi), N'Aktif'), (3, 4, DATEADD(DAY,-70,@simdi), N'Aktif'),
 (3, 6, DATEADD(DAY,-2, @simdi), N'Aktif'), (3, 8, DATEADD(DAY,-60,@simdi), N'Aktif'),
 (4, 1, DATEADD(DAY,-25,@simdi), N'Aktif'), (4, 7, DATEADD(DAY,-35,@simdi), N'Aktif'),
 (4, 3, DATEADD(DAY,-11,@simdi), N'Aktif'), (4, 9, DATEADD(DAY,-9, @simdi), N'Iptal'),
 (5, 2, DATEADD(DAY,-40,@simdi), N'Aktif'), (5, 4, DATEADD(DAY,-50,@simdi), N'Aktif'),
 (5, 8, DATEADD(DAY,-70,@simdi), N'Aktif'),                                            -- program 5: 3/3 DOLU
 (6, 1, DATEADD(DAY,-28,@simdi), N'Aktif'), (6,10, DATEADD(DAY,-33,@simdi), N'Aktif'),
 (6, 7, DATEADD(DAY,-41,@simdi), N'Aktif'), (6, 3, DATEADD(DAY,-8, @simdi), N'Aktif'),
 (7, 6, DATEADD(DAY,-3, @simdi), N'Aktif'), (7, 2, DATEADD(DAY,-20,@simdi), N'Aktif'),
 (7, 5, DATEADD(DAY,-14,@simdi), N'Aktif'),
 (8, 8, DATEADD(DAY,-100,@simdi), N'Aktif'), (8, 10, DATEADD(DAY,-60,@simdi), N'Aktif'),
 (9, 4, DATEADD(DAY,-30,@simdi), N'Aktif'), (9, 2, DATEADD(DAY,-22,@simdi), N'Aktif'),
 (9, 9, DATEADD(DAY,-7, @simdi), N'Aktif'),
 (10,1, DATEADD(DAY,-18,@simdi), N'Aktif'), (10,7, DATEADD(DAY,-19,@simdi), N'Aktif'),
 (10,3, DATEADD(DAY,-6, @simdi), N'Aktif'), (10,9, DATEADD(DAY,-5, @simdi), N'Aktif'),
 (10,10,DATEADD(DAY,-44,@simdi), N'Aktif'),
 (11,4, DATEADD(DAY,-29,@simdi), N'Aktif'), (11,8, DATEADD(DAY,-31,@simdi), N'Aktif'),
 (12,1, DATEADD(DAY,-16,@simdi), N'Aktif'), (12,7, DATEADD(DAY,-17,@simdi), N'Aktif'),
 (12,3, DATEADD(DAY,-4, @simdi), N'Aktif'), (12,10,DATEADD(DAY,-22,@simdi), N'Aktif'),
 (12,9, DATEADD(DAY,-3, @simdi), N'Aktif'),
 (13,6, DATEADD(DAY,-1, @simdi), N'Aktif'), (13,5, DATEADD(DAY,-12,@simdi), N'Aktif'),
 (14,4, DATEADD(DAY,-26,@simdi), N'Aktif'), (14,2, DATEADD(DAY,-21,@simdi), N'Aktif');

-- 8.10 Salon girişleri (her biri trigger kontrolünden geçer: giriş günü üyelik geçerli olmalı)
INSERT INTO dbo.SALON_GIRIS (uye_id, giris_zamani, cikis_zamani, turnike_no)
SELECT g.uye_id,
       DATEADD(MINUTE, g.dk, CAST(DATEADD(DAY, g.gun, @b) AS DATETIME2(0))),
       DATEADD(MINUTE, g.dk + g.sure, CAST(DATEADD(DAY, g.gun, @b) AS DATETIME2(0))),
       g.turnike
FROM (VALUES
   -- (uye, gün farkı, giriş dakikası [gece yarısından], kalma süresi dk, turnike)
   ( 1,-180, 1080, 75, 1), ( 1,-60, 1090, 80, 1), ( 1,-14, 1085, 70, 2), ( 1,-7, 1080, 90, 1), ( 1,-1, 1075, 85, 1),
   ( 2,-45,  470, 70, 1), ( 2,-20,  475, 65, 2), ( 2,-6,  480, 60, 1), ( 2,-2,  470, 75, 1),
   ( 3,-15, 1080, 60, 2), ( 3,-8, 1070, 95, 1), ( 3,-1, 1085, 60, 2),
   ( 4,-90,  590, 80, 1), ( 4,-30,  600, 55, 1), ( 4,-3,  595, 70, 2),
   ( 5,-25, 1150, 60, 1), ( 5,-10, 1160, 50, 1), ( 5,-1, 1155, 65, 1),
   ( 6,-4,  720, 90, 2), ( 6,-2,  1190, 60, 2),
   ( 7,-120,1020, 60, 1), ( 7,-40, 1025, 70, 1), ( 7,-5, 1030, 80, 1),
   ( 8,-250, 420, 60, 2), ( 8,-100, 425, 55, 2), ( 8,-35, 420, 65, 2), ( 8,-2, 425, 60, 2),
   ( 9,-50, 1200, 60, 1), ( 9,-20, 1195, 70, 1), ( 9,-3, 1190, 55, 1),
   (10,-160,1110, 75, 1), (10,-70, 1115, 80, 1), (10,-12, 1120, 60, 2),
   (11,-85, 1000, 60, 1), (11,-70,  990, 70, 1),   -- Oğuz: üyelik geçerliyken girmiş
   (12,-120, 840, 60, 2), (12,-50,  850, 60, 2),   -- Gizem: üyelik geçerliyken girmiş
   (13,-10,  660, 120, 1)                          -- Kaan: paketinin son günü girmiş
) AS g(uye_id, gun, dk, sure, turnike);

-- Bugünkü girişler (henüz çıkış yapmamış olanlar dahil)
INSERT INTO dbo.SALON_GIRIS (uye_id, giris_zamani, cikis_zamani, turnike_no) VALUES
 (1, @simdi, NULL, 1),
 (8, @simdi, NULL, 2),
 (4, @simdi, NULL, 1);

-- 8.11 Ölçüm kayıtları
INSERT INTO dbo.OLCUM_KAYDI (uye_id, antrenor_id, olcum_tarihi, kilo_kg, boy_cm, yag_orani, notlar) VALUES
 (1, 1, DATEADD(DAY,-160,@b), 88.50, 178, 24.5, N'Başlangıç ölçümü'),
 (1, 1, DATEADD(DAY,-70, @b), 84.20, 178, 21.8, N'Kuvvet programına geçildi'),
 (1, 1, DATEADD(DAY,-5,  @b), 81.40, 178, 19.6, N'Hedefe 3 kg kaldı'),
 (4, 2, DATEADD(DAY,-95, @b), 62.00, 165, 27.0, N'Başlangıç ölçümü'),
 (4, 2, DATEADD(DAY,-10, @b), 59.30, 165, 24.1, N'Esneklik belirgin arttı'),
 (8, 4, DATEADD(DAY,-280,@b), 70.10, 170, 26.3, NULL),
 (8, 4, DATEADD(DAY,-30, @b), 66.80, 170, 22.9, N'Kardiyo kapasitesi arttı'),
 (2, 2, DATEADD(DAY,-55, @b), 58.40, 163, 25.2, N'Başlangıç ölçümü'),
 (2, 2, DATEADD(DAY,-8,  @b), 57.10, 163, 23.9, NULL),
 (3, 5, DATEADD(DAY,-18, @b), 92.30, 182, 26.8, N'Kas kütlesi artırma programı'),
 (5, 7, DATEADD(DAY,-25, @b), 76.00, 175, 18.4, N'Kuvvet testi yapıldı'),
 (7, 1, DATEADD(DAY,-140,@b), 95.70, 185, 28.1, N'Başlangıç ölçümü'),
 (7, 1, DATEADD(DAY,-20, @b), 89.90, 185, 24.7, N'Kardiyo süresi artırıldı'),
 (10,3, DATEADD(DAY,-150,@b), 68.20, 172, 21.5, NULL),
 (10,3, DATEADD(DAY,-12, @b), 66.90, 172, 19.8, N'Kondisyon belirgin arttı');

-- 8.12 Saklı yordam ile canlı satın alma örnekleri (transaction)
EXEC dbo.sp_UyelikSatinAl @uye_id = 15, @paket_id = 2, @odeme_yontemi = N'Kredi Karti';   -- Tolga ilk paketini alıyor
EXEC dbo.sp_UyelikSatinAl @uye_id = 5,  @paket_id = 3, @odeme_yontemi = N'Havale';        -- Emre süresi bitmeden yeniliyor

-- 8.13 Süresi dolan üyelikleri kapat (aktif_mi = 0)
EXEC dbo.sp_SuresiDolanUyelikleriKapat;
GO

PRINT N'SporSalonuDB kurulumu tamamlandı.';
GO

/* =====================================================================
   9. TEST SORGULARI
   Aşağıdaki bloklar script ile birlikte çalışır; hata beklenen testler
   TRY/CATCH içinde olduğu için script yarıda kesilmez.
   ===================================================================== */

-- TEST 1: Üyeliği BİTMİŞ üye (Oğuz, uye_id = 11) salona girmeye çalışıyor -> ENGELLENMELİ
BEGIN TRY
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (11, 1);
    PRINT N'TEST 1 BAŞARISIZ: giriş kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'TEST 1 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
GO

-- TEST 2: Hiç üyeliği olmayan / dondurulmuş üye (Merve, uye_id = 14) -> ENGELLENMELİ
BEGIN TRY
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (14, 1);
    PRINT N'TEST 2 BAŞARISIZ: giriş kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'TEST 2 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
GO

-- TEST 3: Aktif üye (Ayşe, uye_id = 2) girişi -> KABUL EDİLMELİ
BEGIN TRY
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (2, 2);
    PRINT N'TEST 3 OK  -> Aktif üyenin girişi kaydedildi. giris_id = ' + CAST(SCOPE_IDENTITY() AS NVARCHAR(10));
END TRY
BEGIN CATCH
    PRINT N'TEST 3 BAŞARISIZ -> ' + ERROR_MESSAGE();
END CATCH;
GO

-- TEST 4: Kontenjanı DOLU olan derse (program_id = 5, Reformer Pilates 3/3) kayıt -> ENGELLENMELİ
BEGIN TRY
    INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (5, 10);
    PRINT N'TEST 4 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'TEST 4 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
GO

-- TEST 5: Süresi dolmuş üye (Gizem, uye_id = 12) derse kayıt olmaya çalışıyor -> ENGELLENMELİ
BEGIN TRY
    INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (2, 12);
    PRINT N'TEST 5 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'TEST 5 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
GO

-- TEST 6: sp_UyelikSatinAl geçersiz paket -> hata, transaction geri alınmalı (UYELIK/ODEME sayısı değişmemeli)
DECLARE @once INT = (SELECT COUNT(*) FROM dbo.UYELIK) + (SELECT COUNT(*) FROM dbo.ODEME), @sonra INT;
BEGIN TRY
    EXEC dbo.sp_UyelikSatinAl @uye_id = 11, @paket_id = 999, @odeme_yontemi = N'Nakit';
    PRINT N'TEST 6 BAŞARISIZ';
END TRY
BEGIN CATCH
    SET @sonra = (SELECT COUNT(*) FROM dbo.UYELIK) + (SELECT COUNT(*) FROM dbo.ODEME);
    PRINT N'TEST 6 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE()
        + N' | Kayıt sayısı değişmedi: ' + CASE WHEN @once = @sonra THEN N'EVET' ELSE N'HAYIR' END;
END CATCH;
GO

-- TEST 7: Süresi dolmuş üye (Oğuz) paket satın alırsa girebilmeli.
--         Örnek veriyi bozmamak için test bir dış transaction içinde yapılıp GERİ ALINIR.
BEGIN TRANSACTION;
BEGIN TRY
    EXEC dbo.sp_UyelikSatinAl @uye_id = 11, @paket_id = 2, @odeme_yontemi = N'Nakit';
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (11, 1);
    PRINT N'TEST 7 OK  -> Yeni paket sonrası giriş kabul edildi. (test geri alındı)';
END TRY
BEGIN CATCH
    PRINT N'TEST 7 BAŞARISIZ -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
GO

-- TEST 8: Salonda olan üye (Ahmet, uye_id = 1, bugün çıkış yapmadı) tekrar giriyor -> ENGELLENMELİ
BEGIN TRY
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (1, 1);
    PRINT N'TEST 8 BAŞARISIZ: ikinci giriş kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'TEST 8 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
GO

-- TEST 9: Parola düz metin olarak kaydedilmeye çalışılıyor -> CHECK (CK_UYE_sifre_hash) ENGELLEMELİ
BEGIN TRY
    INSERT INTO dbo.UYE (ad, soyad, tc_no, email, sifre_hash)
    VALUES (N'Deneme', N'Kullanıcı', '19999999990', N'deneme@ornek.com', 'Kuvvet#Hedef47');
    PRINT N'TEST 9 BAŞARISIZ: düz metin parola kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'TEST 9 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': düz metin parola reddedildi (yalnızca BCrypt hash kabul edilir).';
END CATCH;
GO

/* 9.1 KISIT SINAMALARI: her satır bir kısıtı bozmaya çalışır ve reddedilmelidir. */
SET LANGUAGE Turkish;
GO
DECLARE @h VARCHAR(100) = '$2a$12$QW8XBCYQURfhS3O633N.eeqT13Gm/KZaMv6EnIVc.pSpu9ciNMPnm';
-- KISIT 1: UQ_UYE_tc: aynı TC kimlik no ile ikinci üye
BEGIN TRY
    INSERT INTO dbo.UYE (ad, soyad, tc_no, email, sifre_hash) VALUES (N'Test', N'Üye', '12345678901', N'test1@ornek.com', @h);
    PRINT N'KISIT 1 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 1 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 2: CK_UYE_tc: 11 haneli olmayan TC kimlik no
BEGIN TRY
    INSERT INTO dbo.UYE (ad, soyad, tc_no, email, sifre_hash) VALUES (N'Test', N'Üye', '1234', N'test2@ornek.com', @h);
    PRINT N'KISIT 2 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 2 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 3: CK_UYE_email: geçersiz e-posta
BEGIN TRY
    INSERT INTO dbo.UYE (ad, soyad, tc_no, email, sifre_hash) VALUES (N'Test', N'Üye', '19999999991', N'eposta-yok', @h);
    PRINT N'KISIT 3 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 3 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 4: CK_UYELIK_tarih: bitiş başlangıçtan önce
BEGIN TRY
    INSERT INTO dbo.UYELIK (uye_id, paket_id, baslangic_tarihi, bitis_tarihi) VALUES (1, 2, '2026-12-01', '2026-11-01');
    PRINT N'KISIT 4 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 4 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 5: FK_UYELIK_PAKET: olmayan pakete üyelik
BEGIN TRY
    INSERT INTO dbo.UYELIK (uye_id, paket_id, baslangic_tarihi, bitis_tarihi) VALUES (1, 99, '2026-12-01', '2026-12-31');
    PRINT N'KISIT 5 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 5 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 6: CK_ODEME_tutar: sıfır / eksi tutar
BEGIN TRY
    INSERT INTO dbo.ODEME (uye_id, uyelik_id, tutar, odeme_yontemi) VALUES (1, 2, -500, N'Nakit');
    PRINT N'KISIT 6 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 6 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 7: CK_ODEME_yontem: tanımsız ödeme yöntemi
BEGIN TRY
    INSERT INTO dbo.ODEME (uye_id, uyelik_id, tutar, odeme_yontemi) VALUES (1, 2, 500, N'Kripto');
    PRINT N'KISIT 7 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 7 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 8: FK_ODEME_UYELIK: başka üyenin üyeliğine ödeme
BEGIN TRY
    INSERT INTO dbo.ODEME (uye_id, uyelik_id, tutar, odeme_yontemi) VALUES (2, 2, 500, N'Nakit');
    PRINT N'KISIT 8 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 8 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 9: CK_PROGRAM_gun: geçersiz gün adı
BEGIN TRY
    INSERT INTO dbo.DERS_PROGRAMI (ders_id, antrenor_id, salon_bolumu, gun_adi, baslangic_saati, bitis_saati, kontenjan) VALUES (1, 1, N'Stüdyo B', N'Bayram', '10:00', '11:00', 10);
    PRINT N'KISIT 9 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 9 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 10: UQ_PROGRAM_antrenor_zaman: antrenör aynı saatte iki derste
BEGIN TRY
    INSERT INTO dbo.DERS_PROGRAMI (ders_id, antrenor_id, salon_bolumu, gun_adi, baslangic_saati, bitis_saati, kontenjan) VALUES (5, 1, N'Stüdyo B', N'Pazartesi', '18:00', '19:00', 10);
    PRINT N'KISIT 10 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 10 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 11: UQ_KAYIT_program_uye: aynı derse ikinci kayıt
BEGIN TRY
    INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (1, 1);
    PRINT N'KISIT 11 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 11 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- KISIT 12: CK_OLCUM_kilo: gerçek dışı kilo değeri
BEGIN TRY
    INSERT INTO dbo.OLCUM_KAYDI (uye_id, kilo_kg, boy_cm) VALUES (1, 5, 178);
    PRINT N'KISIT 12 BAŞARISIZ: kayıt kabul edildi!';
END TRY
BEGIN CATCH
    PRINT N'KISIT 12 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
SET LANGUAGE us_english;
GO

/* =====================================================================
   10. VERİ İŞLEME ÖRNEKLERİ (UPDATE / DELETE)
   Her örnekte önce kaydın durumu, sonra işlem, sonra yeni durum listelenir.
   ===================================================================== */

-- 10.1 UPDATE: Üye telefon numarasını değiştirdi (iletişim bilgisinin güncellenmesi)
SELECT uye_id, ad, soyad, telefon AS once_telefon FROM dbo.UYE WHERE uye_id = 3;

UPDATE dbo.UYE
SET telefon = '05469990011'
WHERE uye_id = 3;

SELECT uye_id, ad, soyad, telefon AS sonra_telefon FROM dbo.UYE WHERE uye_id = 3;
GO

-- 10.2 UPDATE: Elif (uye_id = 6) Pazartesi CrossFit seansından ayrıldı.
--      İş kuralı: iptal edilen kayıt silinmez, durumu 'Iptal' yapılır (geçmiş korunur).
SELECT program_id, ders_adi, kayitli_uye_sayisi AS once_kayitli, bos_yer AS once_bos_yer
FROM dbo.vw_DersProgrami WHERE program_id = 1;

UPDATE dbo.DERS_KAYIT
SET durum = N'Iptal'
WHERE program_id = 1 AND uye_id = 6 AND durum = N'Aktif';

SELECT program_id, ders_adi, kayitli_uye_sayisi AS sonra_kayitli, bos_yer AS sonra_bos_yer
FROM dbo.vw_DersProgrami WHERE program_id = 1;
GO

-- 10.3 DELETE: 7 günden eski İPTAL edilmiş ders kayıtlarının temizlenmesi.
--      Yeni iptal edilen kayıt (10.2) 7 günü doldurmadığı için silinmez.
SELECT kayit_id, program_id, uye_id, kayit_tarihi, durum
FROM dbo.DERS_KAYIT WHERE durum = N'Iptal';

DELETE FROM dbo.DERS_KAYIT
WHERE durum = N'Iptal'
  AND kayit_tarihi < DATEADD(DAY, -7, dbo.fn_Simdi());

SELECT kayit_id, program_id, uye_id, kayit_tarihi, durum
FROM dbo.DERS_KAYIT WHERE durum = N'Iptal';
GO

-- 10.4 INSERT + DELETE: Yanlış üyeye girilen ölçüm kaydının silinmesi
INSERT INTO dbo.OLCUM_KAYDI (uye_id, antrenor_id, kilo_kg, boy_cm, notlar)
VALUES (15, 1, 81.40, 178, N'HATALI GİRİŞ: Ahmet''in ölçümü Tolga''ya girildi');

SELECT olcum_id, uye_id, kilo_kg, notlar FROM dbo.OLCUM_KAYDI WHERE uye_id = 15;

DELETE FROM dbo.OLCUM_KAYDI
WHERE uye_id = 15 AND notlar LIKE N'HATALI GİRİŞ%';

SELECT COUNT(*) AS tolga_olcum_sayisi FROM dbo.OLCUM_KAYDI WHERE uye_id = 15;
GO

/* =====================================================================
   11. SORGULAR (S1 - S12)
   Türkçe ay / gün adları için oturum dili Türkçe yapılır.
   ===================================================================== */
SET LANGUAGE Turkish;
GO

-- S1: Bugün geçerli üyeliği olan üyeler, paketleri ve kalan günleri (resepsiyon günlük listesi)
--     yenileme_dahil_kalan_gun: ileri tarihli yenileme paketi de sayılır (fn_KalanGun)
--     [3 tablolu INNER JOIN, DATEDIFF, kullanıcı tanımlı fonksiyon]
SELECT  u.uye_id,
        u.ad + N' ' + u.soyad                        AS uye,
        p.paket_adi,
        m.baslangic_tarihi,
        m.bitis_tarihi,
        DATEDIFF(DAY, CAST(dbo.fn_Simdi() AS DATE), m.bitis_tarihi) AS bu_uyelik_kalan_gun,
        dbo.fn_KalanGun(u.uye_id)                    AS yenileme_dahil_kalan_gun
FROM dbo.UYE u
INNER JOIN dbo.UYELIK        m ON m.uye_id   = u.uye_id
INNER JOIN dbo.UYELIK_PAKETI p ON p.paket_id = m.paket_id
WHERE m.aktif_mi = 1
  AND CAST(dbo.fn_Simdi() AS DATE) BETWEEN m.baslangic_tarihi AND m.bitis_tarihi
ORDER BY bu_uyelik_kalan_gun, uye;

-- S2: Antrenörlerin haftalık seans sayısı ve derslerine kayıtlı üye sayısı
--     Seansı olmayan antrenörler de 0 ile listelenir. [LEFT JOIN, GROUP BY, COUNT]
SELECT  a.antrenor_id,
        a.ad + N' ' + a.soyad                        AS antrenor,
        a.uzmanlik_alani,
        COUNT(DISTINCT p.program_id)                 AS haftalik_seans,
        COUNT(k.kayit_id)                            AS aktif_kayit
FROM dbo.ANTRENOR a
LEFT JOIN dbo.DERS_PROGRAMI p ON p.antrenor_id = a.antrenor_id
LEFT JOIN dbo.DERS_KAYIT    k ON k.program_id  = p.program_id AND k.durum = N'Aktif'
WHERE a.aktif_mi = 1
GROUP BY a.antrenor_id, a.ad, a.soyad, a.uzmanlik_alani
ORDER BY aktif_kayit DESC, antrenor;

-- S3: Bir üyenin (Ahmet, uye_id = 1) haftalık ders takvimi
--     UYE ile DERS_PROGRAMI arasındaki M:N ilişki DERS_KAYIT ara tablosu üzerinden okunur.
--     [4 tablolu INNER JOIN]
SELECT  d.ders_adi,
        p.gun_adi,
        p.baslangic_saati,
        p.bitis_saati,
        p.salon_bolumu,
        a.ad + N' ' + a.soyad                        AS antrenor
FROM dbo.DERS_KAYIT k
INNER JOIN dbo.DERS_PROGRAMI p ON p.program_id  = k.program_id
INNER JOIN dbo.DERS          d ON d.ders_id     = p.ders_id
INNER JOIN dbo.ANTRENOR      a ON a.antrenor_id = p.antrenor_id
WHERE k.uye_id = 1 AND k.durum = N'Aktif'
ORDER BY CASE p.gun_adi WHEN N'Pazartesi' THEN 1 WHEN N'Salı' THEN 2 WHEN N'Çarşamba' THEN 3
                        WHEN N'Perşembe' THEN 4 WHEN N'Cuma' THEN 5 WHEN N'Cumartesi' THEN 6 ELSE 7 END,
         p.baslangic_saati;

-- S4: Toplam geliri 10.000 TL ve üzeri olan paketler (tamamlanan ödemeler)
--     [3 tablolu JOIN, GROUP BY, HAVING, SUM, AVG]
SELECT  p.paket_adi,
        COUNT(*)                                     AS satis_adedi,
        SUM(o.tutar)                                 AS toplam_gelir,
        CAST(AVG(o.tutar) AS DECIMAL(10,2))          AS ortalama_tutar
FROM dbo.ODEME o
INNER JOIN dbo.UYELIK        m ON m.uyelik_id = o.uyelik_id
INNER JOIN dbo.UYELIK_PAKETI p ON p.paket_id  = m.paket_id
WHERE o.durum = N'Tamamlandi'
GROUP BY p.paket_adi
HAVING SUM(o.tutar) >= 10000
ORDER BY toplam_gelir DESC;

-- S5: Son 30 günde salona en az 3 kez gelen düzenli üyeler
--     [GROUP BY, HAVING, DATEADD, DATEDIFF, MAX]
SELECT  u.ad + N' ' + u.soyad                        AS uye,
        COUNT(*)                                     AS giris_sayisi,
        MAX(g.giris_zamani)                          AS son_giris,
        AVG(DATEDIFF(MINUTE, g.giris_zamani, g.cikis_zamani)) AS ort_kalma_dk
FROM dbo.SALON_GIRIS g
INNER JOIN dbo.UYE u ON u.uye_id = g.uye_id
WHERE g.giris_zamani >= DATEADD(DAY, -30, dbo.fn_Simdi())
GROUP BY u.uye_id, u.ad, u.soyad
HAVING COUNT(*) >= 3
ORDER BY giris_sayisi DESC, uye;

-- S6: Ortalama ödeme tutarının üzerinde ödeme yapan üyeler
--     [WHERE içinde skaler alt sorgu, AVG]
SELECT  u.ad + N' ' + u.soyad                        AS uye,
        o.tutar,
        CAST(o.odeme_tarihi AS DATE)                 AS odeme_tarihi,
        (SELECT CAST(AVG(tutar) AS DECIMAL(10,2))
         FROM dbo.ODEME WHERE durum = N'Tamamlandi') AS ortalama_odeme
FROM dbo.ODEME o
INNER JOIN dbo.UYE u ON u.uye_id = o.uye_id
WHERE o.durum = N'Tamamlandi'
  AND o.tutar > (SELECT AVG(tutar) FROM dbo.ODEME WHERE durum = N'Tamamlandi')
ORDER BY o.tutar DESC, uye;

-- S7: Geçerli üyeliği olduğu hâlde hiçbir grup dersine kayıtlı olmayan üyeler
--     (antrenörlerin ders önerisi yapacağı liste) [NOT EXISTS ve IN alt sorguları]
SELECT  u.uye_id,
        u.ad + N' ' + u.soyad                        AS uye,
        u.email
FROM dbo.UYE u
WHERE u.uye_id IN (SELECT m.uye_id FROM dbo.UYELIK m
                   WHERE m.aktif_mi = 1
                     AND CAST(dbo.fn_Simdi() AS DATE) BETWEEN m.baslangic_tarihi AND m.bitis_tarihi)
  AND NOT EXISTS (SELECT 1 FROM dbo.DERS_KAYIT k
                  WHERE k.uye_id = u.uye_id AND k.durum = N'Aktif')
ORDER BY u.uye_id;

-- S8: KVKK'ya uygun maskelenmiş üye listesi (resepsiyon ekranı)
--     [Metin fonksiyonları: UPPER, LEFT, RIGHT, REPLICATE, SUBSTRING, CHARINDEX, LEN, CONCAT]
SELECT  u.uye_id,
        CONCAT(u.ad, N' ', UPPER(u.soyad))                            AS ad_soyad,
        LEFT(u.tc_no, 3) + REPLICATE('*', 5) + RIGHT(u.tc_no, 3)      AS tc_maskeli,
        LEFT(u.telefon, 4) + N' *** ** ' + RIGHT(u.telefon, 2)        AS telefon_maskeli,
        SUBSTRING(u.email, CHARINDEX('@', u.email) + 1, LEN(u.email)) AS eposta_alan_adi
FROM dbo.UYE u
ORDER BY u.soyad;

-- S9: Üyelerin yaşı, yaş grubu ve doğum ayı (kampanya hedeflemesi)
--     [Tarih fonksiyonları: DATEDIFF, DATEADD, YEAR, MONTH, DATENAME]
SELECT  u.ad + N' ' + u.soyad                        AS uye,
        u.dogum_tarihi,
        DATEDIFF(YEAR, u.dogum_tarihi, CAST(dbo.fn_Simdi() AS DATE))
          - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, u.dogum_tarihi, CAST(dbo.fn_Simdi() AS DATE)), u.dogum_tarihi)
                      > CAST(dbo.fn_Simdi() AS DATE) THEN 1 ELSE 0 END  AS yas,
        CASE WHEN YEAR(u.dogum_tarihi) >= 2000 THEN N'18-26'
             WHEN YEAR(u.dogum_tarihi) >= 1990 THEN N'27-36'
             ELSE N'37+' END                         AS yas_grubu,
        DATENAME(MONTH, u.dogum_tarihi)              AS dogum_ayi
FROM dbo.UYE u
WHERE u.dogum_tarihi IS NOT NULL
ORDER BY MONTH(u.dogum_tarihi), DAY(u.dogum_tarihi);

-- S10: Haftanın günlerine göre salon yoğunluğu (son 90 gün) - personel planlaması
--      [DATENAME, DATEPART, DATEDIFF, GROUP BY]
SELECT  DATENAME(WEEKDAY, g.giris_zamani)            AS gun,
        COUNT(*)                                     AS giris_sayisi,
        COUNT(DISTINCT g.uye_id)                     AS farkli_uye,
        AVG(DATEDIFF(MINUTE, g.giris_zamani, g.cikis_zamani)) AS ort_kalma_dk
FROM dbo.SALON_GIRIS g
WHERE g.giris_zamani >= DATEADD(DAY, -90, dbo.fn_Simdi())
GROUP BY DATENAME(WEEKDAY, g.giris_zamani), DATEPART(WEEKDAY, g.giris_zamani)
ORDER BY DATEPART(WEEKDAY, g.giris_zamani);

-- S11: Ölçümü olan üyelerin ilk ve son ölçümü arasındaki kilo değişimi
--      [ilişkili (correlated) alt sorgular, JOIN, GROUP BY]
SELECT  u.ad + N' ' + u.soyad                        AS uye,
        COUNT(*)                                     AS olcum_sayisi,
        (SELECT TOP (1) o2.kilo_kg FROM dbo.OLCUM_KAYDI o2
         WHERE o2.uye_id = u.uye_id ORDER BY o2.olcum_tarihi ASC)   AS ilk_kilo,
        (SELECT TOP (1) o2.kilo_kg FROM dbo.OLCUM_KAYDI o2
         WHERE o2.uye_id = u.uye_id ORDER BY o2.olcum_tarihi DESC)  AS son_kilo,
        (SELECT TOP (1) o2.kilo_kg FROM dbo.OLCUM_KAYDI o2
         WHERE o2.uye_id = u.uye_id ORDER BY o2.olcum_tarihi DESC)
      - (SELECT TOP (1) o2.kilo_kg FROM dbo.OLCUM_KAYDI o2
         WHERE o2.uye_id = u.uye_id ORDER BY o2.olcum_tarihi ASC)   AS kilo_degisimi
FROM dbo.UYE u
INNER JOIN dbo.OLCUM_KAYDI o ON o.uye_id = u.uye_id
GROUP BY u.uye_id, u.ad, u.soyad
HAVING COUNT(*) >= 2
ORDER BY kilo_degisimi;

-- S12: Üyeliği bitmiş ve yenilememiş üyeler (geri kazanım araması listesi)
--      [LEFT JOIN ile eşleşmeyen kayıtları bulma, GROUP BY, MAX, DATEDIFF]
SELECT  u.uye_id,
        u.ad + N' ' + u.soyad                        AS uye,
        u.telefon,
        MAX(m.bitis_tarihi)                          AS son_bitis,
        DATEDIFF(DAY, MAX(m.bitis_tarihi), CAST(dbo.fn_Simdi() AS DATE)) AS kac_gun_once_bitti
FROM dbo.UYE u
INNER JOIN dbo.UYELIK m ON m.uye_id = u.uye_id
LEFT JOIN dbo.UYELIK gecerli
       ON gecerli.uye_id   = u.uye_id
      AND gecerli.aktif_mi = 1
      AND gecerli.bitis_tarihi >= CAST(dbo.fn_Simdi() AS DATE)
WHERE gecerli.uyelik_id IS NULL
  AND u.durum = N'Aktif'
GROUP BY u.uye_id, u.ad, u.soyad, u.telefon
ORDER BY kac_gun_once_bitti;
GO

-- Görünüm kullanım örnekleri (raporlama kullanıcısının okuduğu hazır raporlar)
EXEC dbo.sp_AylikGelirRaporu;                                   -- tüm aylar (@yil, @ay ile tek ay)

SELECT doluluk_sirasi, ders_adi, antrenor_adi, gun_adi, baslangic_saati,
       kayitli_uye_sayisi, kontenjan, doluluk_orani
FROM dbo.vw_EnDoluDersler
ORDER BY doluluk_sirasi, ders_adi;

SELECT * FROM dbo.vw_SuresiYaklasanUyelikler ORDER BY kalan_gun;

SET LANGUAGE us_english;
GO

/* =====================================================================
   12. GÜVENLİK: ROLLER, KULLANICILAR VE YETKİLER
   Kullanıcılar sunucu oturumu (LOGIN) gerektirmeyen veritabanı
   kullanıcılarıdır; yetkiler rollere verilir, kullanıcılar rollere eklenir.
   ===================================================================== */

-- 12.1 Roller (rapor 1.3'teki kullanıcı rollerinin karşılığı)
CREATE ROLE rol_Resepsiyon;
CREATE ROLE rol_Antrenor;
CREATE ROLE rol_Raporlama;
GO

-- 12.2 Kullanıcılar ve rol üyelikleri
CREATE USER usr_resepsiyon WITHOUT LOGIN;
CREATE USER usr_antrenor   WITHOUT LOGIN;
CREATE USER usr_rapor      WITHOUT LOGIN;

ALTER ROLE rol_Resepsiyon ADD MEMBER usr_resepsiyon;
ALTER ROLE rol_Antrenor   ADD MEMBER usr_antrenor;
ALTER ROLE rol_Raporlama  ADD MEMBER usr_rapor;
GO

-- 12.3 Resepsiyon: üye kaydı, salon girişi ve paket satışı yapar; parola özetini ve
--      yönetici hesaplarını göremez, ödeme kaydını silemez.
GRANT SELECT, INSERT, UPDATE ON dbo.UYE           TO rol_Resepsiyon;
DENY  SELECT, UPDATE ON dbo.UYE (sifre_hash)      TO rol_Resepsiyon;   -- sütun düzeyinde engel
GRANT SELECT, INSERT ON dbo.SALON_GIRIS           TO rol_Resepsiyon;
GRANT UPDATE ON dbo.SALON_GIRIS (cikis_zamani)    TO rol_Resepsiyon;   -- yalnızca çıkış saati
GRANT SELECT ON dbo.UYELIK_PAKETI                 TO rol_Resepsiyon;
GRANT SELECT ON dbo.UYELIK                        TO rol_Resepsiyon;
GRANT SELECT ON dbo.ODEME                         TO rol_Resepsiyon;
GRANT SELECT ON dbo.vw_UyeAktifUyelik             TO rol_Resepsiyon;
GRANT SELECT ON dbo.vw_DersProgrami               TO rol_Resepsiyon;
GRANT EXECUTE ON dbo.sp_UyelikSatinAl             TO rol_Resepsiyon;   -- satış yalnızca yordamla
DENY  INSERT, UPDATE, DELETE ON dbo.UYELIK        TO rol_Resepsiyon;
DENY  INSERT, UPDATE, DELETE ON dbo.ODEME         TO rol_Resepsiyon;
DENY  SELECT ON dbo.YONETICI                      TO rol_Resepsiyon;

-- 12.4 Antrenör: ders programını ve kayıtları görür, ölçüm girer; ödemeleri göremez.
GRANT SELECT ON dbo.vw_DersProgrami               TO rol_Antrenor;
GRANT SELECT ON dbo.DERS_KAYIT                    TO rol_Antrenor;
GRANT SELECT, INSERT, UPDATE ON dbo.OLCUM_KAYDI   TO rol_Antrenor;
DENY  SELECT ON dbo.ODEME                         TO rol_Antrenor;
DENY  SELECT ON dbo.YONETICI                      TO rol_Antrenor;

-- 12.5 Raporlama: yalnızca rapor görünümlerini ve gelir raporu yordamını okur.
GRANT SELECT ON dbo.vw_AylikGelir                 TO rol_Raporlama;
GRANT SELECT ON dbo.vw_EnDoluDersler              TO rol_Raporlama;
GRANT SELECT ON dbo.vw_DersBazliDoluluk           TO rol_Raporlama;
GRANT SELECT ON dbo.vw_SuresiYaklasanUyelikler    TO rol_Raporlama;
GRANT EXECUTE ON dbo.sp_AylikGelirRaporu          TO rol_Raporlama;
DENY  INSERT, UPDATE, DELETE ON SCHEMA::dbo       TO rol_Raporlama;

-- 12.6 REVOKE: Raporlama rolüne geçici olarak verilen üye listesi yetkisi geri alınır
--      (kişisel veri içerdiği için raporlama kullanıcısı görmemelidir).
GRANT  SELECT ON dbo.vw_UyeAktifUyelik TO rol_Raporlama;
REVOKE SELECT ON dbo.vw_UyeAktifUyelik FROM rol_Raporlama;
GO

-- 12.7 Verilen yetkilerin listesi
SELECT  pr.name                                   AS rol,
        pe.state_desc                             AS izin_turu,
        pe.permission_name                        AS yetki,
        ISNULL(OBJECT_NAME(pe.major_id), pe.class_desc) AS nesne,
        ISNULL(c.name, N'')                       AS sutun
FROM sys.database_permissions pe
JOIN sys.database_principals  pr ON pr.principal_id = pe.grantee_principal_id
LEFT JOIN sys.columns c ON c.object_id = pe.major_id AND c.column_id = pe.minor_id AND pe.class = 1
WHERE pr.name LIKE N'rol[_]%'
ORDER BY rol, nesne, izin_turu, yetki;
GO

-- 12.8 Yetki sınamaları (EXECUTE AS ile ilgili kullanıcının yerine geçilir)
EXECUTE AS USER = N'usr_rapor';
BEGIN TRY
    SELECT TOP (3) yil, ay, paket_adi, toplam_tutar FROM dbo.vw_AylikGelir ORDER BY yil DESC, ay DESC;
    PRINT N'GÜVENLİK 1 OK  -> usr_rapor gelir görünümünü okuyabildi.';
END TRY
BEGIN CATCH
    PRINT N'GÜVENLİK 1 BAŞARISIZ -> ' + ERROR_MESSAGE();
END CATCH;
BEGIN TRY
    SELECT TOP (1) ad, soyad, tc_no FROM dbo.UYE;
    PRINT N'GÜVENLİK 2 BAŞARISIZ: usr_rapor üye tablosunu okudu!';
END TRY
BEGIN CATCH
    PRINT N'GÜVENLİK 2 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

EXECUTE AS USER = N'usr_resepsiyon';
BEGIN TRY
    SELECT TOP (1) uye_id, ad, sifre_hash FROM dbo.UYE;
    PRINT N'GÜVENLİK 3 BAŞARISIZ: resepsiyon parola özetini okudu!';
END TRY
BEGIN CATCH
    PRINT N'GÜVENLİK 3 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
BEGIN TRY
    DELETE FROM dbo.ODEME WHERE odeme_id = 1;
    PRINT N'GÜVENLİK 4 BAŞARISIZ: resepsiyon ödeme sildi!';
END TRY
BEGIN CATCH
    PRINT N'GÜVENLİK 4 OK  -> Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;
-- Resepsiyon UYELIK/ODEME tablolarına doğrudan yazamaz ama saklı yordamla satış yapabilir
-- (sahiplik zinciri). Örnek veriyi değiştirmemek için satış geri alınır.
BEGIN TRANSACTION;
BEGIN TRY
    EXEC dbo.sp_UyelikSatinAl @uye_id = 12, @paket_id = 2, @odeme_yontemi = N'Nakit';
    PRINT N'GÜVENLİK 5 OK  -> usr_resepsiyon satışı sp_UyelikSatinAl ile yapabildi. (geri alındı)';
END TRY
BEGIN CATCH
    PRINT N'GÜVENLİK 5 BAŞARISIZ -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
REVERT;
GO

/* =====================================================================
   13. İŞLEM YÖNETİMİ (BEGIN TRAN / COMMIT / ROLLBACK)
   Ders değiştirme iki adımdır: eski seans kaydı iptal edilir, yeni seansa
   kayıt eklenir. İki adım birlikte başarılı olmalı ya da hiçbiri kalmamalıdır.
   ===================================================================== */

-- 13.1 BAŞARILI İŞLEM: Zeynep (uye_id = 4) Perşembe Yoga'dan (program 9) Çarşamba Zumba'ya (program 7) geçiyor
BEGIN TRY
    BEGIN TRANSACTION;
        UPDATE dbo.DERS_KAYIT SET durum = N'Iptal'
        WHERE program_id = 9 AND uye_id = 4 AND durum = N'Aktif';

        INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (7, 4);
    COMMIT TRANSACTION;
    PRINT N'İŞLEM 1 OK  -> COMMIT: ders değişikliği kaydedildi.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'İŞLEM 1 BAŞARISIZ -> ' + ERROR_MESSAGE();
END CATCH;

SELECT k.program_id, d.ders_adi, p.gun_adi, k.durum
FROM dbo.DERS_KAYIT k
JOIN dbo.DERS_PROGRAMI p ON p.program_id = k.program_id
JOIN dbo.DERS d ON d.ders_id = p.ders_id
WHERE k.uye_id = 4 AND k.program_id IN (7, 9);
GO

-- 13.2 GERİ ALINAN İŞLEM: Deniz (uye_id = 10) Çarşamba CrossFit'ten (program 6) kontenjanı DOLU
--      Reformer Pilates'e (program 5) geçmek istiyor. İkinci adım tetikleyiciye takılır,
--      ROLLBACK ile birinci adım (iptal) da geri alınır; Deniz CrossFit kaydını kaybetmez.
BEGIN TRY
    BEGIN TRANSACTION;
        UPDATE dbo.DERS_KAYIT SET durum = N'Iptal'
        WHERE program_id = 6 AND uye_id = 10 AND durum = N'Aktif';

        INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (5, 10);
    COMMIT TRANSACTION;
    PRINT N'İŞLEM 2 BAŞARISIZ: dolu derse kayıt yapıldı!';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'İŞLEM 2 OK  -> ROLLBACK: Hata ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;

SELECT k.program_id, d.ders_adi, p.gun_adi, k.durum
FROM dbo.DERS_KAYIT k
JOIN dbo.DERS_PROGRAMI p ON p.program_id = k.program_id
JOIN dbo.DERS d ON d.ders_id = p.ders_id
WHERE k.uye_id = 10 AND k.program_id IN (5, 6);
GO

/* =====================================================================
   14. YEDEKLEME VE GERİ YÜKLEME (BACKUP / RESTORE)
   Yedek dosyası sunucunun varsayılan yedekleme klasörüne yazılır
   (Windows: ...\MSSQL\Backup, Linux/Docker: /var/opt/mssql/data).
   Geri yükleme, çalışan veritabanını bozmamak için SporSalonuDB_Geri
   adıyla yapılır ve iki veritabanındaki kayıt sayıları karşılaştırılır.
   ===================================================================== */
USE master;
GO

BEGIN TRY
    -- 14.1 Tam yedek
    BACKUP DATABASE SporSalonuDB
        TO DISK = N'SporSalonuDB.bak'
        WITH INIT, FORMAT, CHECKSUM, NAME = N'SporSalonuDB - tam yedek';

    -- 14.2 Yedek dosyasının okunabilirliğini doğrula
    RESTORE VERIFYONLY FROM DISK = N'SporSalonuDB.bak' WITH CHECKSUM;

    -- 14.3 Yedeği yeni bir veritabanı olarak geri yükle (dosya yolları sunucudan okunur)
    DECLARE @veri NVARCHAR(400) = CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS NVARCHAR(400)),
            @log  NVARCHAR(400) = CAST(SERVERPROPERTY('InstanceDefaultLogPath')  AS NVARCHAR(400)),
            @mdf  SYSNAME, @ldf SYSNAME, @sql NVARCHAR(MAX);

    SELECT @mdf = name FROM SporSalonuDB.sys.database_files WHERE type = 0;
    SELECT @ldf = name FROM SporSalonuDB.sys.database_files WHERE type = 1;

    IF DB_ID(N'SporSalonuDB_Geri') IS NOT NULL
    BEGIN
        ALTER DATABASE SporSalonuDB_Geri SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
        DROP DATABASE SporSalonuDB_Geri;
    END;

    SET @sql = N'RESTORE DATABASE SporSalonuDB_Geri FROM DISK = N''SporSalonuDB.bak'' WITH '
             + N'MOVE N''' + @mdf + N''' TO N''' + @veri + N'SporSalonuDB_Geri.mdf'', '
             + N'MOVE N''' + @ldf + N''' TO N''' + @log  + N'SporSalonuDB_Geri_log.ldf'', '
             + N'REPLACE, RECOVERY;';
    EXEC (@sql);

    PRINT N'YEDEK OK  -> SporSalonuDB yedeklendi ve SporSalonuDB_Geri olarak geri yüklendi.';
END TRY
BEGIN CATCH
    PRINT N'YEDEK UYARI -> Bu sunucuda yedekleme yapılamadı: ' + ERROR_MESSAGE();
END CATCH;
GO

-- 14.4 Geri yüklenen veritabanının asıl veritabanıyla aynı olduğunun kontrolü
IF DB_ID(N'SporSalonuDB_Geri') IS NOT NULL
    SELECT  t.tablo,
            t.asil_kayit,
            t.yedek_kayit,
            CASE WHEN t.asil_kayit = t.yedek_kayit THEN N'AYNI' ELSE N'FARKLI' END AS sonuc
    FROM (
        SELECT N'UYE' AS tablo, (SELECT COUNT(*) FROM SporSalonuDB.dbo.UYE) AS asil_kayit,
               (SELECT COUNT(*) FROM SporSalonuDB_Geri.dbo.UYE) AS yedek_kayit
        UNION ALL SELECT N'UYELIK', (SELECT COUNT(*) FROM SporSalonuDB.dbo.UYELIK),
               (SELECT COUNT(*) FROM SporSalonuDB_Geri.dbo.UYELIK)
        UNION ALL SELECT N'ODEME', (SELECT COUNT(*) FROM SporSalonuDB.dbo.ODEME),
               (SELECT COUNT(*) FROM SporSalonuDB_Geri.dbo.ODEME)
        UNION ALL SELECT N'DERS_KAYIT', (SELECT COUNT(*) FROM SporSalonuDB.dbo.DERS_KAYIT),
               (SELECT COUNT(*) FROM SporSalonuDB_Geri.dbo.DERS_KAYIT)
        UNION ALL SELECT N'SALON_GIRIS', (SELECT COUNT(*) FROM SporSalonuDB.dbo.SALON_GIRIS),
               (SELECT COUNT(*) FROM SporSalonuDB_Geri.dbo.SALON_GIRIS)
    ) t;
GO

/* 14.5 Asıl veritabanını yedekten geri yükleme (veri kaybı sonrası kullanılacak komutlar).
   Çalışan uygulama bağlantılarını keseceği için açıklama satırı olarak bırakılmıştır.

USE master;
ALTER DATABASE SporSalonuDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
RESTORE DATABASE SporSalonuDB FROM DISK = N'SporSalonuDB.bak' WITH REPLACE, RECOVERY;
ALTER DATABASE SporSalonuDB SET MULTI_USER;
*/

USE SporSalonuDB;
GO

-- Tablolardaki kayıt sayıları (rapor Tablo 3.1)
SELECT N'UYELIK_PAKETI' AS tablo, COUNT(*) AS kayit_sayisi FROM dbo.UYELIK_PAKETI
UNION ALL SELECT N'UYE',           COUNT(*) FROM dbo.UYE
UNION ALL SELECT N'UYELIK',        COUNT(*) FROM dbo.UYELIK
UNION ALL SELECT N'ODEME',         COUNT(*) FROM dbo.ODEME
UNION ALL SELECT N'ANTRENOR',      COUNT(*) FROM dbo.ANTRENOR
UNION ALL SELECT N'DERS',          COUNT(*) FROM dbo.DERS
UNION ALL SELECT N'DERS_PROGRAMI', COUNT(*) FROM dbo.DERS_PROGRAMI
UNION ALL SELECT N'DERS_KAYIT',    COUNT(*) FROM dbo.DERS_KAYIT
UNION ALL SELECT N'SALON_GIRIS',   COUNT(*) FROM dbo.SALON_GIRIS
UNION ALL SELECT N'OLCUM_KAYDI',   COUNT(*) FROM dbo.OLCUM_KAYDI
UNION ALL SELECT N'YONETICI',      COUNT(*) FROM dbo.YONETICI;

PRINT N'SporSalonuDB betiği tamamlandı.';
GO

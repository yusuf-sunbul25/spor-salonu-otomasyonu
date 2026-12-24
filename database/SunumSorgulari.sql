/* =====================================================================
   SUNUM SORGULARI — SporSalonuDB
   Azure Portal > SQL veritabanı > Query editor  veya  SSMS / Azure Data Studio
   içinde bölüm bölüm seçip çalıştırın (F5 / Run).
   Trigger denemeleri BEGIN TRAN ... ROLLBACK içinde: veriler değişmez.
   ===================================================================== */

-- 1) Veritabanındaki tüm nesneler (tablo, view, trigger, prosedür, fonksiyon)
SELECT o.type_desc AS nesne_turu, s.name + '.' + o.name AS nesne, o.create_date
FROM sys.objects o JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE o.type IN ('U', 'V', 'TR', 'P', 'FN')
ORDER BY o.type_desc, o.name;

-- 2) Tablolar ve satır sayıları
SELECT t.name AS tablo, SUM(p.rows) AS satir_sayisi
FROM sys.tables t JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
GROUP BY t.name ORDER BY t.name;

-- 3) Kısıtlar (PK, FK, UNIQUE, CHECK) — 3NF ve veri bütünlüğü
SELECT OBJECT_NAME(parent_object_id) AS tablo, name AS kisit, type_desc AS tur
FROM sys.objects
WHERE type IN ('PK', 'F', 'UQ', 'C')
ORDER BY tablo, tur, kisit;

-- 4) Trigger / view / prosedür kodunu veritabanının içinden göster
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.trg_SalonGiris_UyelikKontrol'))   AS uyelik_trigger_kodu;
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.trg_DersKayit_KontenjanKontrol')) AS kontenjan_trigger_kodu;
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.sp_UyelikSatinAl'))               AS satin_al_prosedur_kodu;
-- SSMS'te satır satır görmek için:  EXEC sp_helptext 'dbo.trg_SalonGiris_UyelikKontrol';

/* ---------------------------------------------------------------------
   5) ZORUNLU RAPORLAR
   --------------------------------------------------------------------- */
-- 5a) Aylık gelir (özet + paket dağılımı)
EXEC dbo.sp_AylikGelirRaporu;

-- 5b) En dolu dersler (en doludan en boşa)
SELECT doluluk_sirasi, ders_adi, antrenor_adi, gun_adi, baslangic_saati,
       kayitli_uye_sayisi, kontenjan, doluluk_orani
FROM dbo.vw_EnDoluDersler
ORDER BY doluluk_sirasi;

-- 5c) Üyelerin güncel durumu
SELECT uye_id, ad, soyad, paket_adi, son_bitis_tarihi, kalan_gun, uyelik_gecerli
FROM dbo.vw_UyeAktifUyelik
ORDER BY uyelik_gecerli DESC, kalan_gun;

/* ---------------------------------------------------------------------
   6) TRIGGER CANLI DEMO — Üyeliği bitmiş üye (Oğuz, uye_id = 11) giriş yapamaz
   --------------------------------------------------------------------- */
BEGIN TRY
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (11, 1);
    PRINT N'Giriş kabul edildi (beklenmiyordu)';
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS hata_kodu, ERROR_MESSAGE() AS trigger_mesaji;
END CATCH;

-- 7) TRIGGER CANLI DEMO — Kontenjanı dolu ders (program_id = 5, 3/3)
BEGIN TRY
    INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (5, 10);
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS hata_kodu, ERROR_MESSAGE() AS trigger_mesaji;
END CATCH;

/* ---------------------------------------------------------------------
   8) TRANSACTION DEMO — sp_UyelikSatinAl: UYELIK + ODEME birlikte oluşur
   Sonra ROLLBACK ile geri alınır, veri değişmez.
   --------------------------------------------------------------------- */
BEGIN TRANSACTION;
    SELECT COUNT(*) AS uyelik_once FROM dbo.UYELIK;
    EXEC dbo.sp_UyelikSatinAl @uye_id = 11, @paket_id = 2, @odeme_yontemi = N'Nakit';
    SELECT COUNT(*) AS uyelik_sonra FROM dbo.UYELIK;
    -- Artık aynı üye girebilir:
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (11, 1);
    SELECT TOP (1) giris_id, uye_id, giris_zamani FROM dbo.SALON_GIRIS ORDER BY giris_id DESC;
ROLLBACK TRANSACTION;
SELECT COUNT(*) AS uyelik_rollback_sonrasi FROM dbo.UYELIK;

/* ---------------------------------------------------------------------
   9) PAROLA SAKLAMA — düz metin yok, yalnızca BCrypt hash
   Parola uygulamada kurallardan geçer (ad, soyad, TC'den art arda 3 hane,
   doğum yılı, telefon, ardışık dizi, yaygın kelime içeremez), BCrypt cost 12
   ile tuzlanıp hash'lenir. Veritabanı da CHECK kısıtıyla düz metni reddeder.
   --------------------------------------------------------------------- */
-- 9a) Saklanan değerler: hepsi $2a$12$... ile başlayan 60 karakterlik hash
SELECT TOP (5) uye_id, ad, soyad, sifre_hash, LEN(sifre_hash) AS uzunluk FROM dbo.UYE ORDER BY uye_id;

-- 9b) Parola hash kısıtları
SELECT OBJECT_NAME(parent_object_id) AS tablo, name AS kisit, definition
FROM sys.check_constraints
WHERE name LIKE N'CK_%sifre_hash'
ORDER BY tablo;

-- 9c) CANLI DEMO — düz metin parola kaydetme denemesi reddedilir
BEGIN TRY
    INSERT INTO dbo.UYE (ad, soyad, tc_no, email, sifre_hash)
    VALUES (N'Deneme', N'Kullanıcı', '19999999990', N'deneme@ornek.com', 'Kuvvet#Hedef47');
    PRINT N'Beklenmedik: düz metin parola kabul edildi!';
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS hata_no, ERROR_MESSAGE() AS hata_mesaji;
END CATCH;

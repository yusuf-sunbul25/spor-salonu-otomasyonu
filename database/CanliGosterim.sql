/* =====================================================================
   CANLI GÖSTERİM — SporSalonuDB  (sunumun 12. slaytı)
   Önce SporSalonuDB.sql baştan sona çalıştırılmış olmalı (F5).
   Her adımı fareyle seçip tek başına çalıştırın (seçili kısım + F5 / Run).
   Veriyi değiştiren denemeler BEGIN TRAN ... ROLLBACK içindedir:
   gösterimden sonra örnek veri olduğu gibi kalır.
   ===================================================================== */
USE SporSalonuDB;
GO
SET LANGUAGE Turkish;
GO

-- ADIM 1: Tablolar ve kayıt sayıları (11 tablo, 209 kayıt)
SELECT t.name AS tablo, SUM(p.rows) AS kayit_sayisi
FROM sys.tables t
JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
GROUP BY t.name ORDER BY t.name;
GO

-- ADIM 2: Kalan gün (S1'in kısa hâli) — Emre: bu üyelikte 3 gün, yenilemeyle 94 gün
SELECT u.uye_id, u.ad + N' ' + u.soyad AS uye, p.paket_adi, m.bitis_tarihi,
       DATEDIFF(DAY, CAST(dbo.fn_Simdi() AS DATE), m.bitis_tarihi) AS bu_uyelik_kalan_gun,
       dbo.fn_KalanGun(u.uye_id)                                   AS yenileme_dahil_kalan_gun
FROM dbo.UYE u
JOIN dbo.UYELIK m        ON m.uye_id = u.uye_id
JOIN dbo.UYELIK_PAKETI p ON p.paket_id = m.paket_id
WHERE m.aktif_mi = 1
  AND CAST(dbo.fn_Simdi() AS DATE) BETWEEN m.baslangic_tarihi AND m.bitis_tarihi
ORDER BY bu_uyelik_kalan_gun;
GO

-- ADIM 3: HAVING — toplam geliri 10.000 TL ve üzeri olan paketler (S4)
SELECT p.paket_adi, COUNT(*) AS satis_adedi, SUM(o.tutar) AS toplam_gelir
FROM dbo.ODEME o
JOIN dbo.UYELIK m        ON m.uyelik_id = o.uyelik_id
JOIN dbo.UYELIK_PAKETI p ON p.paket_id  = m.paket_id
WHERE o.durum = N'Tamamlandi'
GROUP BY p.paket_adi
HAVING SUM(o.tutar) >= 10000
ORDER BY toplam_gelir DESC;
GO

-- ADIM 4: TETİKLEYİCİ — üyeliği bitmiş Oğuz (uye_id = 11) salona girmeye çalışıyor
--         Beklenen: Msg 50001 "Erişim engellendi: Üyelik süresi dolmuş ..."
INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (11, 1);
GO

-- ADIM 5: SAKLI YORDAM — Oğuz'a paket sat, sonra tekrar girmeyi dene (sonunda GERİ ALINIR)
BEGIN TRANSACTION;
    EXEC dbo.sp_UyelikSatinAl @uye_id = 11, @paket_id = 2, @odeme_yontemi = N'Nakit';
    INSERT INTO dbo.SALON_GIRIS (uye_id, turnike_no) VALUES (11, 1);
    SELECT TOP (1) giris_id, uye_id, giris_zamani FROM dbo.SALON_GIRIS
    WHERE uye_id = 11 ORDER BY giris_id DESC;          -- giriş artık kabul edildi
ROLLBACK TRANSACTION;                                  -- örnek veri eski hâline döner
GO

-- ADIM 6: KONTENJAN — dolu Reformer Pilates seansına (program 5) kayıt denemesi
--         Beklenen: Msg 50010 "Derse kayıt yapılamaz: Ders kontenjanı dolu."
SELECT program_id, ders_adi, gun_adi, kontenjan, kayitli_uye_sayisi, bos_yer
FROM dbo.vw_DersProgrami WHERE program_id = 5;
INSERT INTO dbo.DERS_KAYIT (program_id, uye_id) VALUES (5, 1);
GO

-- ADIM 7: CHECK kısıtı — düz metin parola kaydedilemez (Msg 547, CK_UYE_sifre_hash)
UPDATE dbo.UYE SET sifre_hash = N'123456' WHERE uye_id = 1;
GO

-- ADIM 8: YETKİ — raporlama kullanıcısı görünümü okur, tabloyu okuyamaz (Msg 229)
EXECUTE AS USER = N'usr_rapor';
    SELECT TOP (3) * FROM dbo.vw_AylikGelir ORDER BY yil DESC, ay DESC;   -- çalışır
    SELECT * FROM dbo.UYE;                                                -- 229 hatası
REVERT;
GO
SELECT USER_NAME() AS su_anki_kullanici;   -- REVERT sonrası tekrar dbo
GO

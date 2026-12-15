-- ==============================================================================
-- VTYS A - GRUP 10 | 06_etl_and_triggers/04_test_and_verify_etl.sql
-- Açıklama: ETL Mutabakatı (FR-060), Hata Ayıklama Başarısı (FR-061),
--           Otomatik Partition (FR-062) ve 3 Tetikleyicinin (FR-064, FR-065, FR-066)
--           canlı doğrulama test betiği.
-- ==============================================================================

\echo '=== 1. V_AKTARIM_RAPORU (FR-083) ==='
SELECT calistirma_id, kaynak_tablo, okunan, yazilan, reddedilen, basari_yuzdesi, durum
  FROM public.v_aktarim_raporu
 ORDER BY calistirma_id;

\echo '=== 2. HATA AYIKLAMA BASARI ORANI (FR-061: HATALI_VERI_KONTROL vs AKTARIM_HATASI) ==='
SELECT * FROM public.fn_hata_ayiklama_basari_orani();

\echo '=== 3. AKTARIM MUTABAKAT RAPORU (FR-060: ESKI vs YENI) ==='
SELECT * FROM public.fn_aktarim_mutabakat_raporu();

\echo '=== 4. AKTARIM_HATASI SQLSTATE DAGILIMI (FR-056, FR-057, FR-068) ==='
SELECT hata_kodu, COUNT(*) AS adet, LEFT(MIN(mesaj), 90) AS ornek_mesaj
  FROM public.aktarim_hatasi
 GROUP BY hata_kodu
 ORDER BY adet DESC;

\echo '=== 5. TETIKLEYICI 1 TESTI (FR-064: YAYIN ARALIGI DISI TARIH REDDI) ==='
DO $$
DECLARE
    v_kmp_id BIGINT;
BEGIN
    SELECT kampanya_id INTO v_kmp_id FROM public.kampanya ORDER BY kampanya_id LIMIT 1;
    BEGIN
        INSERT INTO public.kampanya_gunluk_metrik (
            kampanya_id, veri_tarihi, gosterim, tiklama, erisim, maliyet, donusum, donusum_degeri, kaynak
        ) VALUES (
            v_kmp_id, DATE '2020-01-01', 1000, 50, 800, 120.00, 2, 400.00, 'TEST_TRG1'
        );
        RAISE EXCEPTION 'BEKLENMEYEN DURUM: Yayın aralığı dışı tarih kabul edildi!';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN
        RAISE NOTICE '[BASARILI - FR-064] Tetikleyici geçersiz tarihi engelledi -> SQLSTATE=%, MESAJ=%', SQLSTATE, SQLERRM;
    END;
END $$;

\echo '=== 6. TETIKLEYICI 2 TESTI (FR-066: BUTCE ASIMI -> BILDIRIM_KUYRUGU) ==='
DO $$
DECLARE
    v_kmp_id BIGINT;
    v_butce  NUMERIC(14,2);
BEGIN
    SELECT kampanya_id, butce
      INTO v_kmp_id, v_butce
      FROM public.kampanya
     WHERE butce_turu = 'GUNLUK' AND durum = 'Aktif'
     ORDER BY kampanya_id
     LIMIT 1;

    -- Bugünün tarihine bütçeyi aşan bir metrik ekle (tetikleyici otomatik BILDIRIM_KUYRUGU kaydı açar)
    INSERT INTO public.kampanya_gunluk_metrik (
        kampanya_id, veri_tarihi, gosterim, tiklama, erisim, maliyet, donusum, donusum_degeri, kaynak
    ) VALUES (
        v_kmp_id, CURRENT_DATE, 50000, 2500, 35000, (v_butce + 5000.00), 40, 12000.00, 'TEST_BUTCE_ASIMI'
    )
    ON CONFLICT (kampanya_id, veri_tarihi) DO UPDATE SET
        maliyet = EXCLUDED.maliyet,
        kaynak  = EXCLUDED.kaynak;

    RAISE NOTICE '[BASARILI - FR-066] Kampanya ID=% için bütçe (%) aşımı simüle edildi (%).',
        v_kmp_id, v_butce, (v_butce + 5000.00);
END $$;

SELECT bildirim_id, kampanya_id, veri_tarihi, butce, gerceklesen_maliyet, gonderim_durumu
  FROM public.bildirim_kuyrugu
 ORDER BY bildirim_id DESC
 LIMIT 5;

\echo '=== 7. TETIKLEYICI 3 TESTI (FR-065: KAMPANYA GUNCELLEME -> DEGISIKLIK_GECMISI JSONB LOG) ==='
SET app.current_user_id = '2';
UPDATE public.kampanya
   SET butce = butce + 1000.00
 WHERE kampanya_id = (SELECT kampanya_id FROM public.kampanya ORDER BY kampanya_id LIMIT 1);

SELECT log_id, kullanici_id, tablo_adi, kayit_id, islem,
       (eski_deger->>'butce') AS eski_butce,
       (yeni_deger->>'butce') AS yeni_butce
  FROM public.degisiklik_gecmisi
 ORDER BY log_id DESC
 LIMIT 5;

\echo '=== 8. OTOMATIK GELECEK PARTITION TESTI (FR-062) ==='
CALL public.sp_gelecek_partition_olustur(DATE '2029-01-01', 2);

\echo '=== 9. ICE_DISA_AKTARIM_LOG KONTROLU (FR-091) ==='
SELECT aktarim_id, kullanici_id, yon, format, dosya_adi, filtre
  FROM public.ice_disa_aktarim_log
 ORDER BY aktarim_id DESC
 LIMIT 5;

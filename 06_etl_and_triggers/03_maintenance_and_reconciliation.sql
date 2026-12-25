-- ==============================================================================
-- T.C. ESKİŞEHİR OSMANGAZİ ÜNİVERSİTESİ - BİLGİSAYAR MÜHENDİSLİĞİ BÖLÜMÜ
-- VTYS A - GRUP 10 | ADIN.AI Reklam Kampanya Verileri Yeniden Tasarımı
--
-- Dosya : 06_etl_and_triggers/03_maintenance_and_reconciliation.sql
-- Kapsam: FR-040, FR-060, FR-061, FR-062, FR-091
-- Açıklama:
--   1) sp_gelecek_partition_olustur(p_ay_sayisi): Gelecek ayların RANGE partition'larını açar (FR-062)
--   2) fn_aktarim_mutabakat_raporu(): Eski vs. Yeni harcama/tıklama/satır mutabakatı (FR-060)
--   3) fn_hata_ayiklama_basari_orani(): HATALI_VERI_KONTROL vs. AKTARIM_HATASI kıyaslaması (FR-061)
--   4) staging_csv_kampanya_metrik + sp_csv_metrik_aktar(): Harici CSV doğrulama ve aktarım (FR-040, FR-091)
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. OTOMATİK GELECEK DÖNEM PARTITION OLUŞTURMA YORDAMI (FR-062)
--    Mevcut en ileri tarihli bölümden sonraki p_ay_sayisi ay için hem
--    kampanya_gunluk_metrik hem reklam_grubu_gunluk_metrik tablolarında
--    eksik olan aylık RANGE partition'larını güvenle oluşturur.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_gelecek_partition_olustur(
    p_baslangic_ay DATE DEFAULT NULL,
    p_ay_sayisi    INT  DEFAULT 3
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_ay            DATE := date_trunc('month', COALESCE(p_baslangic_ay, CURRENT_DATE))::date;
    v_sonraki       DATE;
    v_ek            TEXT;
    v_kmp_tablo     TEXT;
    v_grp_tablo     TEXT;
    v_olusturulan   INT := 0;
    i               INT;
BEGIN
    FOR i IN 0..(GREATEST(p_ay_sayisi, 1) - 1) LOOP
        v_sonraki   := (v_ay + INTERVAL '1 month')::date;
        v_ek        := to_char(v_ay, 'YYYY_MM');
        v_kmp_tablo := 'p_kampanya_metrik_' || v_ek;
        v_grp_tablo := 'p_reklam_grubu_metrik_' || v_ek;

        IF to_regclass('public.' || v_kmp_tablo) IS NULL THEN
            EXECUTE format(
                'CREATE TABLE public.%I PARTITION OF public.kampanya_gunluk_metrik FOR VALUES FROM (%L) TO (%L)',
                v_kmp_tablo, v_ay, v_sonraki
            );
            v_olusturulan := v_olusturulan + 1;
        END IF;

        IF to_regclass('public.' || v_grp_tablo) IS NULL THEN
            EXECUTE format(
                'CREATE TABLE public.%I PARTITION OF public.reklam_grubu_gunluk_metrik FOR VALUES FROM (%L) TO (%L)',
                v_grp_tablo, v_ay, v_sonraki
            );
            v_olusturulan := v_olusturulan + 1;
        END IF;

        v_ay := v_sonraki;
    END LOOP;

    RAISE NOTICE '[sp_gelecek_partition_olustur] Kontrol tamamlandı. Yeni oluşturulan partition adedi: %', v_olusturulan;
END;
$$;


-- ------------------------------------------------------------------------------
-- 2. AKTARIM MUTABAKAT RAPORU FONKSİYONU (FR-060)
--    Eski yapıdaki geçerli kayıtlar ile yeni 3NF şemaya aktarılan kayıtların
--    satır sayısı, toplam harcama ve toplam tıklama değerlerini karşılaştırır.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_aktarim_mutabakat_raporu()
RETURNS TABLE (
    seviye           TEXT,
    eski_temiz_satir BIGINT,
    yeni_satir       BIGINT,
    satir_farki      BIGINT,
    eski_harcama     NUMERIC(16,2),
    yeni_harcama     NUMERIC(16,2),
    harcama_farki    NUMERIC(16,2),
    eski_tiklama     BIGINT,
    yeni_tiklama     BIGINT,
    mutabakat_durumu TEXT
)
LANGUAGE sql
AS $$
WITH kmp_eski AS (
    SELECT
        COUNT(*) AS satir,
        ROUND(COALESCE(SUM(lg.maliyet), 0)::numeric, 2) AS harcama,
        COALESCE(SUM(lg.tiklama), 0) AS tiklama
    FROM public.legacy_kampanya_gunluk lg
    JOIN public.legacy_kampanya_bilgi kb ON kb.kampanya_kodu = lg.kampanya_kodu
    WHERE COALESCE(lg.gosterim, 0) >= 0
      AND COALESCE(lg.tiklama, 0) >= 0
      AND COALESCE(lg.maliyet, 0) >= 0
      AND COALESCE(lg.tiklama, 0) <= COALESCE(lg.gosterim, 0)
      AND lg.veri_tarihi <= CURRENT_DATE
),
kmp_yeni AS (
    SELECT
        COUNT(*) AS satir,
        COALESCE(SUM(maliyet), 0)::numeric(16,2) AS harcama,
        COALESCE(SUM(tiklama), 0) AS tiklama
    FROM public.kampanya_gunluk_metrik
    WHERE kaynak = 'LEGACY_AKTARIM'
),
grp_eski AS (
    SELECT
        COUNT(*) AS satir,
        ROUND(COALESCE(SUM(lg.maliyet), 0)::numeric, 2) AS harcama,
        COALESCE(SUM(lg.tiklama), 0) AS tiklama
    FROM public.legacy_reklam_grubu_gunluk lg
    JOIN public.legacy_kampanya_bilgi kb ON kb.kampanya_kodu = lg.kampanya_kodu
    WHERE COALESCE(lg.gosterim, 0) >= 0
      AND COALESCE(lg.tiklama, 0) >= 0
      AND COALESCE(lg.maliyet, 0) >= 0
      AND COALESCE(lg.tiklama, 0) <= COALESCE(lg.gosterim, 0)
      AND lg.veri_tarihi <= CURRENT_DATE
),
grp_yeni AS (
    SELECT
        COUNT(*) AS satir,
        COALESCE(SUM(maliyet), 0)::numeric(16,2) AS harcama,
        COALESCE(SUM(tiklama), 0) AS tiklama
    FROM public.reklam_grubu_gunluk_metrik
    WHERE kaynak = 'LEGACY_AKTARIM'
)
SELECT
    'KAMPANYA_GUNLUK_METRIK'::TEXT,
    ke.satir, ky.satir, (ke.satir - ky.satir),
    ke.harcama, ky.harcama, (ke.harcama - ky.harcama),
    ke.tiklama, ky.tiklama,
    CASE WHEN ke.satir = ky.satir AND ke.harcama = ky.harcama AND ke.tiklama = ky.tiklama
         THEN 'TAM_MUTABAKAT' ELSE 'FARK_VAR' END
FROM kmp_eski ke CROSS JOIN kmp_yeni ky
UNION ALL
SELECT
    'REKLAM_GRUBU_GUNLUK_METRIK'::TEXT,
    ge.satir, gy.satir, (ge.satir - gy.satir),
    ge.harcama, gy.harcama, (ge.harcama - gy.harcama),
    ge.tiklama, gy.tiklama,
    CASE WHEN ge.satir = gy.satir AND ge.harcama = gy.harcama AND ge.tiklama = gy.tiklama
         THEN 'TAM_MUTABAKAT' ELSE 'FARK_VAR' END
FROM grp_eski ge CROSS JOIN grp_yeni gy;
$$;


-- ------------------------------------------------------------------------------
-- 3. HATA AYIKLAMA BAŞARI ORANI FONKSİYONU (FR-061)
--    HATALI_VERI_KONTROL tablosundaki bilerek enjekte edilen hata sayısı ile
--    AKTARIM_HATASI tablosunda yakalanan gerçek hata sayısını kaynak bazında kıyaslar.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_hata_ayiklama_basari_orani()
RETURNS TABLE (
    kaynak_tablo            VARCHAR(64),
    enjekte_edilen_hata     BIGINT,
    yakalanan_hata          BIGINT,
    ayiklama_basari_yuzdesi NUMERIC(6,2)
)
LANGUAGE sql
AS $$
WITH beklenen AS (
    SELECT kaynak_tablo, SUM(adet)::BIGINT AS enjekte_edilen
      FROM public.hatali_veri_kontrol
     GROUP BY kaynak_tablo
),
son_calistirmalar AS (
    SELECT DISTINCT ON (kaynak_tablo) calistirma_id, kaynak_tablo, reddedilen
      FROM public.aktarim_calistirma
     WHERE durum = 'BASARILI'
     ORDER BY kaynak_tablo, calistirma_id DESC
)
SELECT
    b.kaynak_tablo,
    b.enjekte_edilen,
    COALESCE(sc.reddedilen, 0)::BIGINT AS yakalanan,
    ROUND(
        (LEAST(COALESCE(sc.reddedilen, 0), b.enjekte_edilen)::numeric / NULLIF(b.enjekte_edilen, 0)::numeric) * 100,
        2
    ) AS basari_yuzdesi
FROM beklenen b
LEFT JOIN son_calistirmalar sc ON sc.kaynak_tablo = b.kaynak_tablo
ORDER BY b.kaynak_tablo;
$$;


-- ------------------------------------------------------------------------------
-- 4. HARİCİ CSV İÇE AKTARMA VE TİP 4 (MÜKERRER) DOĞRULAMA YORDAMI (FR-040, FR-091)
--    CSV satırları önce staging_csv_kampanya_metrik tablosuna COPY edilir,
--    ardından sp_csv_metrik_aktar() çağrılır:
--      - Aynı CSV içindeki mükerrer (kampanya_kodu, veri_tarihi) satırları (Tip 4 -> SQLSTATE 23505)
--      - Negatif maliyet/tıklama (Tip 1 -> SQLSTATE 23514)
--      - Tıklama > Gösterim (Tip 2 -> SQLSTATE 23514)
--      - Tanımsız kampanya kodu (Tip 3 -> SQLSTATE 23503)
--      yakalanıp AKTARIM_HATASI'na yazılır, temiz satırlar KAMPANYA_GUNLUK_METRIK'e UPSERT edilir.
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.staging_csv_kampanya_metrik (
    satir_no       BIGSERIAL PRIMARY KEY,
    kampanya_kodu  VARCHAR(64),
    veri_tarihi    DATE,
    gosterim       BIGINT,
    tiklama        BIGINT,
    erisim         BIGINT,
    maliyet        NUMERIC(14,2),
    donusum        INT,
    donusum_degeri NUMERIC(14,2),
    kaynak         VARCHAR(50) DEFAULT 'CSV_YUKLEME'
);

CREATE OR REPLACE PROCEDURE public.sp_csv_metrik_aktar(
    p_dosya_adi    VARCHAR(255) DEFAULT 'ornek_csv_yukleme_hatali.csv',
    p_kullanici_id BIGINT       DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_calistirma_id BIGINT;
    v_okunan        BIGINT := 0;
    v_yazilan       BIGINT := 0;
    v_reddedilen    BIGINT := 0;
    r_csv           RECORD;
    v_kampanya_id   BIGINT;
    v_gorulen_cnt   INT;
BEGIN
    INSERT INTO public.aktarim_calistirma (kaynak_tablo, baslangic, durum)
    VALUES (p_dosya_adi, clock_timestamp(), 'DEVAM_EDIYOR')
    RETURNING calistirma_id INTO v_calistirma_id;

    -- Aynı CSV içinde daha önce görülen (kampanya_kodu, veri_tarihi) çiftlerini takip etmek için geçici tablo
    CREATE TEMP TABLE IF NOT EXISTS tmp_csv_gorulen (
        kampanya_kodu VARCHAR(64),
        veri_tarihi   DATE,
        PRIMARY KEY (kampanya_kodu, veri_tarihi)
    ) ON COMMIT DROP;
    TRUNCATE TABLE tmp_csv_gorulen;

    FOR r_csv IN
        SELECT * FROM public.staging_csv_kampanya_metrik ORDER BY satir_no
    LOOP
        v_okunan := v_okunan + 1;
        BEGIN
            -- Tip 4 Hata (FR-040): Aynı CSV içinde mükerrer (kampanya_kodu, veri_tarihi) kontrolü
            SELECT COUNT(*) INTO v_gorulen_cnt
              FROM tmp_csv_gorulen
             WHERE kampanya_kodu = trim(r_csv.kampanya_kodu)
               AND veri_tarihi   = r_csv.veri_tarihi;

            IF v_gorulen_cnt > 0 THEN
                RAISE EXCEPTION USING
                    ERRCODE = '23505',
                    MESSAGE = format(
                        'FR-040 Mükerrer CSV Kaydı: (%s, %s) aynı dosya içinde birden fazla kez yer alıyor.',
                        trim(r_csv.kampanya_kodu), r_csv.veri_tarihi
                    );
            END IF;

            -- Tip 3 Hata: Kampanya kodu eşleştirme
            SELECT kampanya_id INTO v_kampanya_id
              FROM public.kampanya
             WHERE trim(kampanya_kodu) = trim(r_csv.kampanya_kodu);

            IF v_kampanya_id IS NULL THEN
                RAISE EXCEPTION USING
                    ERRCODE = '23503',
                    MESSAGE = format('Tanımsız CSV kampanya_kodu: "%s"', trim(r_csv.kampanya_kodu));
            END IF;

            -- Geçerli satır için INSERT/UPSERT dene (CHECK kısıtları ve Trigger'lar otomatik devrede!)
            INSERT INTO public.kampanya_gunluk_metrik (
                kampanya_id, veri_tarihi, gosterim, tiklama, erisim,
                maliyet, donusum, donusum_degeri, kaynak
            ) VALUES (
                v_kampanya_id, r_csv.veri_tarihi, r_csv.gosterim, r_csv.tiklama, r_csv.erisim,
                r_csv.maliyet, r_csv.donusum, r_csv.donusum_degeri, COALESCE(r_csv.kaynak, 'CSV_YUKLEME')
            )
            ON CONFLICT (kampanya_id, veri_tarihi) DO UPDATE SET
                gosterim       = EXCLUDED.gosterim,
                tiklama        = EXCLUDED.tiklama,
                erisim         = EXCLUDED.erisim,
                maliyet        = EXCLUDED.maliyet,
                donusum        = EXCLUDED.donusum,
                donusum_degeri = EXCLUDED.donusum_degeri,
                kaynak         = EXCLUDED.kaynak;

            INSERT INTO tmp_csv_gorulen (kampanya_kodu, veri_tarihi)
            VALUES (trim(r_csv.kampanya_kodu), r_csv.veri_tarihi);

            v_yazilan := v_yazilan + 1;

        EXCEPTION WHEN OTHERS THEN
            v_reddedilen := v_reddedilen + 1;
            INSERT INTO public.aktarim_hatasi (
                calistirma_id, kaynak_satir, hata_kodu, mesaj, zaman
            ) VALUES (
                v_calistirma_id,
                to_jsonb(r_csv),
                SQLSTATE,
                SQLERRM,
                CURRENT_TIMESTAMP
            );
        END;
    END LOOP;

    UPDATE public.aktarim_calistirma
       SET bitis      = clock_timestamp(),
           okunan     = v_okunan,
           yazilan    = v_yazilan,
           reddedilen = v_reddedilen,
           durum      = 'BASARILI'
     WHERE calistirma_id = v_calistirma_id;

    -- FR-091: İçe aktarım log kaydı
    INSERT INTO public.ice_disa_aktarim_log (
        kullanici_id, yon, format, filtre, dosya_adi
    ) VALUES (
        p_kullanici_id,
        'ICE',
        'CSV',
        jsonb_build_object('okunan', v_okunan, 'yazilan', v_yazilan, 'reddedilen', v_reddedilen),
        p_dosya_adi
    );

    -- İşlem sonrası staging tablosunu temizle
    TRUNCATE TABLE public.staging_csv_kampanya_metrik RESTART IDENTITY;

    RAISE NOTICE '[sp_csv_metrik_aktar] Dosya: % -> Okunan: %, Yazılan: %, Reddedilen: %',
        p_dosya_adi, v_okunan, v_yazilan, v_reddedilen;
END;
$$;

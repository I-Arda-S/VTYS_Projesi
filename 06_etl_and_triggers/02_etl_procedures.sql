-- ==============================================================================
-- T.C. ESKİŞEHİR OSMANGAZİ ÜNİVERSİTESİ - BİLGİSAYAR MÜHENDİSLİĞİ BÖLÜMÜ
-- VTYS A - GRUP 10 | ADIN.AI Reklam Kampanya Verileri Yeniden Tasarımı
--
-- Dosya : 06_etl_and_triggers/02_etl_procedures.sql
-- Kapsam: FR-052, FR-053, FR-054, FR-055, FR-056, FR-057, FR-058, FR-059, FR-068, FR-076, NFR-007
-- Açıklama:
--   Eski yapı (legacy_*) tablolarından yeni 3NF şemaya yüksek hızlı set-based
--   ve EXCEPTION tabanlı hata izolasyonlu (idempotent) veri aktarım saklı yordamları:
--     1) sp_tanim_verisi_aktar()
--     2) sp_kampanya_metrik_aktar(p_baslangic, p_bitis)
--     3) sp_reklam_grubu_metrik_aktar(p_baslangic, p_bitis)
--     4) sp_kampanya_skor_aktar(p_baslangic, p_bitis)
--     5) sp_tum_verileri_aktar(p_baslangic, p_bitis)
--   Not: Süre ölçümünde clock_timestamp() kullanılır; CURRENT_TIMESTAMP işlem boyunca
--   sabit kaldığından gecen_sure_sn her zaman 0 çıkardı.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. TANIM VERİLERİ AKTARIM SAKLI YORDAMI (FR-052, NFR-007)
--    legacy_kampanya_bilgi (+ legacy_skor_gunluk marka adları) ve
--    legacy_reklam_grubu_gunluk üzerinden PLATFORM, MARKA, REKLAM_HESABI,
--    KAMPANYA ve REKLAM_GRUBU tablolarını normalize ederek (3NF) doldurur.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_tanim_verisi_aktar()
LANGUAGE plpgsql
AS $$
DECLARE
    v_calistirma_id BIGINT;
    v_okunan        BIGINT := 0;
    v_yazilan       BIGINT := 0;
    v_reddedilen    BIGINT := 0;
    v_rc            BIGINT := 0;
    v_grup_sayisi   BIGINT := 0;
    r_kmp           RECORD;
    v_hesap_id      BIGINT;
    v_durum_yeni    VARCHAR(20);
    v_butce_turu    VARCHAR(20);
BEGIN
    INSERT INTO public.aktarim_calistirma (kaynak_tablo, baslangic, durum)
    VALUES ('legacy_kampanya_bilgi', clock_timestamp(), 'DEVAM_EDIYOR')
    RETURNING calistirma_id INTO v_calistirma_id;

    -- Toplu ilk aktarım sırasında denetim tablosunu binlerce INSERT ile şişirmemek için
    -- sadece bu işlem boyunca audit tetikleyicisini sessize al (kullanıcı güncellemeleri her zaman loglanır)
    PERFORM set_config('app.skip_audit_trigger', 'on', true);

    -- A) PLATFORM normalizasyonu (FR-012)
    INSERT INTO public.platform (ad)
    SELECT DISTINCT
        CASE UPPER(trim(kaynak_platform))
            WHEN 'GOOGLE' THEN 'Google Ads'
            WHEN 'META'   THEN 'Meta Ads'
            WHEN 'TIKTOK' THEN 'TikTok Ads'
            ELSE trim(kaynak_platform)
        END
    FROM public.legacy_kampanya_bilgi
    WHERE kaynak_platform IS NOT NULL
    ON CONFLICT (ad) DO NOTHING;

    -- B) MARKA normalizasyonu (FR-009): Marka adını legacy_skor_gunluk'ten eşle, yoksa koddan türet
    INSERT INTO public.marka (marka_kodu, ad)
    SELECT DISTINCT ON (b.marka_kodu)
        b.marka_kodu,
        COALESCE(
            NULLIF(trim(s.marka_adi), ''),
            'Marka ' || trim(b.marka_kodu)
        ) AS marka_adi
    FROM public.legacy_kampanya_bilgi b
    LEFT JOIN (
        SELECT DISTINCT marka_kodu, marka_adi
          FROM public.legacy_skor_gunluk
         WHERE marka_kodu IS NOT NULL AND marka_adi IS NOT NULL
    ) s ON trim(s.marka_kodu) = trim(b.marka_kodu)
    ORDER BY b.marka_kodu
    ON CONFLICT (marka_kodu) DO NOTHING;

    -- C) REKLAM_HESABI normalizasyonu (FR-010, FR-011)
    INSERT INTO public.reklam_hesabi (marka_id, platform_id, hesap_kodu, ad, para_birimi)
    SELECT DISTINCT ON (p.platform_id, b.hesap_kodu)
        m.marka_id,
        p.platform_id,
        b.hesap_kodu,
        m.ad || ' - ' || p.ad || ' (' || b.hesap_kodu || ')',
        'TRY'
    FROM public.legacy_kampanya_bilgi b
    JOIN public.marka m
      ON m.marka_kodu = b.marka_kodu
    JOIN public.platform p
      ON p.ad = CASE UPPER(trim(b.kaynak_platform))
                    WHEN 'GOOGLE' THEN 'Google Ads'
                    WHEN 'META'   THEN 'Meta Ads'
                    WHEN 'TIKTOK' THEN 'TikTok Ads'
                    ELSE trim(b.kaynak_platform)
                END
    ORDER BY p.platform_id, b.hesap_kodu
    ON CONFLICT (platform_id, hesap_kodu) DO NOTHING;

    -- D) KAMPANYA aktarımı (Set-based + hatalı satırlar için EXCEPTION izolasyonu)
    SELECT COUNT(*) INTO v_okunan FROM public.legacy_kampanya_bilgi;

    -- Temiz kampanyaları toplu aktar (FR-055, NFR-007 idempotent)
    INSERT INTO public.kampanya (
        hesap_id, kampanya_kodu, platform_kampanya_kodu, kampanya_adi,
        hedef, teklif_stratejisi, durum, baslangic_tarihi, bitis_tarihi,
        butce, butce_turu
    )
    SELECT
        rh.hesap_id,
        b.kampanya_kodu,
        b.platform_kampanya_kodu,
        LEFT(b.kampanya_adi, 255),
        LEFT(b.hedef, 100),
        LEFT(b.teklif_stratejisi_turu, 100),
        CASE UPPER(trim(b.durum))
            WHEN 'ACTIVE' THEN 'Aktif'
            WHEN 'PAUSED' THEN 'Duraklatıldı'
            ELSE 'Taslak'
        END,
        COALESCE(b.baslangic_tarihi, CURRENT_DATE - INTERVAL '730 days'),
        b.bitis_tarihi,
        b.butce,
        CASE UPPER(trim(b.butce_turu))
            WHEN 'DAILY'    THEN 'GUNLUK'
            WHEN 'LIFETIME' THEN 'TOPLAM'
            ELSE UPPER(trim(b.butce_turu))
        END
    FROM public.legacy_kampanya_bilgi b
    JOIN public.platform p
      ON p.ad = CASE UPPER(trim(b.kaynak_platform))
                    WHEN 'GOOGLE' THEN 'Google Ads'
                    WHEN 'META'   THEN 'Meta Ads'
                    WHEN 'TIKTOK' THEN 'TikTok Ads'
                    ELSE trim(b.kaynak_platform)
                END
    JOIN public.reklam_hesabi rh
      ON rh.platform_id = p.platform_id
     AND rh.hesap_kodu  = b.hesap_kodu
    WHERE b.butce >= 0
      AND (b.bitis_tarihi IS NULL OR b.bitis_tarihi >= COALESCE(b.baslangic_tarihi, CURRENT_DATE - INTERVAL '730 days'))
    ON CONFLICT (kampanya_kodu) DO UPDATE SET
        kampanya_adi      = EXCLUDED.kampanya_adi,
        durum             = EXCLUDED.durum,
        butce             = EXCLUDED.butce,
        butce_turu        = EXCLUDED.butce_turu,
        bitis_tarihi      = EXCLUDED.bitis_tarihi;

    GET DIAGNOSTICS v_rc = ROW_COUNT;
    v_yazilan := v_yazilan + v_rc;

    -- Kısıta takılabilecek/eşleşmeyen kalan satırları satır bazlı EXCEPTION ile izole et
    FOR r_kmp IN
        SELECT b.*
          FROM public.legacy_kampanya_bilgi b
         WHERE NOT EXISTS (
             SELECT 1 FROM public.kampanya k WHERE k.kampanya_kodu = b.kampanya_kodu
         )
    LOOP
        BEGIN
            SELECT rh.hesap_id INTO v_hesap_id
              FROM public.reklam_hesabi rh
             WHERE rh.hesap_kodu = r_kmp.hesap_kodu
             LIMIT 1;

            v_durum_yeni := CASE UPPER(trim(r_kmp.durum)) WHEN 'ACTIVE' THEN 'Aktif' ELSE 'Duraklatıldı' END;
            v_butce_turu := CASE UPPER(trim(r_kmp.butce_turu)) WHEN 'DAILY' THEN 'GUNLUK' ELSE 'TOPLAM' END;

            INSERT INTO public.kampanya (
                hesap_id, kampanya_kodu, platform_kampanya_kodu, kampanya_adi,
                hedef, teklif_stratejisi, durum, baslangic_tarihi, bitis_tarihi,
                butce, butce_turu
            ) VALUES (
                v_hesap_id, r_kmp.kampanya_kodu, r_kmp.platform_kampanya_kodu,
                LEFT(r_kmp.kampanya_adi, 255), LEFT(r_kmp.hedef, 100),
                LEFT(r_kmp.teklif_stratejisi_turu, 100), v_durum_yeni,
                COALESCE(r_kmp.baslangic_tarihi, CURRENT_DATE), r_kmp.bitis_tarihi,
                r_kmp.butce, v_butce_turu
            );
            v_yazilan := v_yazilan + 1;
        EXCEPTION WHEN OTHERS THEN
            v_reddedilen := v_reddedilen + 1;
            INSERT INTO public.aktarim_hatasi (calistirma_id, kaynak_satir, hata_kodu, mesaj)
            VALUES (v_calistirma_id, to_jsonb(r_kmp), SQLSTATE, SQLERRM);
        END;
    END LOOP;

    -- E) REKLAM_GRUBU tanımlarını legacy_reklam_grubu_gunluk üzerinden normalize et
    INSERT INTO public.reklam_grubu (
        kampanya_id, platform_reklam_grubu_kodu, ad, durum, max_teklif
    )
    SELECT DISTINCT ON (k.kampanya_id, g.reklam_grubu_kodu)
        k.kampanya_id,
        g.reklam_grubu_kodu,
        COALESCE(NULLIF(trim(g.reklam_grubu_adi), ''), 'Reklam Grubu ' || g.reklam_grubu_kodu),
        CASE UPPER(COALESCE(trim(g.durum), 'ACTIVE'))
            WHEN 'ACTIVE' THEN 'Aktif'
            WHEN 'PAUSED' THEN 'Duraklatıldı'
            ELSE 'Aktif'
        END,
        CASE WHEN g.max_teklif IS NOT NULL AND g.max_teklif >= 0 THEN ROUND(g.max_teklif::numeric, 2) ELSE NULL END
    FROM public.legacy_reklam_grubu_gunluk g
    JOIN public.kampanya k ON k.kampanya_kodu = g.kampanya_kodu
    ORDER BY k.kampanya_id, g.reklam_grubu_kodu
    ON CONFLICT (kampanya_id, platform_reklam_grubu_kodu) DO UPDATE SET
        ad         = EXCLUDED.ad,
        durum      = EXCLUDED.durum,
        max_teklif = EXCLUDED.max_teklif;

    GET DIAGNOSTICS v_grup_sayisi = ROW_COUNT;

    PERFORM set_config('app.skip_audit_trigger', 'off', true);

    UPDATE public.aktarim_calistirma
       SET bitis      = clock_timestamp(),
           okunan     = v_okunan,
           yazilan    = v_yazilan,
           reddedilen = v_reddedilen,
           durum      = 'BASARILI'
     WHERE calistirma_id = v_calistirma_id;

    RAISE NOTICE '[sp_tanim_verisi_aktar] Tamamlandı -> Kampanya Okunan: %, Yazılan: %, Reddedilen: %, Reklam Grubu: %',
        v_okunan, v_yazilan, v_reddedilen, v_grup_sayisi;
END;
$$;


-- ------------------------------------------------------------------------------
-- 2. KAMPANYA GÜNLÜK METRİK AKTARIM YORDAMI (FR-053 - FR-059, FR-068, NFR-007)
--    Parametre verilmezse FR-054 gereği bir önceki günü (CURRENT_DATE - 1) aktarır.
--    Hibrit Mimari (FR-055):
--      1. Adım: Temiz satırları tek toplu set-based UPSERT ile aktarır.
--      2. Adım: Şüpheli/hatalı satırları satır bazlı BEGIN..EXCEPTION WHEN OTHERS
--               bloğunda deneyerek gerçek PostgreSQL SQLSTATE ve SQLERRM ile
--               AKTARIM_HATASI tablosuna izole eder.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_kampanya_metrik_aktar(
    p_baslangic DATE DEFAULT NULL,
    p_bitis     DATE DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_bas           DATE := COALESCE(p_baslangic, (CURRENT_DATE - INTERVAL '1 day')::date);
    v_bit           DATE := COALESCE(p_bitis,     (CURRENT_DATE - INTERVAL '1 day')::date);
    v_calistirma_id BIGINT;
    v_okunan        BIGINT := 0;
    v_yazilan       BIGINT := 0;
    v_reddedilen    BIGINT := 0;
    v_rc            BIGINT := 0;
    r_satir         RECORD;
    v_kampanya_id   BIGINT;
BEGIN
    INSERT INTO public.aktarim_calistirma (kaynak_tablo, baslangic, durum)
    VALUES ('legacy_kampanya_gunluk', clock_timestamp(), 'DEVAM_EDIYOR')
    RETURNING calistirma_id INTO v_calistirma_id;

    SELECT COUNT(*)
      INTO v_okunan
      FROM public.legacy_kampanya_gunluk lg
     WHERE lg.veri_tarihi BETWEEN v_bas AND v_bit;

    -- Toplu tarihsel aktarım sırasında bütçe tetikleyicisini hız için atla
    -- (bütçe aşımı günlük canlı giriş/CSV/test sırasında aktif çalışır)
    PERFORM set_config('app.skip_budget_trigger', 'on', true);

    -- AŞAMA 1: SET-BASED TOPLU TEMİZ VERİ AKTARIMI (FR-055, FR-023, NFR-007)
    INSERT INTO public.kampanya_gunluk_metrik (
        kampanya_id, veri_tarihi, gosterim, tiklama, erisim,
        maliyet, donusum, donusum_degeri, kaynak
    )
    SELECT
        k.kampanya_id,
        lg.veri_tarihi,
        COALESCE(lg.gosterim, 0),
        COALESCE(lg.tiklama, 0),
        COALESCE(lg.erisim, 0),
        ROUND(COALESCE(lg.maliyet, 0)::numeric, 2),
        COALESCE(lg.donusum, 0)::int,
        ROUND(COALESCE(lg.donusum_degeri, 0)::numeric, 2),
        'LEGACY_AKTARIM'
    FROM public.legacy_kampanya_gunluk lg
    JOIN public.kampanya k
      ON k.kampanya_kodu = lg.kampanya_kodu
    WHERE lg.veri_tarihi BETWEEN v_bas AND v_bit
      AND COALESCE(lg.gosterim, 0) >= 0
      AND COALESCE(lg.tiklama, 0) >= 0
      AND COALESCE(lg.erisim, 0) >= 0
      AND COALESCE(lg.maliyet, 0) >= 0
      AND COALESCE(lg.donusum, 0) >= 0
      AND COALESCE(lg.donusum_degeri, 0) >= 0
      AND COALESCE(lg.tiklama, 0) <= COALESCE(lg.gosterim, 0)
      AND lg.veri_tarihi <= CURRENT_DATE
      AND lg.veri_tarihi >= k.baslangic_tarihi
      AND (k.bitis_tarihi IS NULL OR lg.veri_tarihi <= k.bitis_tarihi)
    ON CONFLICT (kampanya_id, veri_tarihi) DO UPDATE SET
        gosterim       = EXCLUDED.gosterim,
        tiklama        = EXCLUDED.tiklama,
        erisim         = EXCLUDED.erisim,
        maliyet        = EXCLUDED.maliyet,
        donusum        = EXCLUDED.donusum,
        donusum_degeri = EXCLUDED.donusum_degeri,
        kaynak         = EXCLUDED.kaynak;

    GET DIAGNOSTICS v_rc = ROW_COUNT;
    v_yazilan := v_yazilan + v_rc;

    PERFORM set_config('app.skip_budget_trigger', 'off', true);

    -- AŞAMA 2: HATALI / KISIT İHLALLİ SATIRLARI EXCEPTION İLE İZOLE ET (FR-056, FR-057, FR-068)
    FOR r_satir IN
        SELECT lg.*, k.kampanya_id AS eslesen_kampanya_id, k.baslangic_tarihi, k.bitis_tarihi
          FROM public.legacy_kampanya_gunluk lg
          LEFT JOIN public.kampanya k ON k.kampanya_kodu = lg.kampanya_kodu
         WHERE lg.veri_tarihi BETWEEN v_bas AND v_bit
           AND (
               k.kampanya_id IS NULL
               OR COALESCE(lg.gosterim, 0) < 0
               OR COALESCE(lg.tiklama, 0) < 0
               OR COALESCE(lg.erisim, 0) < 0
               OR COALESCE(lg.maliyet, 0) < 0
               OR COALESCE(lg.donusum, 0) < 0
               OR COALESCE(lg.donusum_degeri, 0) < 0
               OR COALESCE(lg.tiklama, 0) > COALESCE(lg.gosterim, 0)
               OR lg.veri_tarihi > CURRENT_DATE
               OR lg.veri_tarihi < k.baslangic_tarihi
               OR (k.bitis_tarihi IS NOT NULL AND lg.veri_tarihi > k.bitis_tarihi)
           )
    LOOP
        BEGIN
            IF r_satir.eslesen_kampanya_id IS NULL THEN
                -- Tip 3 Hata (FR-039): KAMPANYA tablosunda karşılığı olmayan yetim kampanya_kodu
                RAISE EXCEPTION USING
                    ERRCODE = '23503',
                    MESSAGE = format(
                        'Tanımsız kampanya_kodu (FK ihlali): "%s" kampanya tablosunda bulunamadı.',
                        trim(r_satir.kampanya_kodu)
                    );
            END IF;

            -- Gerçek INSERT denemesi: PostgreSQL CHECK veya TRIGGER kısıtı gerçek SQLSTATE fırlatır
            INSERT INTO public.kampanya_gunluk_metrik (
                kampanya_id, veri_tarihi, gosterim, tiklama, erisim,
                maliyet, donusum, donusum_degeri, kaynak
            ) VALUES (
                r_satir.eslesen_kampanya_id,
                r_satir.veri_tarihi,
                COALESCE(r_satir.gosterim, 0),
                COALESCE(r_satir.tiklama, 0),
                COALESCE(r_satir.erisim, 0),
                ROUND(COALESCE(r_satir.maliyet, 0)::numeric, 2),
                COALESCE(r_satir.donusum, 0)::int,
                ROUND(COALESCE(r_satir.donusum_degeri, 0)::numeric, 2),
                'LEGACY_AKTARIM'
            );
            v_yazilan := v_yazilan + 1;

        EXCEPTION WHEN OTHERS THEN
            v_reddedilen := v_reddedilen + 1;
            INSERT INTO public.aktarim_hatasi (
                calistirma_id, kaynak_satir, hata_kodu, mesaj, zaman
            ) VALUES (
                v_calistirma_id,
                jsonb_build_object(
                    'kampanya_kodu', trim(r_satir.kampanya_kodu),
                    'veri_tarihi',   r_satir.veri_tarihi,
                    'gosterim',      r_satir.gosterim,
                    'tiklama',       r_satir.tiklama,
                    'erisim',        r_satir.erisim,
                    'maliyet',       r_satir.maliyet,
                    'donusum',       r_satir.donusum
                ),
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

    RAISE NOTICE '[sp_kampanya_metrik_aktar] Aralık [% - %] -> Okunan: %, Yazılan: %, Reddedilen: %',
        v_bas, v_bit, v_okunan, v_yazilan, v_reddedilen;
END;
$$;


-- ------------------------------------------------------------------------------
-- 3. REKLAM GRUBU GÜNLÜK METRİK AKTARIM YORDAMI (FR-053 - FR-059, NFR-007)
-- ------------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_reklam_grubu_metrik_aktar(
    p_baslangic DATE DEFAULT NULL,
    p_bitis     DATE DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_bas           DATE := COALESCE(p_baslangic, (CURRENT_DATE - INTERVAL '1 day')::date);
    v_bit           DATE := COALESCE(p_bitis,     (CURRENT_DATE - INTERVAL '1 day')::date);
    v_calistirma_id BIGINT;
    v_okunan        BIGINT := 0;
    v_yazilan       BIGINT := 0;
    v_reddedilen    BIGINT := 0;
    v_rc            BIGINT := 0;
    r_satir         RECORD;
BEGIN
    INSERT INTO public.aktarim_calistirma (kaynak_tablo, baslangic, durum)
    VALUES ('legacy_reklam_grubu_gunluk', clock_timestamp(), 'DEVAM_EDIYOR')
    RETURNING calistirma_id INTO v_calistirma_id;

    SELECT COUNT(*)
      INTO v_okunan
      FROM public.legacy_reklam_grubu_gunluk lg
     WHERE lg.veri_tarihi BETWEEN v_bas AND v_bit;

    -- AŞAMA 1: SET-BASED TOPLU TEMİZ VERİ AKTARIMI
    INSERT INTO public.reklam_grubu_gunluk_metrik (
        reklam_grubu_id, veri_tarihi, gosterim, tiklama,
        maliyet, donusum, donusum_degeri, kaynak
    )
    SELECT
        rg.reklam_grubu_id,
        lg.veri_tarihi,
        COALESCE(lg.gosterim, 0),
        COALESCE(lg.tiklama, 0),
        ROUND(COALESCE(lg.maliyet, 0)::numeric, 2),
        COALESCE(lg.donusum, 0)::int,
        ROUND(COALESCE(lg.donusum_degeri, 0)::numeric, 2),
        'LEGACY_AKTARIM'
    FROM public.legacy_reklam_grubu_gunluk lg
    JOIN public.kampanya k
      ON k.kampanya_kodu = lg.kampanya_kodu
    JOIN public.reklam_grubu rg
      ON rg.kampanya_id = k.kampanya_id
     AND rg.platform_reklam_grubu_kodu = lg.reklam_grubu_kodu
    WHERE lg.veri_tarihi BETWEEN v_bas AND v_bit
      AND COALESCE(lg.gosterim, 0) >= 0
      AND COALESCE(lg.tiklama, 0) >= 0
      AND COALESCE(lg.maliyet, 0) >= 0
      AND COALESCE(lg.donusum, 0) >= 0
      AND COALESCE(lg.donusum_degeri, 0) >= 0
      AND COALESCE(lg.tiklama, 0) <= COALESCE(lg.gosterim, 0)
      AND lg.veri_tarihi <= CURRENT_DATE
      AND lg.veri_tarihi >= k.baslangic_tarihi
      AND (k.bitis_tarihi IS NULL OR lg.veri_tarihi <= k.bitis_tarihi)
    ON CONFLICT (reklam_grubu_id, veri_tarihi) DO UPDATE SET
        gosterim       = EXCLUDED.gosterim,
        tiklama        = EXCLUDED.tiklama,
        maliyet        = EXCLUDED.maliyet,
        donusum        = EXCLUDED.donusum,
        donusum_degeri = EXCLUDED.donusum_degeri,
        kaynak         = EXCLUDED.kaynak;

    GET DIAGNOSTICS v_rc = ROW_COUNT;
    v_yazilan := v_yazilan + v_rc;

    -- AŞAMA 2: HATALI SATIRLARI EXCEPTION İLE İZOLE ET
    FOR r_satir IN
        SELECT lg.*, rg.reklam_grubu_id AS eslesen_grup_id, k.baslangic_tarihi, k.bitis_tarihi
          FROM public.legacy_reklam_grubu_gunluk lg
          LEFT JOIN public.kampanya k ON k.kampanya_kodu = lg.kampanya_kodu
          LEFT JOIN public.reklam_grubu rg
            ON rg.kampanya_id = k.kampanya_id
           AND rg.platform_reklam_grubu_kodu = lg.reklam_grubu_kodu
         WHERE lg.veri_tarihi BETWEEN v_bas AND v_bit
           AND (
               rg.reklam_grubu_id IS NULL
               OR COALESCE(lg.gosterim, 0) < 0
               OR COALESCE(lg.tiklama, 0) < 0
               OR COALESCE(lg.maliyet, 0) < 0
               OR COALESCE(lg.donusum, 0) < 0
               OR COALESCE(lg.donusum_degeri, 0) < 0
               OR COALESCE(lg.tiklama, 0) > COALESCE(lg.gosterim, 0)
               OR lg.veri_tarihi > CURRENT_DATE
               OR lg.veri_tarihi < k.baslangic_tarihi
               OR (k.bitis_tarihi IS NOT NULL AND lg.veri_tarihi > k.bitis_tarihi)
           )
    LOOP
        BEGIN
            IF r_satir.eslesen_grup_id IS NULL THEN
                RAISE EXCEPTION USING
                    ERRCODE = '23503',
                    MESSAGE = format(
                        'Tanımsız reklam_grubu_kodu veya kampanya_kodu (FK ihlali): "%s" / "%s".',
                        trim(r_satir.reklam_grubu_kodu), trim(r_satir.kampanya_kodu)
                    );
            END IF;

            INSERT INTO public.reklam_grubu_gunluk_metrik (
                reklam_grubu_id, veri_tarihi, gosterim, tiklama,
                maliyet, donusum, donusum_degeri, kaynak
            ) VALUES (
                r_satir.eslesen_grup_id,
                r_satir.veri_tarihi,
                COALESCE(r_satir.gosterim, 0),
                COALESCE(r_satir.tiklama, 0),
                ROUND(COALESCE(r_satir.maliyet, 0)::numeric, 2),
                COALESCE(r_satir.donusum, 0)::int,
                ROUND(COALESCE(r_satir.donusum_degeri, 0)::numeric, 2),
                'LEGACY_AKTARIM'
            );
            v_yazilan := v_yazilan + 1;

        EXCEPTION WHEN OTHERS THEN
            v_reddedilen := v_reddedilen + 1;
            INSERT INTO public.aktarim_hatasi (
                calistirma_id, kaynak_satir, hata_kodu, mesaj, zaman
            ) VALUES (
                v_calistirma_id,
                jsonb_build_object(
                    'reklam_grubu_kodu', trim(r_satir.reklam_grubu_kodu),
                    'kampanya_kodu',     trim(r_satir.kampanya_kodu),
                    'veri_tarihi',       r_satir.veri_tarihi,
                    'gosterim',          r_satir.gosterim,
                    'tiklama',           r_satir.tiklama,
                    'maliyet',           r_satir.maliyet
                ),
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

    RAISE NOTICE '[sp_reklam_grubu_metrik_aktar] Aralık [% - %] -> Okunan: %, Yazılan: %, Reddedilen: %',
        v_bas, v_bit, v_okunan, v_yazilan, v_reddedilen;
END;
$$;


-- ------------------------------------------------------------------------------
-- 4. KAMPANYA GÜNLÜK SKOR VE 1NF ÇEKİRDEK KODU AKTARIM YORDAMI (FR-043, FR-053, FR-092)
--    - legacy_skor_gunluk.tarih (VARCHAR) -> DATE dönüşümü yapar
--    - marka_adi ve kampanya_metni tekrarlarını atar (2NF/3NF)
--    - virgülle ayrılmış cekirdek_kodlari sütununu SKOR_CEKIRDEK_KODU tablosuna
--      satır satır ayrıştırır (1NF)
--    - Tanımsız kampanya kodlarını (Tip 3) EXCEPTION ile AKTARIM_HATASI'na yazar.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_kampanya_skor_aktar(
    p_baslangic DATE DEFAULT NULL,
    p_bitis     DATE DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_bas           DATE := COALESCE(p_baslangic, (CURRENT_DATE - INTERVAL '1 day')::date);
    v_bit           DATE := COALESCE(p_bitis,     (CURRENT_DATE - INTERVAL '1 day')::date);
    v_calistirma_id BIGINT;
    v_okunan        BIGINT := 0;
    v_yazilan       BIGINT := 0;
    v_reddedilen    BIGINT := 0;
    v_rc            BIGINT := 0;
    v_kod_sayisi    BIGINT := 0;
    r_satir         RECORD;
BEGIN
    INSERT INTO public.aktarim_calistirma (kaynak_tablo, baslangic, durum)
    VALUES ('legacy_skor_gunluk', clock_timestamp(), 'DEVAM_EDIYOR')
    RETURNING calistirma_id INTO v_calistirma_id;

    SELECT COUNT(*)
      INTO v_okunan
      FROM public.legacy_skor_gunluk ls
     WHERE ls.tarih ~ '^\d{4}-\d{2}-\d{2}$'
       AND ls.tarih::date BETWEEN v_bas AND v_bit;

    -- AŞAMA 1: SET-BASED TOPLU SKOR AKTARIMI
    INSERT INTO public.kampanya_gunluk_skor (
        kampanya_id, veri_tarihi, farkindalik_skoru, degerlendirme_skoru,
        donusum_skoru, medya_skoru, kreatif_skoru, etkinlik_skoru
    )
    SELECT
        k.kampanya_id,
        ls.tarih::date,
        COALESCE(ls.farkindalik_skoru, 0)::smallint,
        COALESCE(ls.degerlendirme_skoru, 0)::smallint,
        COALESCE(ls.donusum_skoru, 0)::smallint,
        COALESCE(ls.medya_skoru, 0)::smallint,
        COALESCE(ls.kreatif_skoru, 0)::smallint,
        COALESCE(ls.etkinlik_skoru, 0)::smallint
    FROM public.legacy_skor_gunluk ls
    JOIN public.kampanya k ON k.kampanya_kodu = ls.kampanya_kodu::char(64)
    WHERE ls.tarih ~ '^\d{4}-\d{2}-\d{2}$'
      AND ls.tarih::date BETWEEN v_bas AND v_bit
      AND COALESCE(ls.farkindalik_skoru, 0) BETWEEN 0 AND 100
      AND COALESCE(ls.degerlendirme_skoru, 0) BETWEEN 0 AND 100
      AND COALESCE(ls.donusum_skoru, 0) BETWEEN 0 AND 100
      AND COALESCE(ls.medya_skoru, 0) BETWEEN 0 AND 100
      AND COALESCE(ls.kreatif_skoru, 0) BETWEEN 0 AND 100
      AND COALESCE(ls.etkinlik_skoru, 0) BETWEEN 0 AND 100
    ON CONFLICT (kampanya_id, veri_tarihi) DO UPDATE SET
        farkindalik_skoru   = EXCLUDED.farkindalik_skoru,
        degerlendirme_skoru = EXCLUDED.degerlendirme_skoru,
        donusum_skoru       = EXCLUDED.donusum_skoru,
        medya_skoru         = EXCLUDED.medya_skoru,
        kreatif_skoru       = EXCLUDED.kreatif_skoru,
        etkinlik_skoru      = EXCLUDED.etkinlik_skoru;

    GET DIAGNOSTICS v_rc = ROW_COUNT;
    v_yazilan := v_yazilan + v_rc;

    -- 1NF Ayrıştırma: virgülle ayrılmış cekirdek_kodlari -> SKOR_CEKIRDEK_KODU
    INSERT INTO public.skor_cekirdek_kodu (kampanya_id, veri_tarihi, cekirdek_kodu)
    SELECT DISTINCT
        k.kampanya_id,
        ls.tarih::date,
        LEFT(trim(kod), 50)
    FROM public.legacy_skor_gunluk ls
    JOIN public.kampanya k ON k.kampanya_kodu = ls.kampanya_kodu::char(64)
    CROSS JOIN LATERAL unnest(string_to_array(COALESCE(ls.cekirdek_kodlari, ''), ',')) AS kod
    WHERE ls.tarih ~ '^\d{4}-\d{2}-\d{2}$'
      AND ls.tarih::date BETWEEN v_bas AND v_bit
      AND trim(kod) <> ''
    ON CONFLICT (kampanya_id, veri_tarihi, cekirdek_kodu) DO NOTHING;

    GET DIAGNOSTICS v_kod_sayisi = ROW_COUNT;

    -- AŞAMA 2: HATALI / TANIMSIZ SKOR SATIRLARINI EXCEPTION İLE İZOLE ET
    FOR r_satir IN
        SELECT ls.*, k.kampanya_id AS eslesen_kampanya_id
          FROM public.legacy_skor_gunluk ls
          LEFT JOIN public.kampanya k ON k.kampanya_kodu = ls.kampanya_kodu::char(64)
         WHERE (NOT (ls.tarih ~ '^\d{4}-\d{2}-\d{2}$'))
            OR (
                ls.tarih::date BETWEEN v_bas AND v_bit
                AND (
                    k.kampanya_id IS NULL
                    OR COALESCE(ls.farkindalik_skoru, 0) NOT BETWEEN 0 AND 100
                    OR COALESCE(ls.degerlendirme_skoru, 0) NOT BETWEEN 0 AND 100
                    OR COALESCE(ls.donusum_skoru, 0) NOT BETWEEN 0 AND 100
                    OR COALESCE(ls.medya_skoru, 0) NOT BETWEEN 0 AND 100
                    OR COALESCE(ls.kreatif_skoru, 0) NOT BETWEEN 0 AND 100
                    OR COALESCE(ls.etkinlik_skoru, 0) NOT BETWEEN 0 AND 100
                )
            )
    LOOP
        BEGIN
            IF NOT (r_satir.tarih ~ '^\d{4}-\d{2}-\d{2}$') THEN
                RAISE EXCEPTION USING
                    ERRCODE = '22007',
                    MESSAGE = format('Geçersiz tarih formatı: "%s"', r_satir.tarih);
            END IF;

            IF r_satir.eslesen_kampanya_id IS NULL THEN
                RAISE EXCEPTION USING
                    ERRCODE = '23503',
                    MESSAGE = format(
                        'Tanımsız kampanya_kodu (skor FK ihlali): "%s" kampanya tablosunda bulunamadı.',
                        trim(r_satir.kampanya_kodu)
                    );
            END IF;

            INSERT INTO public.kampanya_gunluk_skor (
                kampanya_id, veri_tarihi, farkindalik_skoru, degerlendirme_skoru,
                donusum_skoru, medya_skoru, kreatif_skoru, etkinlik_skoru
            ) VALUES (
                r_satir.eslesen_kampanya_id, r_satir.tarih::date,
                r_satir.farkindalik_skoru::smallint, r_satir.degerlendirme_skoru::smallint,
                r_satir.donusum_skoru::smallint, r_satir.medya_skoru::smallint,
                r_satir.kreatif_skoru::smallint, r_satir.etkinlik_skoru::smallint
            );
            v_yazilan := v_yazilan + 1;

        EXCEPTION WHEN OTHERS THEN
            v_reddedilen := v_reddedilen + 1;
            INSERT INTO public.aktarim_hatasi (
                calistirma_id, kaynak_satir, hata_kodu, mesaj, zaman
            ) VALUES (
                v_calistirma_id,
                jsonb_build_object(
                    'kampanya_kodu',    trim(r_satir.kampanya_kodu),
                    'tarih',            r_satir.tarih,
                    'marka_kodu',       r_satir.marka_kodu,
                    'cekirdek_kodlari', r_satir.cekirdek_kodlari
                ),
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

    RAISE NOTICE '[sp_kampanya_skor_aktar] Aralık [% - %] -> Okunan: %, Yazılan: %, Reddedilen: %, 1NF Kod: %',
        v_bas, v_bit, v_okunan, v_yazilan, v_reddedilen, v_kod_sayisi;
END;
$$;


-- ------------------------------------------------------------------------------
-- 5. ANA ORKESTRATÖR SAKLI YORDAM (FR-052, FR-053, FR-076)
--    Tüm legacy_* tablolarını sırayla yeni 3NF şemaya aktarır ve sonunda
--    mv_marka_platform_aylik Materialized View görünümünü otomatik tazeler.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_tum_verileri_aktar(
    p_baslangic DATE DEFAULT '2020-01-01',
    p_bitis     DATE DEFAULT CURRENT_DATE
)
LANGUAGE plpgsql
AS $$
BEGIN
    CALL public.sp_tanim_verisi_aktar();
    COMMIT;

    CALL public.sp_kampanya_metrik_aktar(p_baslangic, p_bitis);
    COMMIT;

    CALL public.sp_reklam_grubu_metrik_aktar(p_baslangic, p_bitis);
    COMMIT;

    CALL public.sp_kampanya_skor_aktar(p_baslangic, p_bitis);
    COMMIT;

    -- FR-076: Veri aktarımı sonrası Materialized View otomatik tazeleme
    REFRESH MATERIALIZED VIEW public.mv_marka_platform_aylik;
    COMMIT;

    RAISE NOTICE '[sp_tum_verileri_aktar] Tüm ETL adımları ve Materialized View yenilemesi başarıyla tamamlandı.';
END;
$$;

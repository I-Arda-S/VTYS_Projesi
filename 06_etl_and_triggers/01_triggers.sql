-- ==============================================================================
-- T.C. ESKİŞEHİR OSMANGAZİ ÜNİVERSİTESİ - BİLGİSAYAR MÜHENDİSLİĞİ BÖLÜMÜ
-- VTYS A - GRUP 10 | ADIN.AI Reklam Kampanya Verileri Yeniden Tasarımı
--
-- Dosya : 06_etl_and_triggers/01_triggers.sql
-- Kapsam: FR-063, FR-064, FR-065, FR-066, FR-067, FR-068
-- Açıklama:
--   1) Metrik tarihi yayın aralığı doğrulama tetikleyicisi (BEFORE INSERT/UPDATE)
--   2) Bütçe aşımı otomatik bildirim kuyruğu tetikleyicisi (AFTER INSERT/UPDATE)
--   3) Tanım tabloları JSONB denetim günlüğü tetikleyicisi (AFTER INSERT/UPDATE/DELETE)
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. YAYIN ARALIĞI DOĞRULAMA TETİKLEYİCİSİ (FR-063, FR-064, FR-067, FR-068)
--    Metrik tarihi, bağlı kampanyanın [baslangic_tarihi, bitis_tarihi] aralığı
--    dışındaysa işlemi anlaşılır hata kodu ('P0001') ve mesajla reddeder.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_trg_metrik_tarih_kontrol()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_kampanya_id  BIGINT;
    v_baslangic    DATE;
    v_bitis        DATE;
    v_kampanya_kod CHAR(64);
BEGIN
    -- FR-067: Sonsuz döngü koruması
    IF pg_trigger_depth() > 1 THEN
        RETURN NEW;
    END IF;

    -- Partitioned tablolarda TG_TABLE_NAME alt bölüm adını (ör. p_kampanya_metrik_2026_12)
    -- döndürebildiğinden kaynak tablo türü TG_ARGV[0] ile güvenli biçimde belirlenir.
    IF TG_ARGV[0] = 'KAMPANYA' THEN
        v_kampanya_id := NEW.kampanya_id;
    ELSIF TG_ARGV[0] = 'GRUP' THEN
        SELECT rg.kampanya_id
          INTO v_kampanya_id
          FROM public.reklam_grubu rg
         WHERE rg.reklam_grubu_id = NEW.reklam_grubu_id;
    END IF;

    SELECT k.baslangic_tarihi, k.bitis_tarihi, k.kampanya_kodu
      INTO v_baslangic, v_bitis, v_kampanya_kod
      FROM public.kampanya k
     WHERE k.kampanya_id = v_kampanya_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION USING
            ERRCODE = '23503',
            MESSAGE = format('İlgili kampanya bulunamadı (kampanya_id=%s).', v_kampanya_id);
    END IF;

    IF NEW.veri_tarihi < v_baslangic OR (v_bitis IS NOT NULL AND NEW.veri_tarihi > v_bitis) THEN
        RAISE EXCEPTION USING
            ERRCODE = 'P0001',
            MESSAGE = format(
                'FR-064 İhlali: Metrik tarihi (%s), %s kampanyasının yayın aralığı [%s - %s] dışındadır.',
                NEW.veri_tarihi,
                trim(v_kampanya_kod),
                v_baslangic,
                COALESCE(v_bitis::text, 'Açık')
            );
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_kmp_metrik_tarih_kontrol ON public.kampanya_gunluk_metrik;
CREATE TRIGGER trg_kmp_metrik_tarih_kontrol
    BEFORE INSERT OR UPDATE OF kampanya_id, veri_tarihi
    ON public.kampanya_gunluk_metrik
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_trg_metrik_tarih_kontrol('KAMPANYA');

DROP TRIGGER IF EXISTS trg_grp_metrik_tarih_kontrol ON public.reklam_grubu_gunluk_metrik;
CREATE TRIGGER trg_grp_metrik_tarih_kontrol
    BEFORE INSERT OR UPDATE OF reklam_grubu_id, veri_tarihi
    ON public.reklam_grubu_gunluk_metrik
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_trg_metrik_tarih_kontrol('GRUP');

-- ------------------------------------------------------------------------------
-- 2. BÜTÇE AŞIMI OTOMATİK BİLDİRİM KUYRUĞU TETİKLEYİCİSİ (FR-066, FR-067)
--    - GUNLUK/DAILY bütçeli kampanyada o günün maliyeti > butce ise,
--    - TOPLAM/LIFETIME bütçeli kampanyada kümülatif SUM(maliyet) > butce ise
--    BILDIRIM_KUYRUGU tablosuna 'BEKLIYOR' kaydı ekler (aynı gün mükerrer spam önlenir).
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_trg_butce_asimi_bildirim()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_butce            NUMERIC(14,2);
    v_butce_turu       VARCHAR(20);
    v_gerceklesen      NUMERIC(14,2);
    v_skip_bulk        TEXT;
BEGIN
    -- FR-067: Sonsuz döngü koruması
    IF pg_trigger_depth() > 1 THEN
        RETURN NEW;
    END IF;

    -- İlk toplu tarihsel veri aktarımı sırasında opsiyonel hızlandırıcı bayrak (varsayılan: aktif)
    v_skip_bulk := COALESCE(current_setting('app.skip_budget_trigger', true), 'off');
    IF v_skip_bulk = 'on' THEN
        RETURN NEW;
    END IF;

    SELECT k.butce, k.butce_turu
      INTO v_butce, v_butce_turu
      FROM public.kampanya k
     WHERE k.kampanya_id = NEW.kampanya_id;

    IF NOT FOUND OR v_butce IS NULL OR v_butce <= 0 THEN
        RETURN NEW;
    END IF;

    IF v_butce_turu IN ('GUNLUK', 'DAILY') THEN
        v_gerceklesen := NEW.maliyet;
    ELSE
        SELECT COALESCE(SUM(m.maliyet), 0.00)
          INTO v_gerceklesen
          FROM public.kampanya_gunluk_metrik m
         WHERE m.kampanya_id = NEW.kampanya_id;
    END IF;

    IF v_gerceklesen > v_butce THEN
        -- Aynı kampanya + tarih için bekleyen/gönderilen bildirim zaten varsa tekrar açma
        IF NOT EXISTS (
            SELECT 1
              FROM public.bildirim_kuyrugu b
             WHERE b.kampanya_id = NEW.kampanya_id
               AND b.veri_tarihi = NEW.veri_tarihi
        ) THEN
            INSERT INTO public.bildirim_kuyrugu (
                kampanya_id, veri_tarihi, butce, gerceklesen_maliyet, gonderim_durumu
            ) VALUES (
                NEW.kampanya_id, NEW.veri_tarihi, v_butce, v_gerceklesen, 'BEKLIYOR'
            );
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_butce_asimi_bildirim ON public.kampanya_gunluk_metrik;
CREATE TRIGGER trg_butce_asimi_bildirim
    AFTER INSERT OR UPDATE OF maliyet
    ON public.kampanya_gunluk_metrik
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_trg_butce_asimi_bildirim();

-- ------------------------------------------------------------------------------
-- 3. DENETİM GÜNLÜĞÜ (AUDIT LOG) TETİKLEYİCİSİ (FR-065, FR-049, FR-067)
--    MARKA, REKLAM_HESABI, KAMPANYA, REKLAM_GRUBU ve REKLAM tablolarındaki her
--    INSERT / UPDATE / DELETE işleminin eski ve yeni JSONB halini kaydeder.
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_trg_degisiklik_gecmisi()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_kullanici_id BIGINT;
    v_kayit_id     BIGINT;
    v_eski         JSONB;
    v_yeni         JSONB;
    v_user_setting TEXT;
    v_skip_audit   TEXT;
BEGIN
    -- FR-067: Sonsuz döngü koruması
    IF pg_trigger_depth() > 1 THEN
        RETURN COALESCE(NEW, OLD);
    END IF;

    v_skip_audit := COALESCE(current_setting('app.skip_audit_trigger', true), 'off');
    IF v_skip_audit = 'on' THEN
        RETURN COALESCE(NEW, OLD);
    END IF;

    v_user_setting := NULLIF(current_setting('app.current_user_id', true), '');
    IF v_user_setting IS NOT NULL THEN
        BEGIN
            v_kullanici_id := v_user_setting::BIGINT;
        EXCEPTION WHEN OTHERS THEN
            v_kullanici_id := NULL;
        END;
    ELSE
        v_kullanici_id := NULL;
    END IF;

    IF TG_OP = 'INSERT' THEN
        v_eski := NULL;
        v_yeni := to_jsonb(NEW);
    ELSIF TG_OP = 'UPDATE' THEN
        v_eski := to_jsonb(OLD);
        v_yeni := to_jsonb(NEW);
    ELSE
        v_eski := to_jsonb(OLD);
        v_yeni := NULL;
    END IF;

    -- Tabloya göre birincil anahtar (PK) değerini çıkar
    v_kayit_id := CASE TG_TABLE_NAME
        WHEN 'marka'         THEN COALESCE((v_yeni->>'marka_id')::BIGINT,         (v_eski->>'marka_id')::BIGINT)
        WHEN 'reklam_hesabi' THEN COALESCE((v_yeni->>'hesap_id')::BIGINT,         (v_eski->>'hesap_id')::BIGINT)
        WHEN 'kampanya'      THEN COALESCE((v_yeni->>'kampanya_id')::BIGINT,      (v_eski->>'kampanya_id')::BIGINT)
        WHEN 'reklam_grubu'  THEN COALESCE((v_yeni->>'reklam_grubu_id')::BIGINT,  (v_eski->>'reklam_grubu_id')::BIGINT)
        WHEN 'reklam'        THEN COALESCE((v_yeni->>'reklam_id')::BIGINT,        (v_eski->>'reklam_id')::BIGINT)
        ELSE 0
    END;

    INSERT INTO public.degisiklik_gecmisi (
        kullanici_id, tablo_adi, kayit_id, islem, eski_deger, yeni_deger, zaman
    ) VALUES (
        v_kullanici_id, UPPER(TG_TABLE_NAME), v_kayit_id, TG_OP, v_eski, v_yeni, CURRENT_TIMESTAMP
    );

    RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_marka ON public.marka;
CREATE TRIGGER trg_audit_marka
    AFTER INSERT OR UPDATE OR DELETE ON public.marka
    FOR EACH ROW EXECUTE FUNCTION public.fn_trg_degisiklik_gecmisi();

DROP TRIGGER IF EXISTS trg_audit_reklam_hesabi ON public.reklam_hesabi;
CREATE TRIGGER trg_audit_reklam_hesabi
    AFTER INSERT OR UPDATE OR DELETE ON public.reklam_hesabi
    FOR EACH ROW EXECUTE FUNCTION public.fn_trg_degisiklik_gecmisi();

DROP TRIGGER IF EXISTS trg_audit_kampanya ON public.kampanya;
CREATE TRIGGER trg_audit_kampanya
    AFTER INSERT OR UPDATE OR DELETE ON public.kampanya
    FOR EACH ROW EXECUTE FUNCTION public.fn_trg_degisiklik_gecmisi();

DROP TRIGGER IF EXISTS trg_audit_reklam_grubu ON public.reklam_grubu;
CREATE TRIGGER trg_audit_reklam_grubu
    AFTER INSERT OR UPDATE OR DELETE ON public.reklam_grubu
    FOR EACH ROW EXECUTE FUNCTION public.fn_trg_degisiklik_gecmisi();

DROP TRIGGER IF EXISTS trg_audit_reklam ON public.reklam;
CREATE TRIGGER trg_audit_reklam
    AFTER INSERT OR UPDATE OR DELETE ON public.reklam
    FOR EACH ROW EXECUTE FUNCTION public.fn_trg_degisiklik_gecmisi();

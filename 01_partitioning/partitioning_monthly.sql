BEGIN;
DO $$
DECLARE
    v_campaign_count BIGINT;
    v_group_count BIGINT;
BEGIN
    SELECT COUNT(*) INTO v_campaign_count FROM public.kampanya_gunluk_metrik;
    SELECT COUNT(*) INTO v_group_count FROM public.reklam_grubu_gunluk_metrik;
    IF v_campaign_count <> 0 OR v_group_count <> 0 THEN
        RAISE EXCEPTION
          'Partitioning setup stopped: metric tables are not empty (campaign %, ad-group %). Run this script before data generation.',
          v_campaign_count, v_group_count;
    END IF;
END $$;
DROP MATERIALIZED VIEW IF EXISTS public.mv_marka_platform_aylik;
DROP VIEW IF EXISTS public.v_kampanya_ozet;
ALTER TABLE public.kampanya_gunluk_metrik
    RENAME TO kampanya_gunluk_metrik_unpartitioned;
ALTER TABLE public.reklam_grubu_gunluk_metrik
    RENAME TO reklam_grubu_gunluk_metrik_unpartitioned;
CREATE TABLE public.kampanya_gunluk_metrik (
    kampanya_id BIGINT NOT NULL
        REFERENCES public.kampanya(kampanya_id) ON DELETE CASCADE,
    veri_tarihi DATE NOT NULL,
    gosterim BIGINT NOT NULL DEFAULT 0,
    tiklama BIGINT NOT NULL DEFAULT 0,
    erisim BIGINT NOT NULL DEFAULT 0,
    maliyet NUMERIC(14,2) NOT NULL DEFAULT 0.00,
    donusum INT NOT NULL DEFAULT 0,
    donusum_degeri NUMERIC(14,2) NOT NULL DEFAULT 0.00,
    kaynak VARCHAR(50) NOT NULL DEFAULT 'LEGACY_AKTARIM',
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (kampanya_id, veri_tarihi),
    CONSTRAINT chk_kmp_metrik_gosterim CHECK (gosterim >= 0),
    CONSTRAINT chk_kmp_metrik_tiklama CHECK (tiklama >= 0),
    CONSTRAINT chk_kmp_metrik_erisim CHECK (erisim >= 0),
    CONSTRAINT chk_kmp_metrik_maliyet CHECK (maliyet >= 0.00),
    CONSTRAINT chk_kmp_metrik_donusum CHECK (donusum >= 0),
    CONSTRAINT chk_kmp_metrik_donusum_degeri CHECK (donusum_degeri >= 0.00),
    CONSTRAINT chk_kmp_metrik_tiklama_gosterim CHECK (tiklama <= gosterim),
    CONSTRAINT chk_kmp_metrik_tarih CHECK (veri_tarihi <= CURRENT_DATE)
) PARTITION BY RANGE (veri_tarihi);
CREATE TABLE public.reklam_grubu_gunluk_metrik (
    reklam_grubu_id BIGINT NOT NULL
        REFERENCES public.reklam_grubu(reklam_grubu_id) ON DELETE CASCADE,
    veri_tarihi DATE NOT NULL,
    gosterim BIGINT NOT NULL DEFAULT 0,
    tiklama BIGINT NOT NULL DEFAULT 0,
    maliyet NUMERIC(14,2) NOT NULL DEFAULT 0.00,
    donusum INT NOT NULL DEFAULT 0,
    donusum_degeri NUMERIC(14,2) NOT NULL DEFAULT 0.00,
    kaynak VARCHAR(50) NOT NULL DEFAULT 'LEGACY_AKTARIM',
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (reklam_grubu_id, veri_tarihi),
    CONSTRAINT chk_grp_metrik_gosterim CHECK (gosterim >= 0),
    CONSTRAINT chk_grp_metrik_tiklama CHECK (tiklama >= 0),
    CONSTRAINT chk_grp_metrik_maliyet CHECK (maliyet >= 0.00),
    CONSTRAINT chk_grp_metrik_donusum CHECK (donusum >= 0),
    CONSTRAINT chk_grp_metrik_donusum_degeri CHECK (donusum_degeri >= 0.00),
    CONSTRAINT chk_grp_metrik_tiklama_gosterim CHECK (tiklama <= gosterim),
    CONSTRAINT chk_grp_metrik_tarih CHECK (veri_tarihi <= CURRENT_DATE)
) PARTITION BY RANGE (veri_tarihi);
DO $$
DECLARE
    v_month DATE := (date_trunc('month', CURRENT_DATE)::date - INTERVAL '24 months')::date;
    v_last  DATE := (date_trunc('month', CURRENT_DATE)::date + INTERVAL '24 months')::date;
    v_next  DATE;
    v_suffix TEXT;
BEGIN
    WHILE v_month <= v_last LOOP
        v_next := (v_month + INTERVAL '1 month')::date;
        v_suffix := to_char(v_month, 'YYYY_MM');
        EXECUTE format(
            'CREATE TABLE public.%I PARTITION OF public.kampanya_gunluk_metrik FOR VALUES FROM (%L) TO (%L)',
            'p_kampanya_metrik_' || v_suffix, v_month, v_next
        );
        EXECUTE format(
            'CREATE TABLE public.%I PARTITION OF public.reklam_grubu_gunluk_metrik FOR VALUES FROM (%L) TO (%L)',
            'p_reklam_grubu_metrik_' || v_suffix, v_month, v_next
        );
        v_month := v_next;
    END LOOP;
END $$;
CREATE TABLE public.p_kampanya_metrik_default
    PARTITION OF public.kampanya_gunluk_metrik DEFAULT;
CREATE TABLE public.p_reklam_grubu_metrik_default
    PARTITION OF public.reklam_grubu_gunluk_metrik DEFAULT;
DROP TABLE public.kampanya_gunluk_metrik_unpartitioned;
DROP TABLE public.reklam_grubu_gunluk_metrik_unpartitioned;
CREATE OR REPLACE VIEW public.v_kampanya_ozet AS
SELECT
    m.marka_id,
    m.marka_kodu,
    m.ad AS marka_adi,
    p.platform_id,
    p.ad AS platform_adi,
    rh.hesap_id,
    rh.hesap_kodu,
    rh.ad AS hesap_adi,
    rh.para_birimi,
    k.kampanya_id,
    k.kampanya_kodu,
    k.kampanya_adi,
    k.hedef,
    k.durum AS kampanya_durum,
    kgm.veri_tarihi,
    kgm.gosterim,
    kgm.tiklama,
    kgm.erisim,
    kgm.maliyet,
    kgm.donusum,
    kgm.donusum_degeri,
    ROUND((kgm.tiklama::numeric / NULLIF(kgm.gosterim, 0)::numeric) * 100, 2) AS ctr,
    ROUND((kgm.maliyet / NULLIF(kgm.tiklama, 0)::numeric), 2) AS cpc,
    ROUND((kgm.maliyet / NULLIF(kgm.donusum, 0)::numeric), 2) AS cpa,
    ROUND((kgm.donusum_degeri / NULLIF(kgm.maliyet, 0)), 2) AS roas,
    ks.farkindalik_skoru,
    ks.degerlendirme_skoru,
    ks.donusum_skoru,
    ks.medya_skoru,
    ks.kreatif_skoru,
    ks.etkinlik_skoru
FROM public.kampanya_gunluk_metrik kgm
JOIN public.kampanya k ON kgm.kampanya_id = k.kampanya_id
JOIN public.reklam_hesabi rh ON k.hesap_id = rh.hesap_id
JOIN public.platform p ON rh.platform_id = p.platform_id
JOIN public.marka m ON rh.marka_id = m.marka_id
LEFT JOIN public.kampanya_gunluk_skor ks
  ON kgm.kampanya_id = ks.kampanya_id
 AND kgm.veri_tarihi = ks.veri_tarihi;
CREATE MATERIALIZED VIEW public.mv_marka_platform_aylik AS
SELECT
    m.marka_id,
    m.ad AS marka_adi,
    p.ad AS platform_adi,
    DATE_TRUNC('month', kgm.veri_tarihi)::date AS ay,
    SUM(kgm.gosterim) AS toplam_gosterim,
    SUM(kgm.tiklama) AS toplam_tiklama,
    SUM(kgm.maliyet) AS toplam_maliyet,
    SUM(kgm.donusum) AS toplam_donusum,
    SUM(kgm.donusum_degeri) AS toplam_gelir,
    ROUND((SUM(kgm.tiklama)::numeric / NULLIF(SUM(kgm.gosterim), 0)::numeric) * 100, 2) AS ortalama_ctr,
    ROUND((SUM(kgm.maliyet) / NULLIF(SUM(kgm.tiklama), 0)::numeric), 2) AS ortalama_cpc,
    COUNT(DISTINCT k.kampanya_id) AS aktif_kampanya_sayisi
FROM public.kampanya_gunluk_metrik kgm
JOIN public.kampanya k ON kgm.kampanya_id = k.kampanya_id
JOIN public.reklam_hesabi rh ON k.hesap_id = rh.hesap_id
JOIN public.platform p ON rh.platform_id = p.platform_id
JOIN public.marka m ON rh.marka_id = m.marka_id
GROUP BY m.marka_id, m.ad, p.ad, DATE_TRUNC('month', kgm.veri_tarihi);
COMMIT;

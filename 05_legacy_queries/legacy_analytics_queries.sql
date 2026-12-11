-- Five benchmark-equivalent analytical queries for the original legacy schema.
-- Table and column names are based on the project's schema.sql.
-- Run each query separately with EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT).
-- Date windows use MAX(veri_tarihi) so the queries work when synthetic data
-- ends before CURRENT_DATE.

-- LQ1. KPI SUMMARY (same 9-calendar-day window as the new-schema KPI query)
WITH params AS (
    SELECT (CURRENT_DATE - 9)::date AS date_from,
           (CURRENT_DATE - 1)::date AS date_to
)
SELECT
    COUNT(DISTINCT g.kampanya_kodu) AS kampanya_sayisi,
    COALESCE(SUM(g.maliyet), 0) AS toplam_harcama,
    COALESCE(SUM(g.gosterim), 0) AS toplam_gosterim,
    COALESCE(SUM(g.tiklama), 0) AS toplam_tiklama,
    COALESCE(SUM(g.donusum), 0) AS toplam_donusum,
    ROUND(100.0 * SUM(g.tiklama)::numeric / NULLIF(SUM(g.gosterim), 0), 2) AS ctr,
    ROUND(SUM(g.maliyet)::numeric / NULLIF(SUM(g.tiklama), 0), 2) AS cpc,
    ROUND(SUM(g.maliyet)::numeric / NULLIF(SUM(g.donusum), 0), 2) AS cpa
FROM params p
JOIN public.legacy_kampanya_gunluk g
  ON g.veri_tarihi BETWEEN p.date_from AND p.date_to;

-- LQ2. 7-DAY MOVING SUM / CTR (same rolling-sum logic as the new-schema query)
WITH daily AS (
    SELECT
        g.kampanya_kodu,
        b.kampanya_adi,
        g.veri_tarihi,
        SUM(g.maliyet) AS gunluk_harcama,
        SUM(g.tiklama) AS gunluk_tiklama,
        SUM(g.gosterim) AS gunluk_gosterim
    FROM public.legacy_kampanya_gunluk g
    JOIN public.legacy_kampanya_bilgi b
      ON b.kampanya_kodu = g.kampanya_kodu
    WHERE g.veri_tarihi BETWEEN (CURRENT_DATE - 16)::date AND (CURRENT_DATE - 1)::date
    GROUP BY g.kampanya_kodu, b.kampanya_adi, g.veri_tarihi
),
rolling AS (
    SELECT
        kampanya_kodu,
        kampanya_adi,
        veri_tarihi,
        SUM(gunluk_harcama) OVER (
            PARTITION BY kampanya_kodu ORDER BY veri_tarihi
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS hareketli_7_gun_harcama,
        ROUND((
            100.0 * SUM(gunluk_tiklama) OVER (
                PARTITION BY kampanya_kodu ORDER BY veri_tarihi
                ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
            ) / NULLIF(
                SUM(gunluk_gosterim) OVER (
                    PARTITION BY kampanya_kodu ORDER BY veri_tarihi
                    ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
                ), 0
            )
        )::numeric, 2) AS hareketli_7_gun_ctr
    FROM daily
)
SELECT r.*
FROM rolling r
WHERE r.veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
ORDER BY r.kampanya_kodu, r.veri_tarihi;

-- LQ3. DoD / WoW
WITH date_anchor AS (
    SELECT MAX(veri_tarihi) AS date_to
    FROM public.legacy_kampanya_gunluk
),
daily AS (
    SELECT
        g.kampanya_kodu,
        g.veri_tarihi,
        SUM(g.maliyet) AS harcama,
        SUM(g.gosterim) AS gosterim,
        SUM(g.tiklama) AS tiklama,
        SUM(g.donusum) AS donusum
    FROM date_anchor a
    JOIN public.legacy_kampanya_gunluk g
      ON g.veri_tarihi IN (
          a.date_to,
          (a.date_to - 1)::date,
          (a.date_to - 7)::date
      )
    GROUP BY g.kampanya_kodu, g.veri_tarihi
),
anchor_day AS (
    SELECT d.*
    FROM daily d
    CROSS JOIN date_anchor a
    WHERE d.veri_tarihi = a.date_to
)
SELECT
    t.kampanya_kodu,
    t.harcama AS bugun_harcama,
    y.harcama AS dun_harcama,
    w.harcama AS gecen_hafta_harcama,
    ROUND((100.0 * (t.harcama - y.harcama) / NULLIF(y.harcama, 0))::numeric, 2) AS harcama_dod_yuzde,
    ROUND((100.0 * (t.harcama - w.harcama) / NULLIF(w.harcama, 0))::numeric, 2) AS harcama_wow_yuzde,
    t.tiklama AS bugun_tiklama,
    y.tiklama AS dun_tiklama,
    w.tiklama AS gecen_hafta_tiklama
FROM anchor_day t
CROSS JOIN date_anchor a
LEFT JOIN daily y
  ON y.kampanya_kodu = t.kampanya_kodu
 AND y.veri_tarihi = (a.date_to - 1)::date
LEFT JOIN daily w
  ON w.kampanya_kodu = t.kampanya_kodu
 AND w.veri_tarihi = (a.date_to - 7)::date
ORDER BY t.harcama DESC;

-- LQ4. TOP 5 CAMPAIGNS PER BRAND (brand code is the legacy grouping key)
WITH campaign_spend AS (
    SELECT
        b.marka_kodu,
        b.kaynak_platform AS platform_adi,
        b.kampanya_kodu,
        b.kampanya_adi,
        SUM(g.maliyet) AS toplam_harcama,
        SUM(g.gosterim) AS toplam_gosterim,
        SUM(g.tiklama) AS toplam_tiklama
    FROM public.legacy_kampanya_gunluk g
    JOIN public.legacy_kampanya_bilgi b
      ON b.kampanya_kodu = g.kampanya_kodu
    WHERE g.veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
    GROUP BY
        b.marka_kodu, b.kaynak_platform,
        b.kampanya_kodu, b.kampanya_adi
),
ranked AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY marka_kodu
            ORDER BY toplam_harcama DESC, kampanya_kodu
        ) AS marka_sira
    FROM campaign_spend
)
SELECT *
FROM ranked
WHERE marka_sira <= 5
ORDER BY marka_kodu, marka_sira;

-- LQ5. HIERARCHICAL DRILL-DOWN (brand > account > campaign > ad group; same 9-day window)
WITH base AS (
    SELECT
        b.marka_kodu,
        b.hesap_kodu,
        b.kampanya_kodu,
        b.kampanya_adi,
        g.reklam_grubu_kodu,
        g.reklam_grubu_adi,
        COALESCE(g.gosterim, 0) AS gosterim,
        COALESCE(g.tiklama, 0) AS tiklama,
        COALESCE(g.maliyet, 0) AS maliyet,
        COALESCE(g.donusum, 0) AS donusum
    FROM public.legacy_reklam_grubu_gunluk g
    JOIN public.legacy_kampanya_bilgi b
      ON b.kampanya_kodu = g.kampanya_kodu
    WHERE g.veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
)
SELECT
    marka_kodu,
    CASE WHEN GROUPING(hesap_kodu) = 1 THEN NULL ELSE hesap_kodu END AS hesap_kodu,
    CASE WHEN GROUPING(kampanya_kodu) = 1 THEN NULL ELSE kampanya_kodu END AS kampanya_kodu,
    CASE
        WHEN GROUPING(kampanya_kodu) = 1 THEN NULL
        ELSE MAX(kampanya_adi)
    END AS kampanya_adi,
    CASE WHEN GROUPING(reklam_grubu_kodu) = 1 THEN NULL ELSE reklam_grubu_kodu END AS reklam_grubu_kodu,
    CASE
        WHEN GROUPING(reklam_grubu_kodu) = 1 THEN NULL
        ELSE MAX(reklam_grubu_adi)
    END AS reklam_grubu_adi,
    CASE
        WHEN GROUPING(hesap_kodu) = 1 THEN 'MARKA'
        WHEN GROUPING(kampanya_kodu) = 1 THEN 'HESAP'
        WHEN GROUPING(reklam_grubu_kodu) = 1 THEN 'KAMPANYA'
        ELSE 'REKLAM_GRUBU'
    END AS hiyerarsi_seviyesi,
    SUM(gosterim) AS toplam_gosterim,
    SUM(tiklama) AS toplam_tiklama,
    SUM(maliyet) AS toplam_maliyet,
    SUM(donusum) AS toplam_donusum
FROM base
GROUP BY GROUPING SETS (
    (marka_kodu),
    (marka_kodu, hesap_kodu),
    (marka_kodu, hesap_kodu, kampanya_kodu),
    (marka_kodu, hesap_kodu, kampanya_kodu, reklam_grubu_kodu)
)
ORDER BY marka_kodu, hesap_kodu NULLS FIRST,
         kampanya_adi NULLS FIRST, reklam_grubu_adi NULLS FIRST;

WITH params AS (
    SELECT (CURRENT_DATE - 9)::date AS date_from,
           (CURRENT_DATE - 1)::date AS date_to,
           NULL::BIGINT AS p_marka_id,
           NULL::SMALLINT AS p_platform_id
)
SELECT
    COUNT(DISTINCT v.kampanya_id) AS kampanya_sayisi,
    COALESCE(SUM(v.maliyet), 0) AS toplam_harcama,
    COALESCE(SUM(v.gosterim), 0) AS toplam_gosterim,
    COALESCE(SUM(v.tiklama), 0) AS toplam_tiklama,
    COALESCE(SUM(v.donusum), 0) AS toplam_donusum,
    ROUND(100.0 * SUM(v.tiklama)::numeric / NULLIF(SUM(v.gosterim), 0), 2) AS ctr,
    ROUND(SUM(v.maliyet) / NULLIF(SUM(v.tiklama), 0), 2) AS cpc,
    ROUND(SUM(v.maliyet) / NULLIF(SUM(v.donusum), 0), 2) AS cpa
FROM public.v_kampanya_ozet v
CROSS JOIN params p
WHERE v.veri_tarihi BETWEEN p.date_from AND p.date_to
  AND (p.p_marka_id IS NULL OR v.marka_id = p.p_marka_id)
  AND (p.p_platform_id IS NULL OR v.platform_id = p.p_platform_id);
WITH daily AS (
    SELECT
        k.kampanya_id,
        k.kampanya_adi,
        m.veri_tarihi,
        SUM(m.maliyet) AS gunluk_harcama,
        SUM(m.tiklama) AS gunluk_tiklama,
        SUM(m.gosterim) AS gunluk_gosterim
    FROM public.kampanya k
    JOIN public.kampanya_gunluk_metrik m
      ON m.kampanya_id = k.kampanya_id
    WHERE m.veri_tarihi BETWEEN (CURRENT_DATE - 16)::date AND (CURRENT_DATE - 1)::date
    GROUP BY k.kampanya_id, k.kampanya_adi, m.veri_tarihi
),
rolling AS (
    SELECT
        kampanya_id,
        kampanya_adi,
        veri_tarihi,
        SUM(gunluk_harcama) OVER (
            PARTITION BY kampanya_id ORDER BY veri_tarihi
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS hareketli_7_gun_harcama,
        ROUND(
            100.0 * SUM(gunluk_tiklama) OVER (
                PARTITION BY kampanya_id ORDER BY veri_tarihi
                ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
            ) / NULLIF(
                SUM(gunluk_gosterim) OVER (
                    PARTITION BY kampanya_id ORDER BY veri_tarihi
                    ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
                ), 0
            ), 2
        ) AS hareketli_7_gun_ctr
    FROM daily
)
SELECT *
FROM rolling
WHERE veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
ORDER BY kampanya_id, veri_tarihi;
WITH date_anchor AS (
    SELECT MAX(veri_tarihi) AS date_to
    FROM public.kampanya_gunluk_metrik
),
daily AS (
    SELECT
        kampanya_id,
        veri_tarihi,
        SUM(maliyet) AS harcama,
        SUM(gosterim) AS gosterim,
        SUM(tiklama) AS tiklama,
        SUM(donusum) AS donusum
    FROM public.kampanya_gunluk_metrik
    CROSS JOIN date_anchor
    WHERE veri_tarihi IN (
        date_anchor.date_to,
        (date_anchor.date_to - 1)::date,
        (date_anchor.date_to - 7)::date
    )
    GROUP BY kampanya_id, veri_tarihi
),
anchor_day AS (
    SELECT d.*
    FROM daily d
    CROSS JOIN date_anchor a
    WHERE d.veri_tarihi = a.date_to
)
SELECT
    t.kampanya_id,
    t.harcama AS bugun_harcama,
    y.harcama AS dun_harcama,
    w.harcama AS gecen_hafta_harcama,
    ROUND(100.0 * (t.harcama - y.harcama) / NULLIF(y.harcama, 0), 2) AS harcama_dod_yuzde,
    ROUND(100.0 * (t.harcama - w.harcama) / NULLIF(w.harcama, 0), 2) AS harcama_wow_yuzde,
    t.tiklama AS bugun_tiklama,
    y.tiklama AS dun_tiklama,
    w.tiklama AS gecen_hafta_tiklama
FROM anchor_day t
CROSS JOIN date_anchor a
LEFT JOIN daily y
  ON y.kampanya_id = t.kampanya_id
 AND y.veri_tarihi = (a.date_to - 1)::date
LEFT JOIN daily w
  ON w.kampanya_id = t.kampanya_id
 AND w.veri_tarihi = (a.date_to - 7)::date
ORDER BY t.harcama DESC;
WITH campaign_spend AS (
    SELECT
        m.marka_id,
        m.ad AS marka_adi,
        p.ad AS platform_adi,
        k.kampanya_id,
        k.kampanya_adi,
        SUM(g.maliyet) AS toplam_harcama,
        SUM(g.gosterim) AS toplam_gosterim,
        SUM(g.tiklama) AS toplam_tiklama
    FROM public.marka m
    JOIN public.reklam_hesabi h ON h.marka_id = m.marka_id
    JOIN public.platform p ON p.platform_id = h.platform_id
    JOIN public.kampanya k ON k.hesap_id = h.hesap_id
    JOIN public.kampanya_gunluk_metrik g ON g.kampanya_id = k.kampanya_id
    WHERE g.veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
    GROUP BY m.marka_id, m.ad, p.ad, k.kampanya_id, k.kampanya_adi
),
ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY marka_id ORDER BY toplam_harcama DESC, kampanya_id
           ) AS marka_sira
    FROM campaign_spend
)
SELECT *
FROM ranked
WHERE marka_sira <= 5
ORDER BY marka_adi, marka_sira;
-- Metrikler, ad sütunlarıyla birleştirilmeden önce reklam grubu bazında toplanır;
-- böylece geniş satırların diske taşan sıralaması önlenir. İlk dal tüm markalar,
-- ikinci dal tek marka filtresi içindir; p_marka_id'ye göre yalnızca biri satır üretir.
WITH params AS (SELECT NULL::BIGINT AS p_marka_id),
grup_toplam AS (
    SELECT
        reklam_grubu_id,
        SUM(gosterim) AS gosterim,
        SUM(tiklama) AS tiklama,
        SUM(maliyet) AS maliyet,
        SUM(donusum) AS donusum
    FROM public.reklam_grubu_gunluk_metrik
    WHERE veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
      AND (SELECT p_marka_id FROM params) IS NULL
    GROUP BY reklam_grubu_id
    UNION ALL
    SELECT
        reklam_grubu_id,
        SUM(gosterim) AS gosterim,
        SUM(tiklama) AS tiklama,
        SUM(maliyet) AS maliyet,
        SUM(donusum) AS donusum
    FROM public.reklam_grubu_gunluk_metrik
    WHERE veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
      AND reklam_grubu_id = ANY (ARRAY(
          SELECT rg.reklam_grubu_id
          FROM public.reklam_hesabi h
          JOIN public.kampanya k ON k.hesap_id = h.hesap_id
          JOIN public.reklam_grubu rg ON rg.kampanya_id = k.kampanya_id
          WHERE h.marka_id = (SELECT p_marka_id FROM params)
      ))
    GROUP BY reklam_grubu_id
),
base AS (
    SELECT
        m.marka_id,
        m.ad AS marka_adi,
        h.hesap_id,
        h.ad AS hesap_adi,
        k.kampanya_id,
        k.kampanya_adi,
        rg.reklam_grubu_id,
        rg.ad AS reklam_grubu_adi,
        COALESCE(g.gosterim, 0) AS gosterim,
        COALESCE(g.tiklama, 0) AS tiklama,
        COALESCE(g.maliyet, 0) AS maliyet,
        COALESCE(g.donusum, 0) AS donusum
    FROM public.marka m
    JOIN public.reklam_hesabi h ON h.marka_id = m.marka_id
    JOIN public.kampanya k ON k.hesap_id = h.hesap_id
    JOIN public.reklam_grubu rg ON rg.kampanya_id = k.kampanya_id
    LEFT JOIN grup_toplam g ON g.reklam_grubu_id = rg.reklam_grubu_id
    WHERE (SELECT p_marka_id FROM params) IS NULL
       OR m.marka_id = (SELECT p_marka_id FROM params)
)
SELECT
    marka_id,
    marka_adi,
    CASE WHEN GROUPING(hesap_id) = 1 THEN NULL ELSE hesap_id END AS hesap_id,
    CASE WHEN GROUPING(hesap_id) = 1 THEN NULL ELSE MAX(hesap_adi) END AS hesap_adi,
    CASE WHEN GROUPING(kampanya_id) = 1 THEN NULL ELSE kampanya_id END AS kampanya_id,
    CASE WHEN GROUPING(kampanya_id) = 1 THEN NULL ELSE MAX(kampanya_adi) END AS kampanya_adi,
    CASE WHEN GROUPING(reklam_grubu_id) = 1 THEN NULL ELSE reklam_grubu_id END AS reklam_grubu_id,
    CASE WHEN GROUPING(reklam_grubu_id) = 1 THEN NULL ELSE MAX(reklam_grubu_adi) END AS reklam_grubu_adi,
    CASE
        WHEN GROUPING(hesap_id) = 1 THEN 'MARKA'
        WHEN GROUPING(kampanya_id) = 1 THEN 'HESAP'
        WHEN GROUPING(reklam_grubu_id) = 1 THEN 'KAMPANYA'
        ELSE 'REKLAM_GRUBU'
    END AS hiyerarsi_seviyesi,
    SUM(gosterim) AS toplam_gosterim,
    SUM(tiklama) AS toplam_tiklama,
    SUM(maliyet) AS toplam_maliyet,
    SUM(donusum)::BIGINT AS toplam_donusum
FROM base
GROUP BY GROUPING SETS (
    (marka_id, marka_adi),
    (marka_id, marka_adi, hesap_id, hesap_adi),
    (marka_id, marka_adi, hesap_id, hesap_adi, kampanya_id, kampanya_adi),
    (marka_id, marka_adi, hesap_id, hesap_adi, kampanya_id, kampanya_adi,
     reklam_grubu_id, reklam_grubu_adi)
)
ORDER BY marka_adi, hesap_adi NULLS FIRST, kampanya_adi NULLS FIRST,
         reklam_grubu_adi NULLS FIRST;
WITH campaign_daily AS (
    SELECT kampanya_id, veri_tarihi,
           SUM(gosterim) AS gosterim,
           SUM(tiklama) AS tiklama,
           SUM(maliyet) AS maliyet,
           SUM(donusum) AS donusum
    FROM public.kampanya_gunluk_metrik
    WHERE veri_tarihi BETWEEN (CURRENT_DATE - 9)::date AND (CURRENT_DATE - 1)::date
    GROUP BY kampanya_id, veri_tarihi
),
group_daily AS (
    SELECT rg.kampanya_id, gm.veri_tarihi,
           SUM(gm.gosterim) AS gosterim,
           SUM(gm.tiklama) AS tiklama,
           SUM(gm.maliyet) AS maliyet,
           SUM(gm.donusum) AS donusum
    FROM public.reklam_grubu_gunluk_metrik gm
    JOIN public.reklam_grubu rg
      ON rg.reklam_grubu_id = gm.reklam_grubu_id
    WHERE gm.veri_tarihi BETWEEN (CURRENT_DATE - 8)::date AND CURRENT_DATE
    GROUP BY rg.kampanya_id, gm.veri_tarihi
)
SELECT
    c.kampanya_id,
    c.veri_tarihi,
    c.gosterim AS kampanya_gosterim,
    COALESCE(g.gosterim, 0) AS grup_gosterim,
    c.tiklama AS kampanya_tiklama,
    COALESCE(g.tiklama, 0) AS grup_tiklama,
    c.maliyet AS kampanya_maliyet,
    COALESCE(g.maliyet, 0) AS grup_maliyet,
    c.donusum AS kampanya_donusum,
    COALESCE(g.donusum, 0) AS grup_donusum
FROM campaign_daily c
LEFT JOIN group_daily g
  ON g.kampanya_id = c.kampanya_id
 AND g.veri_tarihi = c.veri_tarihi
WHERE c.gosterim <> COALESCE(g.gosterim, 0)
   OR c.tiklama <> COALESCE(g.tiklama, 0)
   OR c.maliyet <> COALESCE(g.maliyet, 0)
   OR c.donusum <> COALESCE(g.donusum, 0)
ORDER BY c.veri_tarihi, c.kampanya_id;
SELECT
    m.ad AS marka_adi,
    p.ad AS platform_adi,
    EXTRACT(ISODOW FROM g.veri_tarihi)::INT AS hafta_gunu_no,
    TO_CHAR(g.veri_tarihi, 'Dy') AS hafta_gunu,
    SUM(g.maliyet) AS toplam_maliyet,
    SUM(g.gosterim) AS toplam_gosterim,
    SUM(g.tiklama) AS toplam_tiklama,
    GROUPING(m.ad, p.ad) AS toplam_seviyesi
FROM public.kampanya_gunluk_metrik g
JOIN public.kampanya k ON k.kampanya_id = g.kampanya_id
JOIN public.reklam_hesabi h ON h.hesap_id = k.hesap_id
JOIN public.marka m ON m.marka_id = h.marka_id
JOIN public.platform p ON p.platform_id = h.platform_id
WHERE g.veri_tarihi BETWEEN (CURRENT_DATE - 8)::date AND CURRENT_DATE
GROUP BY GROUPING SETS (
    (m.ad, p.ad, EXTRACT(ISODOW FROM g.veri_tarihi), TO_CHAR(g.veri_tarihi, 'Dy')),
    (m.ad, p.ad),
    ()
)
ORDER BY marka_adi NULLS LAST, platform_adi NULLS LAST, hafta_gunu_no NULLS LAST;

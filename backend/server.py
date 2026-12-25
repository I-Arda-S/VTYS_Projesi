# -*- coding: utf-8 -*-
"""
================================================================================
VTYS A - GRUP 10 | ADIN.AI Kampanya Analitiği Yerel Arka Uç Sunucusu (REST API)
Dosya : backend/server.py
Açıklama:
  React + Vite Dashboard arayüzünü doğrudan yerel PostgreSQL (vtys_proje)
  veritabanına bağlar (FR-051: raporlama görünümleri üzerinden).
  Kullanım:
    python backend/server.py
  Varsayılan Adres: http://127.0.0.1:5000
================================================================================
"""

import csv
import datetime
import io
import json
import os
from decimal import Decimal

import psycopg2
from dotenv import load_dotenv
from psycopg2.extras import RealDictCursor
from flask import Flask, g, jsonify, request

# auth ve bildirim modülleri ayarlarını import anında okur; .env önce yüklenmeli.
load_dotenv(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".env"))
import auth  # noqa: E402
import bildirim  # noqa: E402

app = Flask(__name__)

DB_CFG = {
    "host": os.environ.get("PGHOST", "localhost"),
    "port": int(os.environ.get("PGPORT", "5432")),
    "dbname": os.environ.get("PGDATABASE", "vtys_proje"),
    "user": os.environ.get("PGUSER", "postgres"),
    "password": os.environ.get("PGPASSWORD", "123"),
}

# macOS'ta 5000 portunu AirPlay kullanabilir; API_PORT ile değiştirilebilir.
PORT = int(os.environ.get("API_PORT", "5000"))

HEDEFLER = ["SATIS", "WEB_TRAFIGI", "MARKA_BILINIRLIGI", "UYGULAMA_YUKLEME", "POTANSIYEL_MUSTERI"]
SKOR_ALANLARI = [
    ("farkindalik_skoru", "Farkındalık"),
    ("degerlendirme_skoru", "Değerlendirme"),
    ("donusum_skoru", "Dönüşüm"),
    ("medya_skoru", "Medya"),
    ("kreatif_skoru", "Kreatif"),
    ("etkinlik_skoru", "Etkinlik"),
]

# Benchmark tablosundaki sorgu adlarını Dashboard'daki Q1..Q5 kodlarına eşler
BENCH_ESLEME = {
    "KPI_OZETI": "Q1 · KPI Özeti (Marka + Tarih Filtresi)",
    "HAREKETLI_7_GUN": "Q2 · 7 Günlük Hareketli Ortalama",
    "DOD_WOW": "Q3 · DoD / WoW Karşılaştırma",
    "MARKA_TOP_5": "Q4 · Marka Bazında İlk 5 Kampanya",
    "HIERARCHICAL_DRILLDOWN": "Q5 · Hiyerarşik Drill-Down",
}


def get_conn():
    return psycopg2.connect(**DB_CFG)


auth.kur(app, get_conn)
bildirim.kur(app, get_conn)


def num(v):
    if v is None:
        return 0.0
    if isinstance(v, Decimal):
        return float(v)
    return float(v)


def safe_div(a, b):
    return (a / b) if b else None


def oranlar(t):
    g = float(t["gosterim"])
    tk = float(t["tiklama"])
    m = float(t["maliyet"])
    dn = float(t["donusum"])
    dg = float(t["donusum_degeri"])
    return {
        "gosterim": int(t["gosterim"]),
        "tiklama": int(t["tiklama"]),
        "erisim": int(t.get("erisim", 0)),
        "maliyet": round(m, 2),
        "donusum": int(t["donusum"]),
        "donusum_degeri": round(dg, 2),
        "ctr": safe_div(tk * 100.0, g),
        "cpc": safe_div(m, tk),
        "cpa": safe_div(m, dn),
        "roas": safe_div(dg, m),
    }


def classify_error(hata_kodu, mesaj):
    m = (mesaj or "").lower()
    if hata_kodu == "23505" or "mükerrer" in m or "duplicate" in m:
        return "MUKERRER_KAYIT"
    if hata_kodu == "23503" or "tanımsız" in m or "foreign key" in m:
        return "TANIMSIZ_KAMPANYA"
    if "tiklama_gosterim" in m or "tıklama" in m:
        return "TIKLAMA_ASIMI"
    if "tarih" in m:
        return "GELECEK_TARIH"
    return "NEGATIF_DEGER"


def map_kontrol_tur(hata_turu):
    u = (hata_turu or "").upper()
    if "NEGATIF" in u:
        return "NEGATIF_DEGER"
    if "TIKLAMA" in u:
        return "TIKLAMA_ASIMI"
    if "TANIMSIZ" in u:
        return "TANIMSIZ_KAMPANYA"
    if "TEKRAR" in u or "MUKERRER" in u:
        return "MUKERRER_KAYIT"
    return "NEGATIF_DEGER"


@app.after_request
def add_cors(resp):
    resp.headers["Access-Control-Allow-Origin"] = "*"
    resp.headers["Access-Control-Allow-Headers"] = "Content-Type, Authorization"
    resp.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
    return resp


@app.route("/api/health", methods=["GET"])
def api_health():
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute("SELECT current_database(), COUNT(*) FROM public.kampanya_gunluk_metrik;")
        db_name, metrik_cnt = cur.fetchone()
    return jsonify({"ok": True, "db": db_name, "metrik_satiri": int(metrik_cnt), "mode": "postgresql"})


@app.route("/api/meta", methods=["GET"])
def api_meta():
    with get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute("SELECT marka_id, trim(marka_kodu) AS marka_kodu, ad FROM public.marka ORDER BY ad;")
        markalar = cur.fetchall()

        cur.execute(
            """
            SELECT platform_id, ad FROM public.platform
            ORDER BY CASE ad WHEN 'Google Ads' THEN 1 WHEN 'Meta Ads' THEN 2 WHEN 'TikTok Ads' THEN 3 ELSE 4 END, platform_id;
            """
        )
        platformlar = cur.fetchall()

        cur.execute(
            "SELECT kullanici_id, eposta, ad_soyad, rol, aktif "
            "FROM public.kullanici WHERE aktif = TRUE ORDER BY kullanici_id;"
        )
        kullanicilar = cur.fetchall()
        if g.kullanici:  # giriş zorunluyken diğer hesaplar (e-postalar) paylaşılmaz
            kullanicilar = [g.kullanici]

        cur.execute(
            """
            SELECT
                (SELECT MIN(veri_tarihi) FROM public.kampanya_gunluk_metrik) AS ilk,
                COALESCE(
                    (SELECT veri_tarihi FROM public.kampanya_gunluk_metrik GROUP BY veri_tarihi HAVING COUNT(*) >= 10 ORDER BY veri_tarihi DESC LIMIT 1),
                    (SELECT MAX(veri_tarihi) FROM public.kampanya_gunluk_metrik)
                ) AS son;
            """
        )
        tr = cur.fetchone()

    ilk = tr["ilk"].isoformat() if tr["ilk"] else (datetime.date.today() - datetime.timedelta(days=180)).isoformat()
    son = tr["son"].isoformat() if tr["son"] else (datetime.date.today() - datetime.timedelta(days=1)).isoformat()
    return jsonify({
        "markalar": markalar,
        "platformlar": platformlar,
        "kullanicilar": kullanicilar,
        "ilk_tarih": ilk,
        "son_tarih": son,
    })


@app.route("/api/overview", methods=["GET"])
def api_overview():
    marka_id = request.args.get("markaId") or None
    if marka_id:
        marka_id = int(marka_id)
    plat_raw = (request.args.get("platformIds") or "").strip()
    platform_ids = [int(x) for x in plat_raw.split(",") if x.strip().isdigit()] or None
    baslangic = request.args.get("baslangic")
    bitis = request.args.get("bitis")
    karsilastirma = request.args.get("karsilastirma", "onceki")
    arama = (request.args.get("arama") or "").strip()
    metrik = request.args.get("metrik", "maliyet")

    d_bas = datetime.date.fromisoformat(baslangic)
    d_bit = datetime.date.fromisoformat(bitis)
    gun = max(1, (d_bit - d_bas).days + 1)

    with get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        # 1. KPI Toplamı (v_kampanya_ozet üzerinden - FR-051)
        def kpi_sorgula(t1, t2):
            cur.execute(
                """
                SELECT
                    COALESCE(SUM(gosterim), 0)       AS gosterim,
                    COALESCE(SUM(tiklama), 0)        AS tiklama,
                    COALESCE(SUM(erisim), 0)         AS erisim,
                    COALESCE(SUM(maliyet), 0)        AS maliyet,
                    COALESCE(SUM(donusum), 0)        AS donusum,
                    COALESCE(SUM(donusum_degeri), 0) AS donusum_degeri
                FROM public.v_kampanya_ozet
                WHERE veri_tarihi BETWEEN %s AND %s
                  AND (%s IS NULL OR platform_id = ANY(%s))
                  AND (%s IS NULL OR marka_id = %s);
                """,
                (t1, t2, platform_ids, platform_ids, marka_id, marka_id),
            )
            return oranlar(cur.fetchone())

        kpi = kpi_sorgula(d_bas, d_bit)

        onceki = None
        if karsilastirma == "onceki":
            onceki = kpi_sorgula(d_bas - datetime.timedelta(days=gun), d_bit - datetime.timedelta(days=gun))
        elif karsilastirma == "wow":
            onceki = kpi_sorgula(d_bas - datetime.timedelta(days=7), d_bit - datetime.timedelta(days=7))

        # 2. Zaman serisi + 7 günlük hareketli ortalama (FR-069, FR-080)
        seri_bas = d_bas - datetime.timedelta(days=6)
        cur.execute(
            """
            SELECT
                veri_tarihi,
                COALESCE(SUM(gosterim), 0)       AS gosterim,
                COALESCE(SUM(tiklama), 0)        AS tiklama,
                COALESCE(SUM(erisim), 0)         AS erisim,
                COALESCE(SUM(maliyet), 0)        AS maliyet,
                COALESCE(SUM(donusum), 0)        AS donusum,
                COALESCE(SUM(donusum_degeri), 0) AS donusum_degeri
            FROM public.v_kampanya_ozet
            WHERE veri_tarihi BETWEEN %s AND %s
              AND (%s IS NULL OR platform_id = ANY(%s))
              AND (%s IS NULL OR marka_id = %s)
            GROUP BY veri_tarihi
            ORDER BY veri_tarihi;
            """,
            (seri_bas, d_bit, platform_ids, platform_ids, marka_id, marka_id),
        )
        gunluk_rows = cur.fetchall()
        gunluk_map = {r["veri_tarihi"]: oranlar(r) for r in gunluk_rows}

        tum_gunler = []
        d_cur = seri_bas
        while d_cur <= d_bit:
            tum_gunler.append(d_cur)
            d_cur += datetime.timedelta(days=1)

        seri = []
        for idx, dt in enumerate(tum_gunler):
            if dt < d_bas:
                continue
            pencere_dates = tum_gunler[max(0, idx - 6) : idx + 1]
            p_rows = [gunluk_map[x] for x in pencere_dates if x in gunluk_map]
            p_tot = {
                k: sum(r[k] for r in p_rows)
                for k in ("gosterim", "tiklama", "erisim", "maliyet", "donusum", "donusum_degeri")
            }
            ma = oranlar(p_tot)
            g_val = gunluk_map.get(dt, oranlar({k: 0 for k in p_tot}))
            deger = g_val.get(metrik) or 0.0
            if metrik in ("ctr", "cpc", "cpa", "roas"):
                ma_deger = ma.get(metrik) or 0.0
            else:
                ma_deger = (ma.get(metrik) or 0.0) / max(1, len(p_rows))
            seri.append({
                "tarih": dt.strftime("%d.%m"),
                "deger": round(float(deger), 2),
                "ma7": round(float(ma_deger), 2),
            })

        # 3. Aktif kampanya sayısı & Hedeflere göre bütçe dağılımı (FR-079)
        cur.execute(
            """
            SELECT
                COUNT(*) AS toplam_kampanya,
                COUNT(*) FILTER (WHERE k.durum = 'Aktif') AS aktif_kampanya
            FROM public.kampanya k
            JOIN public.reklam_hesabi rh ON rh.hesap_id = k.hesap_id
            WHERE (%s IS NULL OR rh.platform_id = ANY(%s))
              AND (%s IS NULL OR rh.marka_id = %s);
            """,
            (platform_ids, platform_ids, marka_id, marka_id),
        )
        cnt_row = cur.fetchone()

        cur.execute(
            """
            SELECT
                k.hedef,
                COALESCE(SUM(
                    CASE WHEN k.butce_turu IN ('GUNLUK', 'DAILY')
                         THEN k.butce * %s
                         ELSE k.butce * (%s / 365.0)
                    END
                ), 0) AS butce
            FROM public.kampanya k
            JOIN public.reklam_hesabi rh ON rh.hesap_id = k.hesap_id
            WHERE k.durum = 'Aktif'
              AND (%s IS NULL OR rh.platform_id = ANY(%s))
              AND (%s IS NULL OR rh.marka_id = %s)
            GROUP BY k.hedef;
            """,
            (gun, gun, platform_ids, platform_ids, marka_id, marka_id),
        )
        butce_map = {r["hedef"]: round(num(r["butce"]), 2) for r in cur.fetchall()}
        butce_dagilimi = [{"hedef": h, "butce": butce_map.get(h, 0.0)} for h in HEDEFLER]

        # 4. Kampanya tablosu (v_kampanya_ozet + KAMPANYA bütçe/hedef - FR-082)
        arama_like = f"%{arama}%" if arama else None
        cur.execute(
            """
            SELECT
                v.kampanya_id,
                trim(v.kampanya_kodu)  AS kampanya_kodu,
                v.kampanya_adi,
                v.marka_adi,
                v.platform_adi,
                v.hesap_kodu,
                v.hedef,
                v.kampanya_durum,
                k.butce,
                k.butce_turu,
                COALESCE(SUM(v.gosterim), 0)       AS gosterim,
                COALESCE(SUM(v.tiklama), 0)        AS tiklama,
                COALESCE(SUM(v.erisim), 0)         AS erisim,
                COALESCE(SUM(v.maliyet), 0)        AS maliyet,
                COALESCE(SUM(v.donusum), 0)        AS donusum,
                COALESCE(SUM(v.donusum_degeri), 0) AS donusum_degeri
            FROM public.v_kampanya_ozet v
            JOIN public.kampanya k ON k.kampanya_id = v.kampanya_id
            WHERE v.veri_tarihi BETWEEN %s AND %s
              AND (%s IS NULL OR v.platform_id = ANY(%s))
              AND (%s IS NULL OR v.marka_id = %s)
              AND (%s IS NULL OR v.kampanya_adi ILIKE %s OR v.kampanya_kodu ILIKE %s)
            GROUP BY
                v.kampanya_id, v.kampanya_kodu, v.kampanya_adi, v.marka_adi,
                v.platform_adi, v.hesap_kodu, v.hedef, v.kampanya_durum,
                k.butce, k.butce_turu
            ORDER BY maliyet DESC;
            """,
            (d_bas, d_bit, platform_ids, platform_ids, marka_id, marka_id, arama_like, arama_like, arama_like),
        )
        tablo = []
        for r in cur.fetchall():
            met = oranlar(r)
            tablo.append({
                "kampanya_id": int(r["kampanya_id"]),
                "kampanya_kodu": r["kampanya_kodu"],
                "kampanya_adi": r["kampanya_adi"],
                "marka_adi": r["marka_adi"],
                "platform_adi": r["platform_adi"],
                "hesap_kodu": r["hesap_kodu"],
                "hedef": r["hedef"],
                "kampanya_durum": r["kampanya_durum"],
                "butce": round(num(r["butce"]), 2),
                "butce_turu": r["butce_turu"],
                **met,
            })

        # 5. Marka bazında skor karşılaştırması (FR-092: harcaması en yüksek 5 marka)
        limit_marka = 1 if marka_id else 5
        cur.execute(
            """
            SELECT
                v.marka_adi,
                ROUND(AVG(v.farkindalik_skoru))::int   AS farkindalik_skoru,
                ROUND(AVG(v.degerlendirme_skoru))::int AS degerlendirme_skoru,
                ROUND(AVG(v.donusum_skoru))::int       AS donusum_skoru,
                ROUND(AVG(v.medya_skoru))::int         AS medya_skoru,
                ROUND(AVG(v.kreatif_skoru))::int       AS kreatif_skoru,
                ROUND(AVG(v.etkinlik_skoru))::int      AS etkinlik_skoru,
                SUM(v.maliyet)                         AS top_maliyet
            FROM public.v_kampanya_ozet v
            WHERE v.veri_tarihi BETWEEN %s AND %s
              AND (%s IS NULL OR v.platform_id = ANY(%s))
              AND (%s IS NULL OR v.marka_id = %s)
              AND v.farkindalik_skoru IS NOT NULL
            GROUP BY v.marka_adi
            ORDER BY top_maliyet DESC
            LIMIT %s;
            """,
            (d_bas, d_bit, platform_ids, platform_ids, marka_id, marka_id, limit_marka),
        )
        skor_rows = cur.fetchall()
        skor_markalari = [r["marka_adi"] for r in skor_rows]
        skorlar = []
        for alan, etiket in SKOR_ALANLARI:
            satir = {"skor": etiket}
            for r in skor_rows:
                satir[r["marka_adi"]] = int(r[alan] or 0)
            skorlar.append(satir)

    return jsonify({
        "kpi": kpi,
        "onceki": onceki,
        "seri": seri,
        "butceDagilimi": butce_dagilimi,
        "aktifKampanya": int(cnt_row["aktif_kampanya"]),
        "toplamKampanya": int(cnt_row["toplam_kampanya"]),
        "tablo": tablo,
        "skorlar": skorlar,
        "skorMarkalari": skor_markalari,
        "kaynak_mod": "postgresql",
    })


@app.route("/api/kampanya/<int:kampanya_id>/gruplar", methods=["GET"])
def api_reklam_gruplari(kampanya_id):
    baslangic = request.args.get("baslangic")
    bitis = request.args.get("bitis")
    d_bas = datetime.date.fromisoformat(baslangic)
    d_bit = datetime.date.fromisoformat(bitis)

    with get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            """
            SELECT
                rg.reklam_grubu_id,
                rg.platform_reklam_grubu_kodu,
                rg.ad,
                rg.durum,
                rg.max_teklif,
                COALESCE(SUM(g.gosterim), 0)       AS gosterim,
                COALESCE(SUM(g.tiklama), 0)        AS tiklama,
                COALESCE(SUM(g.maliyet), 0)        AS maliyet,
                COALESCE(SUM(g.donusum), 0)        AS donusum,
                COALESCE(SUM(g.donusum_degeri), 0) AS donusum_degeri
            FROM public.reklam_grubu rg
            LEFT JOIN public.reklam_grubu_gunluk_metrik g
              ON g.reklam_grubu_id = rg.reklam_grubu_id
             AND g.veri_tarihi BETWEEN %s AND %s
            WHERE rg.kampanya_id = %s
            GROUP BY rg.reklam_grubu_id, rg.platform_reklam_grubu_kodu, rg.ad, rg.durum, rg.max_teklif
            ORDER BY maliyet DESC;
            """,
            (d_bas, d_bit, kampanya_id),
        )
        gruplar = cur.fetchall()

        grup_ids = [int(g["reklam_grubu_id"]) for g in gruplar]
        spark_map = {gid: [] for gid in grup_ids}
        if grup_ids:
            cur.execute(
                """
                SELECT reklam_grubu_id, veri_tarihi, maliyet
                  FROM public.reklam_grubu_gunluk_metrik
                 WHERE reklam_grubu_id = ANY(%s)
                   AND veri_tarihi BETWEEN %s AND %s
                 ORDER BY reklam_grubu_id, veri_tarihi;
                """,
                (grup_ids, d_bas, d_bit),
            )
            for row in cur.fetchall():
                spark_map[int(row["reklam_grubu_id"])].append(round(num(row["maliyet"]), 2))

    sonuc = []
    for g in gruplar:
        gid = int(g["reklam_grubu_id"])
        met = oranlar({**g, "erisim": 0})
        sonuc.append({
            "reklam_grubu_id": gid,
            "platform_reklam_grubu_kodu": g["platform_reklam_grubu_kodu"],
            "ad": g["ad"],
            "durum": g["durum"],
            "max_teklif": round(num(g["max_teklif"]), 2),
            **met,
            "gunluk": spark_map.get(gid, []),
        })
    return jsonify(sonuc)


@app.route("/api/aktarim", methods=["GET"])
def api_aktarim():
    calistirma_id = request.args.get("calistirmaId") or None
    if calistirma_id and calistirma_id.isdigit():
        calistirma_id = int(calistirma_id)
    else:
        calistirma_id = None

    with get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            """
            SELECT calistirma_id, kaynak_tablo, baslangic, bitis, gecen_sure_sn,
                   okunan, yazilan, reddedilen, basari_yuzdesi, durum
              FROM public.v_aktarim_raporu
             ORDER BY calistirma_id DESC
             LIMIT 30;
            """
        )
        calistirmalar = []
        for r in cur.fetchall():
            calistirmalar.append({
                "calistirma_id": int(r["calistirma_id"]),
                "kaynak_tablo": r["kaynak_tablo"],
                "baslangic": r["baslangic"].strftime("%Y-%m-%d %H:%M:%S") if r["baslangic"] else "",
                "bitis": r["bitis"].strftime("%Y-%m-%d %H:%M:%S") if r["bitis"] else "",
                "gecen_sure_sn": round(num(r["gecen_sure_sn"]), 2),
                "okunan": int(r["okunan"] or 0),
                "yazilan": int(r["yazilan"] or 0),
                "reddedilen": int(r["reddedilen"] or 0),
                "basari_yuzdesi": round(num(r["basari_yuzdesi"]), 2) if r["basari_yuzdesi"] is not None else 0.0,
                "durum": r["durum"],
            })

        if calistirma_id is not None:
            cur.execute(
                """
                SELECT hata_id, calistirma_id, kaynak_satir, hata_kodu, mesaj, zaman
                  FROM public.aktarim_hatasi
                 WHERE calistirma_id = %s
                 ORDER BY hata_id DESC
                 LIMIT 250;
                """,
                (calistirma_id,),
            )
        else:
            # Her çalıştırmadan en güncel 60 hatayı getir ki tüm çalıştırmaların hataları görünür olsun
            cur.execute(
                """
                WITH sirali AS (
                    SELECT hata_id, calistirma_id, kaynak_satir, hata_kodu, mesaj, zaman,
                           ROW_NUMBER() OVER (PARTITION BY calistirma_id ORDER BY hata_id DESC) AS rn
                      FROM public.aktarim_hatasi
                )
                SELECT hata_id, calistirma_id, kaynak_satir, hata_kodu, mesaj, zaman
                  FROM sirali
                 WHERE rn <= 60
                 ORDER BY calistirma_id DESC, hata_id DESC;
                """
            )
        hatalar = []
        for r in cur.fetchall():
            hatalar.append({
                "hata_id": int(r["hata_id"]),
                "calistirma_id": int(r["calistirma_id"]),
                "kaynak_satir": r["kaynak_satir"],
                "hata_kodu": r["hata_kodu"],
                "hata_turu": classify_error(r["hata_kodu"], r["mesaj"]),
                "mesaj": r["mesaj"],
                "zaman": r["zaman"].strftime("%Y-%m-%d %H:%M:%S") if r["zaman"] else "",
            })

        cur.execute("SELECT kontrol_id, kaynak_tablo, hata_turu, adet, seed_degeri FROM public.hatali_veri_kontrol ORDER BY kontrol_id;")
        kontrol = [
            {
                "kontrol_id": int(r["kontrol_id"]),
                "kaynak_tablo": r["kaynak_tablo"],
                "hata_turu": r["hata_turu"],
                "adet": int(r["adet"]),
                "seed_degeri": int(r["seed_degeri"]),
            }
            for r in cur.fetchall()
        ]

        # Beklenen vs yakalanan tür bazlı kıyaslama
        cur.execute(
            """
            SELECT hata_kodu, mesaj, COUNT(*) AS cnt
              FROM public.aktarim_hatasi
             GROUP BY hata_kodu, mesaj;
            """
        )
        yak_map = {"NEGATIF_DEGER": 0, "TIKLAMA_ASIMI": 0, "TANIMSIZ_KAMPANYA": 0, "MUKERRER_KAYIT": 0}
        for r in cur.fetchall():
            t = classify_error(r["hata_kodu"], r["mesaj"])
            if t in yak_map:
                yak_map[t] += int(r["cnt"])

        bek_map = {"NEGATIF_DEGER": 0, "TIKLAMA_ASIMI": 0, "TANIMSIZ_KAMPANYA": 0, "MUKERRER_KAYIT": 0}
        for k in kontrol:
            ht = k["hata_turu"].upper()
            if "TIP1_VE_TIP2" in ht:
                bek_map["NEGATIF_DEGER"] += k["adet"] // 2
                bek_map["TIKLAMA_ASIMI"] += k["adet"] - (k["adet"] // 2)
            else:
                t = map_kontrol_tur(ht)
                bek_map[t] += k["adet"]

        kiyas = [
            {"tur": t, "beklenen": bek_map[t], "yakalanan": yak_map[t]}
            for t in ("NEGATIF_DEGER", "TIKLAMA_ASIMI", "TANIMSIZ_KAMPANYA", "MUKERRER_KAYIT")
        ]

        seed = kontrol[0]["seed_degeri"] if kontrol else 202610

    return jsonify({
        "calistirmalar": calistirmalar,
        "hatalar": hatalar,
        "kontrol": kontrol,
        "kiyas": kiyas,
        "seed": seed,
    })


@app.route("/api/csv-yukle", methods=["POST"])
def api_csv_yukle():
    """FR-040 & FR-091: CSV dosyasını staging tablosuna alıp sp_csv_metrik_aktar() çalıştırır."""
    payload = request.get_json(force=True)
    dosya_adi = payload.get("dosya_adi") or "yuklenen.csv"
    metin = payload.get("metin") or ""
    kullanici_id = auth.islem_yapan(payload.get("kullanici_id"))

    reader = csv.DictReader(io.StringIO(metin.strip()))
    gerekli = {"kampanya_kodu", "veri_tarihi", "gosterim", "tiklama", "maliyet"}
    if not reader.fieldnames or not gerekli.issubset({c.strip() for c in reader.fieldnames}):
        eksik = sorted(gerekli - set(reader.fieldnames or []))
        return jsonify({"hata": f"Eksik sütun: {', '.join(eksik)}"}), 400

    rows = []
    for r in reader:
        if not r or not (r.get("kampanya_kodu") or "").strip():
            continue
        rows.append((
            (r.get("kampanya_kodu") or "").strip(),
            (r.get("veri_tarihi") or "").strip(),
            int(float(r.get("gosterim") or 0)),
            int(float(r.get("tiklama") or 0)),
            int(float(r.get("erisim") or 0)),
            float(r.get("maliyet") or 0),
            int(float(r.get("donusum") or 0)),
            float(r.get("donusum_degeri") or 0),
            (r.get("kaynak") or "CSV_YUKLEME").strip(),
        ))

    with get_conn() as conn:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute("TRUNCATE TABLE public.staging_csv_kampanya_metrik RESTART IDENTITY;")
            cur.executemany(
                """
                INSERT INTO public.staging_csv_kampanya_metrik (
                    kampanya_kodu, veri_tarihi, gosterim, tiklama, erisim,
                    maliyet, donusum, donusum_degeri, kaynak
                ) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s);
                """,
                rows,
            )
            cur.execute("CALL public.sp_csv_metrik_aktar(%s, %s);", (dosya_adi, kullanici_id))
            cur.execute(
                "SELECT calistirma_id, okunan, yazilan, reddedilen "
                "FROM public.aktarim_calistirma ORDER BY calistirma_id DESC LIMIT 1;"
            )
            c = cur.fetchone()

            cur.execute(
                "SELECT hata_id, hata_kodu, mesaj, kaynak_satir "
                "FROM public.aktarim_hatasi WHERE calistirma_id = %s ORDER BY hata_id;",
                (c["calistirma_id"],),
            )
            red_rows = cur.fetchall()
        conn.commit()

    turler = {"MUKERRER_KAYIT": 0, "NEGATIF_DEGER": 0, "TIKLAMA_ASIMI": 0, "TANIMSIZ_KAMPANYA": 0, "GELECEK_TARIH": 0}
    red = []
    for r in red_rows:
        t = classify_error(r["hata_kodu"], r["mesaj"])
        turler[t] = turler.get(t, 0) + 1
        red.append({"hata_id": int(r["hata_id"]), "hata_kodu": r["hata_kodu"], "tur": t, "kaynak_satir": r["kaynak_satir"]})

    return jsonify({
        "okunan": int(c["okunan"]),
        "gecerli": int(c["yazilan"]),
        "red": red,
        "turler": turler,
        "calistirma_id": int(c["calistirma_id"]),
    })


@app.route("/api/export-log", methods=["POST"])
def api_export_log():
    """FR-089 & FR-090: Excel/JSON dışa aktarımını ICE_DISA_AKTARIM_LOG tablosuna işler."""
    p = request.get_json(force=True)
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO public.ice_disa_aktarim_log (kullanici_id, yon, format, filtre, dosya_adi)
            VALUES (%s, 'DISA', %s, %s::jsonb, %s);
            """,
            (auth.islem_yapan(p.get("kullanici_id")), (p.get("format") or "XLSX").upper(), json.dumps(p.get("filtre") or {}), p.get("dosya_adi")),
        )
        conn.commit()
    return jsonify({"ok": True})


@app.route("/api/benchmark", methods=["GET"])
def api_benchmark():
    with get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            """
            SELECT DISTINCT ON (sorgu_adi, UPPER(yapi))
                   olcum_id, sorgu_adi, UPPER(yapi) AS yapi, sure_ms, satir_sayisi, plan, zaman
              FROM public.sorgu_olcumu
             ORDER BY sorgu_adi, UPPER(yapi), olcum_id DESC;
            """
        )
        rows = cur.fetchall()

    out = []
    son_zaman = None
    for r in rows:
        ad = r["sorgu_adi"]
        tam_ad = BENCH_ESLEME.get(ad, ad)
        if r["zaman"] and (son_zaman is None or r["zaman"] > son_zaman):
            son_zaman = r["zaman"]
        out.append({
            "olcum_id": int(r["olcum_id"]),
            "sorgu_adi": tam_ad,
            "yapi": r["yapi"],
            "sure_ms": round(num(r["sure_ms"]), 2),
            "satir_sayisi": int(r["satir_sayisi"]),
            "plan": r["plan"] or "",
        })
    return jsonify({
        "olcumler": out,
        "kaynak_mod": "postgresql" if out else "bos",
        "son_olcum_zamani": son_zaman.strftime("%Y-%m-%d %H:%M") if son_zaman else None,
    })


if __name__ == "__main__":
    print("=" * 72)
    print("VTYS GRUP 10 - YEREL POSTGRESQL API SUNUCUSU BASLATILIYOR")
    print(f"Adres     : http://127.0.0.1:{PORT}")
    print(f"Veritabani: {DB_CFG['dbname']} ({DB_CFG['host']}:{DB_CFG['port']})")
    print(f"Giris     : {'Google OAuth zorunlu (' + str(len(auth.IZINLILER)) + ' izinli e-posta)' if auth.aktif_mi() else 'DEMO MODU - kimlik dogrulama KAPALI (GOOGLE_CLIENT_ID tanimsiz)'}")
    print(f"SMTP Mail : {'AKTIF (' + bildirim.SMTP_USER + ')' if bildirim.smtp_hazir_mi() else 'KAPALI (SMTP_USER / SMTP_PASS tanimsiz)'}")
    print("=" * 72)
    app.run(host="127.0.0.1", port=PORT, debug=False)

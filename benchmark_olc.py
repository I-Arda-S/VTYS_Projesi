"""VTYS Grup 10 - Eski yapı / yeni 3NF şema sorgu ölçümü (FR-077, FR-084)

5 temel sorguyu iki yapıda EXPLAIN (ANALYZE, BUFFERS) ile çalıştırır. Her sorgu bir ısınma
turundan sonra dönüşümlü olarak --tur kez ölçülür; medyan turun süresi ve planı raporlanır.

    python benchmark_olc.py              # yalnızca ölçer ve yazdırır
    python benchmark_olc.py --kaydet     # sonuçları SORGU_OLCUMU tablosuna da ekler

Bağlantı: PGHOST, PGPORT, PGDATABASE, PGUSER, PGPASSWORD (varsayılanlar backend/server.py ile aynı).
Gereksinim: psycopg2-binary (backend/requirements.txt). Ölçümden önce VACUUM (ANALYZE) çalıştırır.
"""
import argparse
import os
import re
from pathlib import Path

import psycopg2

KOK = Path(__file__).resolve().parent
SORGU_DOSYALARI = {
    "ESKI": KOK / "05_legacy_queries" / "legacy_analytics_queries.sql",
    "YENI": KOK / "03_queries" / "analytics_queries.sql",
}
# Dosyalardaki ilk 5 sorgu bu sıradadır (04_docs/BENCHMARK_GUIDE.md)
SORGU_ADLARI = ["KPI_OZETI", "HAREKETLI_7_GUN", "DOD_WOW", "MARKA_TOP_5", "HIERARCHICAL_DRILLDOWN"]


def sorgulari_oku(yol):
    metin = re.sub(r"--[^\n]*", "", yol.read_text(encoding="utf-8"))
    sorgular = [s.strip() for s in metin.split(";") if s.strip()][:len(SORGU_ADLARI)]
    if len(sorgular) != len(SORGU_ADLARI):
        raise SystemExit(f"{yol}: {len(SORGU_ADLARI)} sorgu bekleniyordu, {len(sorgular)} bulundu.")
    return sorgular


def olc(cur, sorgu):
    """(süre_ms, satır sayısı, plan) döndürür."""
    cur.execute("EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT) " + sorgu)
    plan = "\n".join(satir[0] for satir in cur.fetchall())
    sure = float(re.search(r"Execution Time: ([\d.]+)", plan)[1])
    satir_sayisi = int(float(re.search(r"actual time=\S+ rows=([\d.]+)", plan)[1]))
    return sure, satir_sayisi, plan


def tek_sayi(deger):
    n = int(deger)
    if n < 1 or n % 2 == 0:
        raise argparse.ArgumentTypeError("medyan için pozitif tek sayı olmalı")
    return n


def main():
    parser = argparse.ArgumentParser(description="Eski yapı ile yeni 3NF şemanın sorgu sürelerini ölçer")
    parser.add_argument("--tur", type=tek_sayi, default=7, help="Sorgu başına ölçüm turu (varsayılan: 7)")
    parser.add_argument("--kaydet", action="store_true", help="Sonuçları SORGU_OLCUMU tablosuna ekle")
    args = parser.parse_args()

    sorgular = {yapi: sorgulari_oku(yol) for yapi, yol in SORGU_DOSYALARI.items()}
    conn = psycopg2.connect(
        host=os.environ.get("PGHOST", "localhost"),
        port=int(os.environ.get("PGPORT", "5432")),
        dbname=os.environ.get("PGDATABASE", "vtys_proje"),
        user=os.environ.get("PGUSER", "postgres"),
        password=os.environ.get("PGPASSWORD", "123"),
    )
    conn.autocommit = True  # VACUUM işlem bloğu içinde çalışmaz
    kayitlar, toplam = [], {"ESKI": 0.0, "YENI": 0.0}
    try:
        with conn.cursor() as cur:
            cur.execute("VACUUM (ANALYZE)")
            print(f"{'Sorgu':24}{'Eski (ms)':>12}{'Yeni (ms)':>12}{'Hızlanma':>10}{'Eski satır':>12}{'Yeni satır':>12}")
            for i, ad in enumerate(SORGU_ADLARI):
                olcumler = {"ESKI": [], "YENI": []}
                for tur in range(args.tur + 1):
                    sira = ("ESKI", "YENI") if tur % 2 else ("YENI", "ESKI")
                    for yapi in sira:
                        sonuc = olc(cur, sorgular[yapi][i])
                        if tur > 0:  # ilk tur ısınma
                            olcumler[yapi].append(sonuc)
                medyan = {y: sorted(o)[args.tur // 2] for y, o in olcumler.items()}
                for yapi, (sure, satir, plan) in medyan.items():
                    toplam[yapi] += sure
                    kayitlar.append((ad, yapi, sure, satir, plan))
                e, y = medyan["ESKI"], medyan["YENI"]
                print(f"{ad:24}{e[0]:12.2f}{y[0]:12.2f}{e[0] / y[0]:9.2f}x{e[1]:12}{y[1]:12}")
            print(f"{'TOPLAM':24}{toplam['ESKI']:12.2f}{toplam['YENI']:12.2f}{toplam['ESKI'] / toplam['YENI']:9.2f}x")
            if args.kaydet:
                conn.autocommit = False
                cur.executemany(
                    "INSERT INTO public.sorgu_olcumu (sorgu_adi, yapi, sure_ms, satir_sayisi, plan)"
                    " VALUES (%s, %s, %s, %s, %s)", kayitlar)
                conn.commit()
                print(f"SORGU_OLCUMU tablosuna {len(kayitlar)} satır eklendi.")
    finally:
        conn.close()


if __name__ == "__main__":
    main()

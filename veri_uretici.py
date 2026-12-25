# -*- coding: utf-8 -*-
"""
================================================================================
T.C. ESKİŞEHİR OSMANGAZİ ÜNİVERSİTESİ - BİLGİSAYAR MÜHENDİSLİĞİ BÖLÜMÜ
VERİ TABANI YÖNETİM SİSTEMLERİ DERSİ DÖNEM PROJESİ (VTYS A - GRUP 10)

Paydaş: ADIN.AI
Modül : Parametrik Sentetik Veri Üretici ve Hata Enjeksiyon Motoru
Dosya : veri_uretici.py
Sorumlu: İsmail Arda Sarıhan (152120231177)

Kapsanan Gereksinimler:
  - FR-031, FR-032: 4 adet legacy_* (eski yapı simülasyon) tablosunun doldurulması
  - FR-033: 50 marka, 200 hesap, 5.000 kampanya, 25.000 reklam grubu, 100.000 reklam
            ve 730 günlük (2 yıllık) metrik/skor verisi üretimi
  - FR-034: Hafta sonu reklam trafiği düşüşleri (%25-%35) ve bütçe orantılı dalgalanma
  - FR-035: legacy_skor_gunluk tablosunda marka_adi ve kampanya_metni tekrarı (2NF/3NF ihlali)
            ve cekirdek_kodlari alanında çoklu kod listesi (1NF ihlali)
  - FR-036 - FR-041: 4 farklı veri hatası türünün (Tip 1: Negatif değer, Tip 2: Tıklama > Gösterim,
            Tip 3: Tanımsız kampanya_kodu, Tip 4: CSV tekrar eden kayıt) bilerek enjekte edilmesi
            ve HATALI_VERI_KONTROL tablosuna seed değeriyle kaydedilmesi
  - FR-042: Parametrik Python betiği ile en az 10 milyon metrik satırı üretimi

Kullanım Örnekleri:
  1) Hızlı Test Modu (~10 saniye, ~1.2 milyon toplam satır):
     python veri_uretici.py --mod hizli

  2) Standart Rapor Modu (Varsayılan - FR-042 uyumlu >11 milyon metrik satırı):
     python veri_uretici.py --mod standart

  3) Tam Kapasite Modu (Bölüm 6.6 üst sınırı ~22 milyon metrik satırı):
     python veri_uretici.py --mod tam
================================================================================
"""

import argparse
import csv
import datetime
import os
import random
import subprocess
import sys
import time

# PostgreSQL 18 / 16 varsayılan psql yolu
VARSAYILAN_PSQL = r"C:\Program Files\PostgreSQL\18\bin\psql.exe"
if not os.path.exists(VARSAYILAN_PSQL):
    VARSAYILAN_PSQL = r"C:\Program Files\PostgreSQL\16\bin\psql.exe"

# Gerçekçi 50 Marka İsim Havuzu (FR-033)
MARKA_ISIMLERI = [
    "Trendyol", "Hepsiburada", "Getir", "Yemeksepeti", "N11",
    "Boyner", "LC Waikiki", "DeFacto", "Koton", "Mavi",
    "Teknosa", "MediaMarkt", "Vatan Bilgisayar", "Monster Notebook", "Casper",
    "THY", "Pegasus", "Obilet", "Enuygun", "Jolly Tur",
    "Garanti BBVA", "İş Bankası", "Akbank", "Yapı Kredi", "QNB Finansbank",
    "Turkcell", "Vodafone TR", "Türk Telekom", "Superonline", "Millenicom",
    "Arçelik", "Beko", "Vestel", "Karaca", "Paşabahçe",
    "Migros", "CarrefourSA", "Şok Market", "A101", "File Market",
    "Sahibinden", "Hepsiemlak", "Arabam.com", "Letgo", "Dolap",
    "Flo", "InStreet", "Skechers TR", "Decathlon TR", "Koçtaş"
]

PLATFORMLAR = [
    (1, "Google Ads", "GOOGLE"),
    (2, "Meta Ads", "META"),
    (3, "TikTok Ads", "TIKTOK"),
]

HEDEFLER = ["SATIS", "WEB_TRAFIGI", "MARKA_BILINIRLIGI", "UYGULAMA_YUKLEME", "POTANSIYEL_MUSTERI"]
TEKLIF_STRATEJILERI = ["MAKSIMUM_TIKLAMA", "HEDEF_CPA", "HEDEF_ROAS", "MAKSIMUM_DONUSUM", "MANUEL_CPC"]
DURUMLAR_YENI = ["Aktif", "Aktif", "Aktif", "Duraklatıldı", "Bitti", "Taslak"]
REKLAM_FORMATLARI = ["GORSEL", "VIDEO", "KARUSEL", "HIKAYE", "ARAMA_METNI"]
CEKIRDEK_KOD_HAVUZU = [
    "CORE_CTR_HIGH", "CORE_PIXEL_OK", "CORE_BUDGET_OPT", "CORE_AUDIENCE_BROAD",
    "CORE_CREATIVE_FRESH", "CORE_ROAS_STRONG", "CORE_CPC_LOW", "CORE_RETENTION_GOOD"
]


def psql_calistir(psql_yolu, db_adi, kullanici, sql_komutu, aciklama=""):
    """Verilen SQL komutunu psql standart girdisi (UTF-8) üzerinden çalıştırır ve süresini ekrana yazar."""
    t0 = time.time()
    if aciklama:
        print(f"  -> {aciklama}...", end=" ", flush=True)
    ortam = {**os.environ, "PGCLIENTENCODING": "UTF8"}
    cmd = [psql_yolu, "-U", kullanici, "-d", db_adi, "-v", "ON_ERROR_STOP=1", "-q"]
    res = subprocess.run(
        cmd,
        input=sql_komutu,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=ortam
    )
    if res.returncode != 0:
        print("\n[HATA] SQL çalıştırılırken hata oluştu:")
        print(res.stderr)
        sys.exit(1)
    if aciklama:
        print(f"Tamamlandı ({time.time() - t0:.1f} sn)")


def copy_ile_yukle(psql_yolu, db_adi, kullanici, tablo_ve_kolonlar, satir_ureticisi, aciklama=""):
    """Python'da üretilen satırları doğrudan PostgreSQL COPY STDIN boru hattına basar."""
    t0 = time.time()
    if aciklama:
        print(f"  -> {aciklama}...", end=" ", flush=True)
    ortam = {**os.environ, "PGCLIENTENCODING": "UTF8"}
    copy_sql = f"COPY {tablo_ve_kolonlar} FROM STDIN WITH (FORMAT text, DELIMITER E'\\t', NULL '\\N');"
    cmd = [psql_yolu, "-U", kullanici, "-d", db_adi, "-v", "ON_ERROR_STOP=1", "-q", "-c", copy_sql]
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        env=ortam
    )

    sayac = 0
    tampon = []
    for satir in satir_ureticisi:
        tampon.append(satir)
        sayac += 1
        if len(tampon) >= 10000:
            proc.stdin.write("".join(tampon))
            tampon.clear()
    if tampon:
        proc.stdin.write("".join(tampon))
        tampon.clear()

    proc.stdin.close()
    err = proc.stderr.read()
    ret = proc.wait()
    if ret != 0:
        print(f"\n[HATA] COPY işlemi başarısız ({tablo_ve_kolonlar}):\n{err}")
        sys.exit(1)
    if aciklama:
        print(f"{sayac:,} satır yüklendi ({time.time() - t0:.1f} sn)".replace(",", "."))
    return sayac


def hatali_csv_olustur(dosya_yolu, kampanya_kodlari, seed):
    """
    FR-040 ve FR-091 için harici CSV içe aktarma test dosyası üretir.
    İçerisinde:
      - 1.000 adet geçerli günlük metrik satırı
      - 150 adet aynı (kampanya_kodu, veri_tarihi) ile bilerek tekrar eden (Tip 4 Hata) satır
      - 50 adet negatif maliyet / tıklama > gösterim içeren hatalı satır
    bulunur.
    """
    rng = random.Random(seed + 40)
    temel_tarih = datetime.date(2026, 9, 1)
    satirlar = []

    secilen_kampanyalar = kampanya_kodlari[:200]
    for i in range(1000):
        k_kod = secilen_kampanyalar[i % len(secilen_kampanyalar)]
        t_gun = temel_tarih + datetime.timedelta(days=(i // len(secilen_kampanyalar)))
        gosterim = rng.randint(2000, 50000)
        tiklama = int(gosterim * rng.uniform(0.01, 0.06))
        erisim = int(gosterim * rng.uniform(0.65, 0.90))
        maliyet = round(tiklama * rng.uniform(1.5, 8.0), 2)
        donusum = int(tiklama * rng.uniform(0.02, 0.10))
        donusum_degeri = round(donusum * rng.uniform(150.0, 600.0), 2)
        satirlar.append([
            k_kod, t_gun.isoformat(), gosterim, tiklama, erisim,
            f"{maliyet:.2f}", donusum, f"{donusum_degeri:.2f}", "CSV_YUKLEME"
        ])

    # Tip 4 Veri Hatası (FR-040): İlk 150 satırı aynı kampanya ve tarih ile tekrar ekle
    for i in range(150):
        orijinal = list(satirlar[i])
        orijinal[2] = int(orijinal[2]) + 500  # Farklı gösterim ama aynı PK (kampanya_kodu, veri_tarihi)
        satirlar.append(orijinal)

    # Ek 50 satır Tip 1 & Tip 2 Hata (Negatif maliyet ve tıklama > gösterim)
    for i in range(50):
        k_kod = secilen_kampanyalar[i]
        t_gun = temel_tarih + datetime.timedelta(days=20 + i)
        if i < 25:
            # Negatif harcama
            satirlar.append([k_kod, t_gun.isoformat(), 5000, 120, 4000, "-245.50", 3, "900.00", "CSV_YUKLEME"])
        else:
            # Tıklama > Gösterim
            satirlar.append([k_kod, t_gun.isoformat(), 400, 1950, 350, "450.00", 5, "1500.00", "CSV_YUKLEME"])

    with open(dosya_yolu, mode="w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow([
            "kampanya_kodu", "veri_tarihi", "gosterim", "tiklama", "erisim",
            "maliyet", "donusum", "donusum_degeri", "kaynak"
        ])
        writer.writerows(satirlar)


def ana_üretim(args):
    rng = random.Random(args.seed)
    psql = args.psql
    db = args.db
    user = args.user

    # Eğer sadece disk alanı açmak için --temizle seçildiyse tüm tabloları boşalt ve çık
    if args.temizle:
        psql_calistir(
            psql, db, user,
            "TRUNCATE TABLE SKOR_CEKIRDEK_KODU, KAMPANYA_GUNLUK_SKOR, REKLAM_GRUBU_GUNLUK_METRIK, "
            "KAMPANYA_GUNLUK_METRIK, BILDIRIM_KUYRUGU, REKLAM, REKLAM_GRUBU, KAMPANYA, "
            "REKLAM_HESABI, PLATFORM, MARKA, ICE_DISA_AKTARIM_LOG, DEGISIKLIK_GECMISI, KULLANICI, "
            "SORGU_OLCUMU, HATALI_VERI_KONTROL, AKTARIM_HATASI, AKTARIM_CALISTIRMA, "
            "legacy_skor_gunluk, legacy_reklam_grubu_gunluk, legacy_kampanya_gunluk, legacy_kampanya_bilgi "
            "RESTART IDENTITY CASCADE; "
            "REFRESH MATERIALIZED VIEW mv_marka_platform_aylik;",
            "Tüm tablolar boşaltılıyor ve disk alanı geri kazanılıyor (--temizle)"
        )
        print("İşlem tamamlandı! Veritabanı içerisindeki tüm satırlar silindi ve disk alanı boşaltıldı.")
        return

    # Mod ayarları
    if args.mod == "hizli":
        marka_sayisi = 50
        hesap_sayisi = 200
        kampanya_sayisi = 1000
        grup_sayisi = 5000
        reklam_sayisi = 15000
        kampanya_gun = 180
        grup_gun = 180
    elif args.mod == "tam":
        marka_sayisi = 50
        hesap_sayisi = 200
        kampanya_sayisi = 5000
        grup_sayisi = 25000
        reklam_sayisi = 100000
        kampanya_gun = 730
        grup_gun = 730
    else:  # standart (FR-033 ve FR-042 >10M metrik satırı)
        marka_sayisi = args.marka_sayisi
        hesap_sayisi = 200
        kampanya_sayisi = args.kampanya_sayisi
        grup_sayisi = args.grup_sayisi
        reklam_sayisi = args.reklam_sayisi
        kampanya_gun = args.kampanya_gun
        grup_gun = args.grup_gun

    toplam_metrik_hedefi = (kampanya_sayisi * kampanya_gun) + (grup_sayisi * grup_gun)
    print("=" * 78)
    print("VTYS GRUP 10 - SENTETİK VERİ ÜRETİCİ VE HATA ENJEKSİYON MOTORU")
    print("=" * 78)
    print(f"  Çalışma Modu            : {args.mod.upper()} (Seed: {args.seed})")
    print(f"  Hedef Hiyerarşi         : {marka_sayisi} Marka -> {hesap_sayisi} Hesap -> "
          f"{kampanya_sayisi:,} Kampanya -> {grup_sayisi:,} Grup -> {reklam_sayisi:,} Reklam".replace(",", "."))
    print(f"  Hedef Günlük Metrik     : {toplam_metrik_hedefi:,} satır "
          f"({kampanya_sayisi * kampanya_gun:,} kampanya + {grup_sayisi * grup_gun:,} grup)".replace(",", "."))
    print(f"  Hedef Skor & Çekirdek   : {kampanya_sayisi * kampanya_gun:,} skor satırı + ~{kampanya_sayisi * kampanya_gun * 2:,} kod satırı".replace(",", "."))
    print("=" * 78)

    baslangic_ani = time.time()

    # 1. Tabloları temizle
    psql_calistir(
        psql, db, user,
        "TRUNCATE TABLE SKOR_CEKIRDEK_KODU, KAMPANYA_GUNLUK_SKOR, REKLAM_GRUBU_GUNLUK_METRIK, "
        "KAMPANYA_GUNLUK_METRIK, BILDIRIM_KUYRUGU, REKLAM, REKLAM_GRUBU, KAMPANYA, "
        "REKLAM_HESABI, PLATFORM, MARKA, ICE_DISA_AKTARIM_LOG, DEGISIKLIK_GECMISI, KULLANICI, "
        "SORGU_OLCUMU, HATALI_VERI_KONTROL, AKTARIM_HATASI, AKTARIM_CALISTIRMA, "
        "legacy_skor_gunluk, legacy_reklam_grubu_gunluk, legacy_kampanya_gunluk, legacy_kampanya_bilgi "
        "RESTART IDENTITY CASCADE;",
        "1/10 Mevcut tablolar temizleniyor (TRUNCATE)"
    )

    # 2. Kullanıcılar (4 ekip üyesi + test kullanıcıları; gerçek kurum e-postası kullanılmaz)
    kullanicilar = [
        (1, "kerem.ozerdem@example.test", "Kerem Rıza Özerdem", "google_sub_101", "Yönetici", "t"),
        (2, "ismail.sarihan@example.test", "İsmail Arda Sarıhan", "google_sub_102", "Yönetici", "t"),
        (3, "efe.yavas@example.test", "Efe Arda Yavaş", "google_sub_103", "Yönetici", "t"),
        (4, "muntasir.adam@example.test", "Muntasir Adam Mohamed Adam", "google_sub_104", "Yönetici", "t"),
        (5, "yonetici.demo@example.test", "Demo Yönetici (Firma Temsilcisi)", "google_sub_105", "Yönetici", "f"),
        (6, "uzman1@example.test", "Ayşe Yılmaz (Kampanya Uzmanı)", "google_sub_106", "Kullanıcı", "t"),
        (7, "uzman2@example.test", "Mehmet Kaya (Medya Planlama)", "google_sub_107", "Kullanıcı", "t"),
    ]
    copy_ile_yukle(
        psql, db, user,
        "KULLANICI (kullanici_id, eposta, ad_soyad, google_sub, rol, aktif)",
        (f"{u[0]}\t{u[1]}\t{u[2]}\t{u[3]}\t{u[4]}\t{u[5]}\n" for u in kullanicilar),
        "2/10 Kullanıcı ve Platform referans tabloları yükleniyor"
    )
    # COPY sabit id yazdığı için sayaç ilerlemez; ilk Google girişinde eklenen kullanıcı çakışmasın.
    psql_calistir(
        psql, db, user,
        "SELECT setval(pg_get_serial_sequence('kullanici', 'kullanici_id'), (SELECT MAX(kullanici_id) FROM KULLANICI));"
    )
    copy_ile_yukle(
        psql, db, user,
        "PLATFORM (platform_id, ad)",
        (f"{p[0]}\t{p[1]}\n" for p in PLATFORMLAR),
        ""
    )

    # 3. 50 Marka Üretimi (MARKA)
    markalar = []
    for m_id in range(1, marka_sayisi + 1):
        m_kod = f"MRK{m_id:04d}"
        m_ad = MARKA_ISIMLERI[m_id - 1] if m_id <= len(MARKA_ISIMLERI) else f"Marka_{m_id:03d}"
        markalar.append((m_id, m_kod, m_ad))

    copy_ile_yukle(
        psql, db, user,
        "MARKA (marka_id, marka_kodu, ad)",
        (f"{m[0]}\t{m[1]}\t{m[2]}\n" for m in markalar),
        "3/10 50 Marka (MARKA) yükleniyor"
    )

    # 4. 200 Reklam Hesabı Üretimi (REKLAM_HESABI)
    hesaplar = []
    para_birimleri = ["TRY", "TRY", "TRY", "USD", "EUR"]
    for h_id in range(1, hesap_sayisi + 1):
        m_id, m_kod, m_ad = markalar[(h_id - 1) % marka_sayisi]
        p_id, p_ad, p_kisa = PLATFORMLAR[(h_id - 1) % len(PLATFORMLAR)]
        h_kod = f"ACC_{p_kisa}_{h_id:04d}"
        h_ad = f"{m_ad} - {p_ad} Hesabı #{h_id}"
        pb = para_birimleri[h_id % len(para_birimleri)]
        hesaplar.append((h_id, m_id, p_id, h_kod, h_ad, pb, m_kod, m_ad, p_kisa))

    copy_ile_yukle(
        psql, db, user,
        "REKLAM_HESABI (hesap_id, marka_id, platform_id, hesap_kodu, ad, para_birimi)",
        (f"{h[0]}\t{h[1]}\t{h[2]}\t{h[3]}\t{h[4]}\t{h[5]}\n" for h in hesaplar),
        "4/10 200 Reklam Hesabı (REKLAM_HESABI) yükleniyor"
    )

    # 5. 5.000 Kampanya (KAMPANYA + legacy_kampanya_bilgi)
    kampanyalar = []
    kampanya_kod_listesi = []
    bas_tarih_baz = datetime.date.today() - datetime.timedelta(days=760)

    for k_id in range(1, kampanya_sayisi + 1):
        h = hesaplar[(k_id - 1) % hesap_sayisi]
        h_id, m_id, p_id, h_kod, h_ad, pb, m_kod, m_ad, p_kisa = h
        k_kod = f"CMP_{k_id:06d}"
        plat_k_kod = f"{p_kisa}_CMP_{100000 + k_id}"
        hedef = HEDEFLER[k_id % len(HEDEFLER)]
        strateji = TEKLIF_STRATEJILERI[k_id % len(TEKLIF_STRATEJILERI)]
        durum_yeni = DURUMLAR_YENI[k_id % len(DURUMLAR_YENI)]
        durum_eski = "ACTIVE" if durum_yeni == "Aktif" else "PAUSED"
        butce_turu_yeni = "GUNLUK" if k_id % 3 != 0 else "TOPLAM"
        butce_turu_eski = "DAILY" if butce_turu_yeni == "GUNLUK" else "LIFETIME"
        butce = round(rng.uniform(1500.0, 25000.0), 2) if butce_turu_yeni == "GUNLUK" else round(rng.uniform(50000.0, 500000.0), 2)
        k_ad = f"{m_ad} {p_kisa} {hedef.title()} Kampanyası #{k_id}"
        bas_t = bas_tarih_baz + datetime.timedelta(days=(k_id % 30))
        bit_t = "\\N" if durum_yeni == "Aktif" else (datetime.date.today() + datetime.timedelta(days=30)).isoformat()

        kampanyalar.append((
            k_id, h_id, k_kod, plat_k_kod, k_ad, hedef, strateji,
            durum_yeni, bas_t.isoformat(), bit_t, f"{butce:.2f}", butce_turu_yeni,
            h_kod, m_kod, m_ad, p_kisa, durum_eski, butce_turu_eski
        ))
        kampanya_kod_listesi.append(k_kod)

    copy_ile_yukle(
        psql, db, user,
        "KAMPANYA (kampanya_id, hesap_id, kampanya_kodu, platform_kampanya_kodu, kampanya_adi, "
        "hedef, teklif_stratejisi, durum, baslangic_tarihi, bitis_tarihi, butce, butce_turu)",
        (f"{k[0]}\t{k[1]}\t{k[2]}\t{k[3]}\t{k[4]}\t{k[5]}\t{k[6]}\t{k[7]}\t{k[8]}\t{k[9]}\t{k[10]}\t{k[11]}\n"
         for k in kampanyalar),
        f"5/10 {kampanya_sayisi:,} Kampanya (KAMPANYA & legacy_kampanya_bilgi) yükleniyor".replace(",", ".")
    )

    copy_ile_yukle(
        psql, db, user,
        "legacy_kampanya_bilgi (hesap_kodu, marka_kodu, ulke_kodu, kaynak_platform, kampanya_kodu, "
        "platform_kampanya_kodu, kampanya_adi, baslangic_tarihi, bitis_tarihi, durum, butce, butce_turu, "
        "butceleme_seviyesi, hedef, teklif_stratejisi_turu)",
        (f"{k[12]}\t{k[13]}\tTR\t{k[15]}\t{k[2]}\t{k[3]}\t{k[4]}\t{k[8]}\t{k[9]}\t{k[16]}\t{k[10]}\t{k[17]}\tCAMPAIGN\t{k[5]}\t{k[6]}\n"
         for k in kampanyalar),
        ""
    )

    # 6. 25.000 Reklam Grubu ve 100.000 Reklam
    def grup_uretici():
        for g_id in range(1, grup_sayisi + 1):
            k_id = ((g_id - 1) % kampanya_sayisi) + 1
            plat_g_kod = f"ADGRP_{200000 + g_id}"
            g_ad = f"Reklam Grubu #{g_id} (Kmp {k_id})"
            durum = "Aktif" if g_id % 5 != 0 else "Duraklatıldı"
            max_teklif = f"{rng.uniform(2.50, 45.00):.2f}"
            yield f"{g_id}\t{k_id}\t{plat_g_kod}\t{g_ad}\t{durum}\t{max_teklif}\n"

    copy_ile_yukle(
        psql, db, user,
        "REKLAM_GRUBU (reklam_grubu_id, kampanya_id, platform_reklam_grubu_kodu, ad, durum, max_teklif)",
        grup_uretici(),
        f"6/10 {grup_sayisi:,} Reklam Grubu ve {reklam_sayisi:,} Reklam yükleniyor".replace(",", ".")
    )

    def reklam_uretici():
        for r_id in range(1, reklam_sayisi + 1):
            g_id = ((r_id - 1) % grup_sayisi) + 1
            plat_r_kod = f"AD_{500000 + r_id}"
            r_ad = f"Kreatif Reklam #{r_id}"
            fmt = REKLAM_FORMATLARI[r_id % len(REKLAM_FORMATLARI)]
            durum = "Aktif" if r_id % 6 != 0 else "Duraklatıldı"
            url = f"https://www.adin.ai/kampanya/{g_id}/reklam/{r_id}"
            yield f"{r_id}\t{g_id}\t{plat_r_kod}\t{r_ad}\t{fmt}\t{durum}\t{url}\n"

    copy_ile_yukle(
        psql, db, user,
        "REKLAM (reklam_id, reklam_grubu_id, platform_reklam_kodu, ad, format, durum, hedef_url)",
        reklam_uretici(),
        ""
    )

    # 7. Yüksek Hacimli Zaman Serisi Metriklerinin Üretimi (KAMPANYA_GUNLUK_METRIK & REKLAM_GRUBU_GUNLUK_METRIK)
    # PostgreSQL'in yerleşik C motoru üzerinde deterministik setseed() ile saniyede ~500.000 satır hızında üretilir.
    pg_seed = ((args.seed % 100000) / 100000.0)
    sql_kampanya_metrik = f"""
    SET app.skip_budget_trigger = 'on';
    SELECT setseed({pg_seed});
    INSERT INTO KAMPANYA_GUNLUK_METRIK (
        kampanya_id, veri_tarihi, gosterim, tiklama, erisim, maliyet, donusum, donusum_degeri, kaynak
    )
    SELECT
        k.kampanya_id,
        d.dt::date AS veri_tarihi,
        g.gosterim,
        g.tiklama,
        GREATEST(g.tiklama, (g.gosterim * 0.72)::bigint) AS erisim,
        ROUND((g.tiklama * (1.85 + ( (k.kampanya_id % 7) * 0.45 )))::numeric, 2) AS maliyet,
        (g.tiklama * 0.04)::int AS donusum,
        ROUND(((g.tiklama * 0.04)::int * (180.0 + (k.kampanya_id % 10) * 25.0))::numeric, 2) AS donusum_degeri,
        'LEGACY_AKTARIM'
    FROM KAMPANYA k
    CROSS JOIN generate_series(
        CURRENT_DATE - INTERVAL '{kampanya_gun} days',
        CURRENT_DATE - INTERVAL '1 day',
        INTERVAL '1 day'
    ) AS d(dt)
    CROSS JOIN LATERAL (
        SELECT
            -- FR-034: Hafta sonu (Cumartesi=6, Pazar=0) trafiği %30 düşer
            (
                (1200 + (k.kampanya_id % 40) * 150 + (( EXTRACT(DOY FROM d.dt)::int * 37 + k.kampanya_id * 13 ) % 1800))
                * CASE WHEN EXTRACT(DOW FROM d.dt) IN (0, 6) THEN 0.70 ELSE 1.00 END
            )::bigint AS gosterim,
            (
                (35 + (k.kampanya_id % 40) * 4 + (( EXTRACT(DOY FROM d.dt)::int * 19 + k.kampanya_id * 7 ) % 65))
                * CASE WHEN EXTRACT(DOW FROM d.dt) IN (0, 6) THEN 0.70 ELSE 1.00 END
            )::bigint AS tiklama
    ) g;
    """
    psql_calistir(
        psql, db, user, sql_kampanya_metrik,
        f"7/10 {kampanya_sayisi * kampanya_gun:,} satır KAMPANYA_GUNLUK_METRIK (hafta sonu dalgalanmalı) üretiliyor".replace(",", ".")
    )

    sql_grup_metrik = f"""
    INSERT INTO REKLAM_GRUBU_GUNLUK_METRIK (
        reklam_grubu_id, veri_tarihi, gosterim, tiklama, maliyet, donusum, donusum_degeri, kaynak
    )
    SELECT
        rg.reklam_grubu_id,
        d.dt::date AS veri_tarihi,
        g.gosterim,
        g.tiklama,
        ROUND((g.tiklama * (1.85 + ( (rg.kampanya_id % 7) * 0.45 )))::numeric, 2) AS maliyet,
        (g.tiklama * 0.04)::int AS donusum,
        ROUND(((g.tiklama * 0.04)::int * (180.0 + (rg.kampanya_id % 10) * 25.0))::numeric, 2) AS donusum_degeri,
        'LEGACY_AKTARIM'
    FROM REKLAM_GRUBU rg
    CROSS JOIN generate_series(
        CURRENT_DATE - INTERVAL '{grup_gun} days',
        CURRENT_DATE - INTERVAL '1 day',
        INTERVAL '1 day'
    ) AS d(dt)
    CROSS JOIN LATERAL (
        SELECT
            (
                (240 + (rg.reklam_grubu_id % 30) * 25 + (( EXTRACT(DOY FROM d.dt)::int * 29 + rg.reklam_grubu_id * 11 ) % 320))
                * CASE WHEN EXTRACT(DOW FROM d.dt) IN (0, 6) THEN 0.70 ELSE 1.00 END
            )::bigint AS gosterim,
            (
                (7 + (rg.reklam_grubu_id % 30) * 1 + (( EXTRACT(DOY FROM d.dt)::int * 17 + rg.reklam_grubu_id * 5 ) % 14))
                * CASE WHEN EXTRACT(DOW FROM d.dt) IN (0, 6) THEN 0.70 ELSE 1.00 END
            )::bigint AS tiklama
    ) g;
    """
    psql_calistir(
        psql, db, user, sql_grup_metrik,
        f"8/10 {grup_sayisi * grup_gun:,} satır REKLAM_GRUBU_GUNLUK_METRIK üretiliyor".replace(",", ".")
    )

    # 8. KAMPANYA_GUNLUK_SKOR ve SKOR_CEKIRDEK_KODU (1NF ayrıştırmalı)
    sql_skor_ve_kod = f"""
    INSERT INTO KAMPANYA_GUNLUK_SKOR (
        kampanya_id, veri_tarihi, farkindalik_skoru, degerlendirme_skoru,
        donusum_skoru, medya_skoru, kreatif_skoru, etkinlik_skoru
    )
    SELECT
        kgm.kampanya_id,
        kgm.veri_tarihi,
        (55 + (kgm.kampanya_id + EXTRACT(DOY FROM kgm.veri_tarihi)::int) % 42)::smallint,
        (50 + (kgm.kampanya_id * 3 + EXTRACT(DOY FROM kgm.veri_tarihi)::int) % 45)::smallint,
        (45 + (kgm.kampanya_id * 7 + EXTRACT(DOY FROM kgm.veri_tarihi)::int) % 50)::smallint,
        (60 + (kgm.kampanya_id * 2 + EXTRACT(DOY FROM kgm.veri_tarihi)::int) % 38)::smallint,
        (52 + (kgm.kampanya_id * 5 + EXTRACT(DOY FROM kgm.veri_tarihi)::int) % 44)::smallint,
        (58 + (kgm.kampanya_id * 4 + EXTRACT(DOY FROM kgm.veri_tarihi)::int) % 40)::smallint
    FROM KAMPANYA_GUNLUK_METRIK kgm;

    INSERT INTO SKOR_CEKIRDEK_KODU (kampanya_id, veri_tarihi, cekirdek_kodu)
    SELECT
        ks.kampanya_id,
        ks.veri_tarihi,
        unnest(ARRAY[
            'CORE_CTR_HIGH',
            CASE WHEN ks.kampanya_id % 2 = 0 THEN 'CORE_PIXEL_OK' ELSE 'CORE_BUDGET_OPT' END
        ])
    FROM KAMPANYA_GUNLUK_SKOR ks;
    """
    psql_calistir(
        psql, db, user, sql_skor_ve_kod,
        f"9/10 KAMPANYA_GUNLUK_SKOR ({kampanya_sayisi * kampanya_gun:,} satır) ve SKOR_CEKIRDEK_KODU (1NF) üretiliyor".replace(",", ".")
    )

    # 9. Eski Yapı (legacy_*) Tablolarının Doldurulması + 4 HATA TÜRÜ ENJEKSİYONU (FR-031 - FR-041)
    sql_legacy_ve_hatalar = f"""
    -- A) Temiz verilerin legacy_kampanya_gunluk tablosuna kopyalanması (türetilmiş oranlarla birlikte)
    INSERT INTO legacy_kampanya_gunluk (
        kampanya_kodu, veri_tarihi, maliyet, gosterim, tiklama, erisim, donusum, donusum_degeri,
        tiklama_basi_maliyet, tiklama_orani, bin_gosterim_maliyeti, donusum_orani
    )
    SELECT
        k.kampanya_kodu,
        kgm.veri_tarihi,
        kgm.maliyet::double precision,
        kgm.gosterim,
        kgm.tiklama,
        kgm.erisim,
        kgm.donusum,
        kgm.donusum_degeri::double precision,
        (kgm.maliyet / NULLIF(kgm.tiklama, 0))::double precision,
        (kgm.tiklama::double precision / NULLIF(kgm.gosterim, 0)::double precision) * 100.0,
        (kgm.maliyet::double precision / NULLIF(kgm.gosterim, 0)::double precision) * 1000.0,
        (kgm.donusum::double precision / NULLIF(kgm.tiklama, 0)::double precision) * 100.0
    FROM KAMPANYA_GUNLUK_METRIK kgm
    JOIN KAMPANYA k ON kgm.kampanya_id = k.kampanya_id;

    -- B) legacy_reklam_grubu_gunluk tablosunun doldurulması
    INSERT INTO legacy_reklam_grubu_gunluk (
        reklam_grubu_kodu, kampanya_kodu, reklam_grubu_adi, max_teklif, durum,
        veri_tarihi, maliyet, gosterim, tiklama, donusum, donusum_degeri,
        tiklama_basi_maliyet, tiklama_orani
    )
    SELECT
        rg.platform_reklam_grubu_kodu,
        k.kampanya_kodu,
        rg.ad,
        rg.max_teklif::double precision,
        'ACTIVE',
        rggm.veri_tarihi,
        rggm.maliyet::double precision,
        rggm.gosterim,
        rggm.tiklama,
        rggm.donusum,
        rggm.donusum_degeri::double precision,
        (rggm.maliyet / NULLIF(rggm.tiklama, 0))::double precision,
        (rggm.tiklama::double precision / NULLIF(rggm.gosterim, 0)::double precision) * 100.0
    FROM REKLAM_GRUBU_GUNLUK_METRIK rggm
    JOIN REKLAM_GRUBU rg ON rggm.reklam_grubu_id = rg.reklam_grubu_id
    JOIN KAMPANYA k ON rg.kampanya_id = k.kampanya_id;

    -- C) legacy_skor_gunluk tablosunun 1NF/2NF/3NF ihlalli olarak doldurulması (FR-035)
    INSERT INTO legacy_skor_gunluk (
        kampanya_kodu, tarih, marka_kodu, kampanya_metni, marka_adi,
        farkindalik_skoru, degerlendirme_skoru, donusum_skoru,
        medya_skoru, kreatif_skoru, etkinlik_skoru, cekirdek_kodlari
    )
    SELECT
        k.kampanya_kodu,
        ks.veri_tarihi::text,
        m.marka_kodu,
        k.kampanya_adi,        -- 2NF İhlali: her satırda kampanya metni tekrarı
        m.ad,                  -- 3NF İhlali: her satırda marka adı tekrarı
        ks.farkindalik_skoru,
        ks.degerlendirme_skoru,
        ks.donusum_skoru,
        ks.medya_skoru,
        ks.kreatif_skoru,
        ks.etkinlik_skoru,
        -- 1NF İhlali: tek alanda virgülle ayrılmış çoklu kod listesi
        'CORE_CTR_HIGH,' || CASE WHEN ks.kampanya_id % 2 = 0 THEN 'CORE_PIXEL_OK' ELSE 'CORE_BUDGET_OPT' END
    FROM KAMPANYA_GUNLUK_SKOR ks
    JOIN KAMPANYA k ON ks.kampanya_id = k.kampanya_id
    JOIN REKLAM_HESABI rh ON k.hesap_id = rh.hesap_id
    JOIN MARKA m ON rh.marka_id = m.marka_id;

    -- ==========================================================================
    -- D) BİLEREK ENJEKTE EDİLEN 4 HATA TÜRÜ (FR-036 - FR-041)
    -- ==========================================================================

    -- TİP 1 HATA (FR-037): Negatif harcama veya negatif tıklama (250 kampanya + 250 grup = 500 satır)
    UPDATE legacy_kampanya_gunluk
    SET maliyet = -250.75, tiklama = -15
    WHERE veri_tarihi = CURRENT_DATE - INTERVAL '5 days'
      AND kampanya_kodu IN (SELECT kampanya_kodu FROM KAMPANYA ORDER BY kampanya_id LIMIT 250);

    UPDATE legacy_reklam_grubu_gunluk
    SET maliyet = -85.40, tiklama = -5
    WHERE veri_tarihi = CURRENT_DATE - INTERVAL '5 days'
      AND reklam_grubu_kodu IN (SELECT platform_reklam_grubu_kodu FROM REKLAM_GRUBU ORDER BY reklam_grubu_id LIMIT 250);

    -- TİP 2 HATA (FR-038): Tıklama sayısı > Gösterim sayısı (250 kampanya + 250 grup = 500 satır)
    UPDATE legacy_kampanya_gunluk
    SET gosterim = 300, tiklama = 2450
    WHERE veri_tarihi = CURRENT_DATE - INTERVAL '10 days'
      AND kampanya_kodu IN (SELECT kampanya_kodu FROM KAMPANYA ORDER BY kampanya_id OFFSET 250 LIMIT 250);

    UPDATE legacy_reklam_grubu_gunluk
    SET gosterim = 120, tiklama = 980
    WHERE veri_tarihi = CURRENT_DATE - INTERVAL '10 days'
      AND reklam_grubu_kodu IN (SELECT platform_reklam_grubu_kodu FROM REKLAM_GRUBU ORDER BY reklam_grubu_id OFFSET 250 LIMIT 250);

    -- TİP 3 HATA (FR-039): Tanımı olmayan (yetim / orphan) kampanya_kodu (200 metrik + 100 skor = 300 satır)
    INSERT INTO legacy_kampanya_gunluk (
        kampanya_kodu, veri_tarihi, maliyet, gosterim, tiklama, erisim, donusum, donusum_degeri
    )
    SELECT
        'GHOST_CMP_' || LPAD(i::text, 4, '0'),
        CURRENT_DATE - INTERVAL '3 days',
        450.00, 12000, 340, 9000, 12, 3600.00
    FROM generate_series(1, 200) AS s(i);

    INSERT INTO legacy_skor_gunluk (
        kampanya_kodu, tarih, marka_kodu, kampanya_metni, marka_adi,
        farkindalik_skoru, degerlendirme_skoru, donusum_skoru,
        medya_skoru, kreatif_skoru, etkinlik_skoru, cekirdek_kodlari
    )
    SELECT
        'GHOST_CMP_' || LPAD(i::text, 4, '0'),
        (CURRENT_DATE - INTERVAL '3 days')::date::text,
        'MRK9999', 'Tanımsız Hayalet Kampanya', 'Tanımsız Marka',
        70, 65, 60, 75, 68, 72, 'CORE_CTR_HIGH,CORE_GHOST'
    FROM generate_series(1, 100) AS s(i);

    -- E) HATALI_VERI_KONTROL Tablosuna Enjekte Edilen Tüm Hataların Kaydedilmesi (FR-041)
    INSERT INTO HATALI_VERI_KONTROL (kaynak_tablo, hata_turu, adet, seed_degeri) VALUES
        ('legacy_kampanya_gunluk',      'TIP1_NEGATIF_DEGER',     250, {args.seed}),
        ('legacy_reklam_grubu_gunluk',  'TIP1_NEGATIF_DEGER',     250, {args.seed}),
        ('legacy_kampanya_gunluk',      'TIP2_TIKLAMA_ASIMI',     250, {args.seed}),
        ('legacy_reklam_grubu_gunluk',  'TIP2_TIKLAMA_ASIMI',     250, {args.seed}),
        ('legacy_kampanya_gunluk',      'TIP3_TANIMSIZ_KAMPANYA', 200, {args.seed}),
        ('legacy_skor_gunluk',          'TIP3_TANIMSIZ_KAMPANYA', 100, {args.seed}),
        ('ornek_csv_yukleme_hatali.csv','TIP4_CSV_TEKRAR_KAYIT',  150, {args.seed}),
        ('ornek_csv_yukleme_hatali.csv','TIP1_VE_TIP2_CSV_HATASI', 50, {args.seed});

    -- F) Materialized View Tazeleme (FR-076) ve İstatistik Güncelleme
    REFRESH MATERIALIZED VIEW mv_marka_platform_aylik;
    """
    psql_calistir(
        psql, db, user, sql_legacy_ve_hatalar,
        "10/10 Legacy simülasyon tabloları, 4 Hata Türü enjeksiyonu ve Materialized View hazırlanıyor"
    )

    # Tip 4 Hata (FR-040) için CSV dosyasını oluştur
    csv_yolu = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ornek_csv_yukleme_hatali.csv")
    hatali_csv_olustur(csv_yolu, kampanya_kod_listesi, args.seed)
    print(f"  -> [FR-040 / FR-091] Hatalı ve tekrarlı test CSV dosyası üretildi: {csv_yolu}")

    # Eğer --sadece-legacy seçildiyse (Saklı Yordam / ETL aktarım testi için),
    # legacy_* ve HATALI_VERI_KONTROL tablolarını dolu bırakıp yeni 3NF hedef tabloları boşalt
    if args.sadece_legacy:
        psql_calistir(
            psql, db, user,
            "TRUNCATE TABLE SKOR_CEKIRDEK_KODU, KAMPANYA_GUNLUK_SKOR, REKLAM_GRUBU_GUNLUK_METRIK, "
            "KAMPANYA_GUNLUK_METRIK, BILDIRIM_KUYRUGU, DEGISIKLIK_GECMISI, REKLAM, REKLAM_GRUBU, KAMPANYA, "
            "REKLAM_HESABI, PLATFORM, MARKA RESTART IDENTITY CASCADE; "
            "REFRESH MATERIALIZED VIEW mv_marka_platform_aylik;",
            "Ek Adım (--sadece-legacy): Saklı yordam testi için yeni 3NF tablolar boşaltılıyor"
        )

    toplam_sure = time.time() - baslangic_ani
    print("=" * 78)
    print(f"TÜM VERİ ÜRETİMİ BAŞARIYLA TAMAMLANDI! (Toplam Süre: {toplam_sure:.1f} saniye)")
    print("=" * 78)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="VTYS Grup 10 - Parametrik Sentetik Veri Üretici")
    parser.add_argument("--mod", choices=["hizli", "standart", "tam"], default="standart",
                        help="Üretim ölçeği: hizli (~1.2M), standart (>11M metrik - varsayılan), tam (~22M metrik)")
    parser.add_argument("--sadece-legacy", action="store_true",
                        help="Sadece legacy_* ve HATALI_VERI_KONTROL tablolarını dolu bırakır; yeni 3NF tabloları saklı yordam (ETL) testi için boş bırakır.")
    parser.add_argument("--temizle", action="store_true",
                        help="Tüm tablolardaki verileri siler ve veritabanının diskte kapladığı alanı anında boşaltır.")
    parser.add_argument("--seed", type=int, default=202610, help="Rastgelelik tohum (seed) değeri (FR-041)")
    parser.add_argument("--marka-sayisi", type=int, default=50, help="Marka sayısı (Varsayılan: 50)")
    parser.add_argument("--kampanya-sayisi", type=int, default=5000, help="Kampanya sayısı (Varsayılan: 5000)")
    parser.add_argument("--grup-sayisi", type=int, default=25000, help="Reklam grubu sayısı (Varsayılan: 25000)")
    parser.add_argument("--reklam-sayisi", type=int, default=100000, help="Reklam sayısı (Varsayılan: 100000)")
    parser.add_argument("--kampanya-gun", type=int, default=730, help="Kampanya metrik gün sayısı (Varsayılan: 730)")
    parser.add_argument("--grup-gun", type=int, default=300, help="Reklam grubu metrik gün sayısı (Varsayılan: 300)")
    parser.add_argument("--db", type=str, default="vtys_proje", help="PostgreSQL veritabanı adı")
    parser.add_argument("--user", type=str, default="postgres", help="PostgreSQL kullanıcı adı")
    parser.add_argument("--psql", type=str, default=VARSAYILAN_PSQL, help="psql.exe tam dosya yolu")
    args = parser.parse_args()
    ana_üretim(args)

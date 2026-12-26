# -*- coding: utf-8 -*-
"""
Bütçe Aşımı Bildirim Kuyruğu ve SMTP E-Posta Gönderim Servisi (FR-066, FR-086, FR-087).

Akış:
  1) KAMPANYA_GUNLUK_METRIK tablosuna bütçeyi aşan harcama yazıldığında PostgreSQL
     trg_butce_asimi_bildirim tetikleyicisi BILDIRIM_KUYRUGU tablosuna 'BEKLIYOR'
     durumunda bir kayıt ekler.
  2) Yönetici panelinden "Bekleyenleri E-Posta Gönder" çağrıldığında (POST /api/bildirimler/gonder)
     bekleyen kayıtlar gerçek SMTP sunucusu (ör. Gmail App Password) üzerinden yetkili
     yönetici adreslerine gönderilir ve durumları 'GONDERILDI' olarak güncellenir.
"""

import datetime
import os
import smtplib
from email.message import EmailMessage
from email.utils import formatdate

from flask import Blueprint, jsonify
from psycopg2.extras import RealDictCursor

SMTP_HOST = os.environ.get("SMTP_HOST", "smtp.gmail.com").strip()
SMTP_PORT = int(os.environ.get("SMTP_PORT", "587"))
SMTP_USER = os.environ.get("SMTP_USER", "").strip()
SMTP_PASS = os.environ.get("SMTP_PASS", "").strip()
DASHBOARD_URL = os.environ.get("DASHBOARD_URL", "http://localhost:5173").strip()

# Test / kurumsal sahte alan adlarına yanlışlıkla gerçek e-posta gönderilmesini engeller.
ENGEL_ALANLAR = ("@example.test", "@adin.ai", "@ajans.com")

bp = Blueprint("bildirim", __name__, url_prefix="/api/bildirimler")
_get_conn = None


def smtp_hazir_mi():
    return bool(SMTP_USER and SMTP_PASS)


def _guvenli_eposta(adres):
    a = (adres or "").strip().lower()
    return bool(a and "@" in a and not any(a.endswith(ek) for ek in ENGEL_ALANLAR))


def _alicilari_bul(cur):
    """Önce .env BILDIRIM_ALICILAR, yoksa KULLANICI tablosundaki aktif Yönetici adreslerini döner."""
    env_raw = os.environ.get("BILDIRIM_ALICILAR", "").strip()
    if env_raw:
        return [e.strip() for e in env_raw.split(",") if _guvenli_eposta(e)]

    cur.execute(
        """
        SELECT eposta
          FROM public.kullanici
         WHERE aktif = TRUE AND rol = 'Yönetici'
         ORDER BY kullanici_id;
        """
    )
    alicilar = [r["eposta"].strip() for r in cur.fetchall() if _guvenli_eposta(r["eposta"])]
    if not alicilar and _guvenli_eposta(SMTP_USER):
        alicilar = [SMTP_USER]
    return alicilar


def kur(app, get_conn):
    global _get_conn
    _get_conn = get_conn
    app.register_blueprint(bp)


@bp.get("")
def bildirimleri_listele():
    with _get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            """
            SELECT
                b.bildirim_id,
                b.kampanya_id,
                trim(k.kampanya_kodu) AS kampanya_kodu,
                k.kampanya_adi,
                k.butce_turu,
                m.ad AS marka_adi,
                p.ad AS platform_adi,
                b.veri_tarihi,
                b.butce,
                b.gerceklesen_maliyet,
                b.gonderim_durumu,
                b.olusturma_zamani
            FROM public.bildirim_kuyrugu b
            JOIN public.kampanya k ON k.kampanya_id = b.kampanya_id
            JOIN public.reklam_hesabi rh ON rh.hesap_id = k.hesap_id
            JOIN public.marka m ON m.marka_id = rh.marka_id
            JOIN public.platform p ON p.platform_id = rh.platform_id
            ORDER BY b.bildirim_id DESC
            LIMIT 25;
            """
        )
        rows = cur.fetchall()
        cur.execute("SELECT COUNT(*) AS cnt FROM public.bildirim_kuyrugu WHERE gonderim_durumu = 'BEKLIYOR';")
        toplam_bekleyen = int(cur.fetchone()["cnt"])
        alicilar = _alicilari_bul(cur)

    kayitlar = []
    for r in rows:
        butce = float(r["butce"])
        gercek = float(r["gerceklesen_maliyet"])
        asim_yuzde = round(((gercek - butce) / butce) * 100.0, 1) if butce else 0.0
        kayitlar.append({
            "bildirim_id": int(r["bildirim_id"]),
            "kampanya_id": int(r["kampanya_id"]),
            "kampanya_kodu": r["kampanya_kodu"],
            "kampanya_adi": r["kampanya_adi"],
            "butce_turu": r["butce_turu"],
            "marka_adi": r["marka_adi"],
            "platform_adi": r["platform_adi"],
            "veri_tarihi": r["veri_tarihi"].isoformat() if r["veri_tarihi"] else "",
            "butce": round(butce, 2),
            "gerceklesen_maliyet": round(gercek, 2),
            "asim_yuzde": asim_yuzde,
            "gonderim_durumu": r["gonderim_durumu"],
            "olusturma_zamani": r["olusturma_zamani"].strftime("%Y-%m-%d %H:%M:%S") if r["olusturma_zamani"] else "",
        })

    return jsonify({
        "kayitlar": kayitlar,
        "bekleyen_sayisi": toplam_bekleyen,
        "smtp_aktif": smtp_hazir_mi(),
        "smtp_kullanici": SMTP_USER or None,
        "alicilar": alicilar,
        "kaynak_mod": "postgresql",
    })


@bp.post("/test-tetikle")
def test_butce_asimi_tetikle():
    """Aktif bir GUNLUK kampanyaya bütçeyi aşan tek satır metrik ekleyip trg_butce_asimi_bildirim'i canlı tetikler."""
    bugun = datetime.date.today()
    with _get_conn() as conn:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            # Bugün için henüz bildirimi olmayan aktif bir GUNLUK kampanya seç
            cur.execute(
                """
                SELECT k.kampanya_id, trim(k.kampanya_kodu) AS kampanya_kodu,
                       k.kampanya_adi, k.butce, k.baslangic_tarihi, k.bitis_tarihi
                  FROM public.kampanya k
                 WHERE k.durum = 'Aktif'
                   AND k.butce_turu IN ('GUNLUK', 'DAILY')
                   AND k.butce > 0
                   AND k.baslangic_tarihi <= %s
                   AND (k.bitis_tarihi IS NULL OR k.bitis_tarihi >= %s)
                   AND NOT EXISTS (
                       SELECT 1 FROM public.bildirim_kuyrugu b
                        WHERE b.kampanya_id = k.kampanya_id AND b.veri_tarihi = %s
                   )
                 ORDER BY k.kampanya_id
                 LIMIT 1;
                """,
                (bugun, bugun, bugun),
            )
            k = cur.fetchone()
            if not k:
                return jsonify({"hata": "Test için uygun aktif günlük kampanya bulunamadı."}), 404

            yeni_maliyet = round(float(k["butce"]) * 1.25, 2)
            # Trigger'ın kesinlikle devrede olduğundan emin ol
            cur.execute("SET LOCAL app.skip_budget_trigger = 'off';")
            cur.execute(
                """
                INSERT INTO public.kampanya_gunluk_metrik (
                    kampanya_id, veri_tarihi, gosterim, tiklama, erisim,
                    maliyet, donusum, donusum_degeri, kaynak
                ) VALUES (%s, %s, 25000, 950, 21000, %s, 45, %s, 'TRIGGER_TEST')
                ON CONFLICT (kampanya_id, veri_tarihi) DO UPDATE SET
                    maliyet = EXCLUDED.maliyet,
                    kaynak  = EXCLUDED.kaynak;
                """,
                (k["kampanya_id"], bugun, yeni_maliyet, round(yeni_maliyet * 2.4, 2)),
            )

            cur.execute(
                """
                SELECT bildirim_id, gonderim_durumu
                  FROM public.bildirim_kuyrugu
                 WHERE kampanya_id = %s AND veri_tarihi = %s
                 ORDER BY bildirim_id DESC LIMIT 1;
                """,
                (k["kampanya_id"], bugun),
            )
            b = cur.fetchone()
        conn.commit()

    return jsonify({
        "ok": True,
        "bildirim_id": int(b["bildirim_id"]) if b else None,
        "kampanya_kodu": k["kampanya_kodu"],
        "kampanya_adi": k["kampanya_adi"],
        "butce": float(k["butce"]),
        "gerceklesen_maliyet": yeni_maliyet,
        "veri_tarihi": bugun.isoformat(),
    })


def _mesaj_olustur(alicilar, konu, govde):
    msg = EmailMessage()
    msg["From"] = SMTP_USER
    msg["To"] = ", ".join(alicilar)
    msg["Subject"] = konu
    msg["Date"] = formatdate(localtime=True)
    msg.set_content(govde)
    return msg


def _smtp_baglan():
    if SMTP_PORT == 465:
        srv = smtplib.SMTP_SSL(SMTP_HOST, SMTP_PORT, timeout=15)
        srv.login(SMTP_USER, SMTP_PASS)
        return srv
    srv = smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=15)
    srv.ehlo()
    srv.starttls()
    srv.ehlo()
    srv.login(SMTP_USER, SMTP_PASS)
    return srv


@bp.post("/gonder")
def bekleyenleri_gonder():
    """BILDIRIM_KUYRUGU içindeki tüm 'BEKLIYOR' kayıtlarını SMTP üzerinden e-posta ile gönderir."""
    if not smtp_hazir_mi():
        return jsonify({
            "hata": "SMTP ayarları tanımlı değil. backend/.env dosyasına SMTP_USER ve SMTP_PASS (Gmail App Password) ekleyin."
        }), 503

    with _get_conn() as conn:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            alicilar = _alicilari_bul(cur)
            if not alicilar:
                return jsonify({
                    "hata": "Geçerli yönetici alıcı e-postası bulunamadı. backend/.env içinde BILDIRIM_ALICILAR tanımlayın."
                }), 400

            cur.execute(
                """
                SELECT
                    b.bildirim_id,
                    trim(k.kampanya_kodu) AS kampanya_kodu,
                    k.kampanya_adi,
                    k.butce_turu,
                    m.ad AS marka_adi,
                    p.ad AS platform_adi,
                    b.veri_tarihi,
                    b.butce,
                    b.gerceklesen_maliyet
                FROM public.bildirim_kuyrugu b
                JOIN public.kampanya k ON k.kampanya_id = b.kampanya_id
                JOIN public.reklam_hesabi rh ON rh.hesap_id = k.hesap_id
                JOIN public.marka m ON m.marka_id = rh.marka_id
                JOIN public.platform p ON p.platform_id = rh.platform_id
                WHERE b.gonderim_durumu = 'BEKLIYOR'
                ORDER BY b.bildirim_id DESC
                LIMIT 3;
                """
            )
            bekleyenler = cur.fetchall()

            if not bekleyenler:
                return jsonify({"ok": True, "gonderilen": 0, "hatali": 0, "alicilar": alicilar, "mesaj": "Gönderilecek bekleyen bildirim yok."})

            gonderilen = 0
            hatali = 0
            son_hata = None

            try:
                srv = _smtp_baglan()
            except Exception as exc:
                return jsonify({
                    "ok": False,
                    "gonderilen": 0,
                    "hatali": len(bekleyenler),
                    "alicilar": alicilar,
                    "hata_detay": str(exc),
                }), 502

            with srv:
                for r in bekleyenler:
                    butce = float(r["butce"])
                    gercek = float(r["gerceklesen_maliyet"])
                    asim_tl = gercek - butce
                    asim_yuzde = ((gercek - butce) / butce) * 100.0 if butce else 0.0
                    konu = f"[ADIN.AI Bütçe Aşımı Uyarısı] {r['kampanya_adi']} ({r['marka_adi']})"
                    govde = (
                        "ADIN.AI Kampanya Analitiği - Otomatik Bütçe Aşımı Bildirimi\n"
                        "===========================================================\n\n"
                        f"Bildirim No       : #{r['bildirim_id']}\n"
                        f"Marka / Platform  : {r['marka_adi']} / {r['platform_adi']}\n"
                        f"Kampanya          : {r['kampanya_adi']} ({r['kampanya_kodu']})\n"
                        f"Veri Tarihi       : {r['veri_tarihi']}\n"
                        f"Bütçe Türü        : {r['butce_turu']}\n"
                        f"Tanımlı Bütçe     : {butce:,.2f} TL\n"
                        f"Gerçekleşen Maliyet: {gercek:,.2f} TL\n"
                        f"Aşım Tutarı       : +{asim_tl:,.2f} TL (+%{asim_yuzde:.1f})\n\n"
                        f"Dashboard Bağlantısı: {DASHBOARD_URL}\n\n"
                        "Bu bildirim PostgreSQL trg_butce_asimi_bildirim tetikleyicisi ve\n"
                        "BILDIRIM_KUYRUGU tablosu üzerinden otomatik oluşturulmuştur (FR-066, FR-086).\n"
                    )
                    try:
                        srv.send_message(_mesaj_olustur(alicilar, konu, govde))
                        cur.execute(
                            "UPDATE public.bildirim_kuyrugu SET gonderim_durumu = 'GONDERILDI' WHERE bildirim_id = %s;",
                            (r["bildirim_id"],),
                        )
                        gonderilen += 1
                    except Exception as exc:
                        son_hata = str(exc)
                        cur.execute(
                            "UPDATE public.bildirim_kuyrugu SET gonderim_durumu = 'HATA' WHERE bildirim_id = %s;",
                            (r["bildirim_id"],),
                        )
                        hatali += 1
        conn.commit()

    return jsonify({
        "ok": hatali == 0,
        "gonderilen": gonderilen,
        "hatali": hatali,
        "alicilar": alicilar,
        "hata_detay": son_hata,
    })

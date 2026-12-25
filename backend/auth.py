# -*- coding: utf-8 -*-
"""
Google OAuth 2.0 / OpenID Connect girişi, oturum ve rol kontrolü (FR-001..007, FR-088).

Akış: tarayıcı Google'dan ID token alır -> POST /api/auth/google -> token burada
doğrulanır (imza, aud, iss, exp, izinli e-posta) -> KULLANICI satırı bulunur ya da
oluşturulur -> imzalı, HttpOnly oturum çerezi verilir. Google token'ı saklanmaz.

Ayarlar backend/.env dosyasından okunur (bkz. backend/.env.example).
GOOGLE_CLIENT_ID boşsa giriş zorunlu değildir (demo modu).
"""

import os
import secrets
from datetime import timedelta

from flask import Blueprint, g, jsonify, request, session
from google.auth.exceptions import GoogleAuthError, TransportError
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token
from psycopg2.extras import RealDictCursor

CLIENT_ID = os.environ.get("GOOGLE_CLIENT_ID", "").strip()


def _eposta_listesi(ad):
    return {e.strip().lower() for e in os.environ.get(ad, "").split(",") if e.strip()}


YONETICILER = _eposta_listesi("YONETICI_EPOSTALAR")
# Yalnızca listedekiler girebilir; yöneticileri ayrıca yazmak gerekmez. Boşsa kimse giremez.
IZINLILER = _eposta_listesi("IZINLI_EPOSTALAR") | YONETICILER

YONETICI_YOLLARI = ("/api/aktarim", "/api/csv-yukle", "/api/benchmark", "/api/bildirimler")
KULLANICI_ALANLARI = "kullanici_id, eposta, ad_soyad, rol, aktif"

bp = Blueprint("auth", __name__, url_prefix="/api/auth")
_get_conn = None


class GirisReddi(Exception):
    """Kullanıcıya gösterilebilecek giriş reddi."""


def aktif_mi():
    return bool(CLIENT_ID)


def kur(app, get_conn):
    global _get_conn
    _get_conn = get_conn
    # SECRET_KEY verilmezse her başlatmada yenilenir: yeniden başlatma oturumları kapatır.
    app.secret_key = os.environ.get("SECRET_KEY") or secrets.token_hex(32)
    app.config.update(
        SESSION_COOKIE_NAME="vtys_oturum",
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        PERMANENT_SESSION_LIFETIME=timedelta(hours=8),
    )
    app.register_blueprint(bp)
    app.before_request(yetki_kontrol)


def token_dogrula(credential):
    # İmza, exp, aud ve iss kontrolünü google-auth yapar.
    bilgi = id_token.verify_oauth2_token(credential, google_requests.Request(), CLIENT_ID)
    eposta = (bilgi.get("email") or "").lower()
    if bilgi.get("email_verified") is not True or eposta not in IZINLILER:
        raise GirisReddi("Bu Google hesabının giriş yetkisi yok.")
    return {"sub": bilgi["sub"], "eposta": eposta, "ad": (bilgi.get("name") or eposta)[:120]}


def kullanici_esle(cur, kimlik):
    """google_sub ile, yoksa e-posta ile eşler; ilk girişte 'Kullanıcı' rolüyle kaydeder."""
    cur.execute(f"SELECT {KULLANICI_ALANLARI} FROM public.kullanici WHERE google_sub = %s;", (kimlik["sub"],))
    k = cur.fetchone()
    if not k:
        # Önceden tanımlanmış (sub'ı boş veya veri üreticinin yer tutucusu olan) hesabı bağla.
        cur.execute(
            f"""
            INSERT INTO public.kullanici AS k (eposta, ad_soyad, google_sub)
            VALUES (%s, %s, %s)
            ON CONFLICT (eposta) DO UPDATE SET google_sub = EXCLUDED.google_sub
             WHERE k.google_sub IS NULL OR k.google_sub LIKE 'google\\_sub\\_%%'
            RETURNING {KULLANICI_ALANLARI};
            """,
            (kimlik["eposta"], kimlik["ad"], kimlik["sub"]),
        )
        k = cur.fetchone()
    if not k:
        raise GirisReddi("Bu e-posta başka bir Google hesabına bağlı.")
    if not k["aktif"]:
        raise GirisReddi("Hesabınız pasif durumda. Yöneticinizle görüşün.")
    cur.execute(
        f"""
        UPDATE public.kullanici
           SET son_giris = CURRENT_TIMESTAMP,
               rol = CASE WHEN %s THEN 'Yönetici' ELSE rol END
         WHERE kullanici_id = %s
        RETURNING {KULLANICI_ALANLARI};
        """,
        (kimlik["eposta"] in YONETICILER, k["kullanici_id"]),
    )
    return cur.fetchone()


def oturum_kullanicisi():
    """Rol ve aktiflik her istekte veritabanından okunur; yetki iptali hemen geçerli olur."""
    kid = session.get("kullanici_id")
    if not kid:
        return None
    with _get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        # sub da eşleşmeli: veri üretici tabloyu sıfırlayınca id'ler başka kişiye geçebilir.
        cur.execute(
            f"SELECT {KULLANICI_ALANLARI} FROM public.kullanici "
            "WHERE kullanici_id = %s AND google_sub = %s AND aktif;",
            (kid, session.get("sub")),
        )
        k = cur.fetchone()
    # Listeden çıkarılan kişinin açık oturumu da geçersiz olur.
    return k if k and k["eposta"].lower() in IZINLILER else None


def yetki_kontrol():
    g.kullanici = None
    yol = request.path
    if not aktif_mi() or request.method == "OPTIONS":
        return None
    if not yol.startswith("/api/") or yol.startswith("/api/auth/") or yol == "/api/health":
        return None
    g.kullanici = oturum_kullanicisi()
    if not g.kullanici:
        return jsonify({"hata": "Oturum açmanız gerekiyor."}), 401
    if yol.startswith(YONETICI_YOLLARI) and g.kullanici["rol"] != "Yönetici":
        return jsonify({"hata": "Bu işlem için Yönetici rolü gerekir."}), 403
    return None


def islem_yapan(istekteki_id):
    """Log kayıtlarına yazılacak kullanıcı: giriş zorunluysa istemcinin beyanı dikkate alınmaz."""
    return g.kullanici["kullanici_id"] if g.get("kullanici") else istekteki_id


@bp.get("/config")
def config():
    return jsonify({"aktif": aktif_mi(), "client_id": CLIENT_ID or None})


@bp.get("/ben")
def ben():
    return jsonify({"kullanici": oturum_kullanicisi() if aktif_mi() else None})


@bp.post("/google")
def google_giris():
    if not aktif_mi():
        return jsonify({"hata": "Google girişi yapılandırılmamış (GOOGLE_CLIENT_ID)."}), 503
    govde = request.get_json(silent=True)
    credential = govde.get("credential") if isinstance(govde, dict) else None
    if not isinstance(credential, str) or not credential:
        return jsonify({"hata": "Google kimlik bilgisi eksik."}), 400
    try:
        kimlik = token_dogrula(credential)
        with _get_conn() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
            kullanici = kullanici_esle(cur, kimlik)
    except GirisReddi as e:
        return jsonify({"hata": str(e)}), 403
    except TransportError:
        return jsonify({"hata": "Google sunucularına ulaşılamadı, tekrar deneyin."}), 502
    except (ValueError, GoogleAuthError):
        return jsonify({"hata": "Google kimliği doğrulanamadı."}), 401
    session.clear()
    session.permanent = True
    session["kullanici_id"] = kullanici["kullanici_id"]
    session["sub"] = kimlik["sub"]
    return jsonify({"kullanici": kullanici})


@bp.post("/cikis")
def cikis():
    session.clear()
    return jsonify({"ok": True})

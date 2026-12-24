# -*- coding: utf-8 -*-
"""
Google girişi testleri. Çalışan ve şeması yüklü bir vtys_proje veritabanı gerekir:
    python -m unittest discover backend
Google'ın genel anahtarı yerine testte üretilen RSA anahtarı konur; imza doğrulaması gerçektir.
Oluşturulan 'test-auth-*' kullanıcıları test sonunda silinir.
"""

import os
import time
import unittest
from unittest import mock

os.environ["GOOGLE_CLIENT_ID"] = "test-client"
os.environ["IZINLI_EPOSTALAR"] = "test-auth-uzman@example.test"
os.environ["YONETICI_EPOSTALAR"] = "test-auth-yonetici@example.test"

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from google.auth import crypt, jwt

import server


def anahtar():
    k = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    ozel = k.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.TraditionalOpenSSL,
                           serialization.NoEncryption())
    genel = k.public_key().public_bytes(serialization.Encoding.PEM,
                                        serialization.PublicFormat.SubjectPublicKeyInfo)
    return crypt.RSASigner.from_string(ozel, key_id="k1"), genel.decode()


IMZACI, GENEL = anahtar()
SAHTE_IMZACI, _ = anahtar()


def token(ad="uzman", imzaci=IMZACI, **degisen):
    simdi = int(time.time())
    p = {"iss": "https://accounts.google.com", "aud": "test-client", "sub": f"test-auth-{ad}",
         "email": f"test-auth-{ad}@example.test", "email_verified": True,
         "name": "Test Kişi", "iat": simdi, "exp": simdi + 600, **degisen}
    return jwt.encode(imzaci, {k: v for k, v in p.items() if v is not None}).decode()


def sql(sorgu, *p):
    conn = server.get_conn()
    try:
        with conn, conn.cursor() as cur:
            cur.execute(sorgu, p)
            return cur.fetchall() if cur.description else None
    finally:
        conn.close()


def temizle():
    sql("DELETE FROM kullanici WHERE eposta LIKE 'test-auth-%%@example.test'")


class GirisTesti(unittest.TestCase):
    def setUp(self):
        temizle()
        self.addCleanup(temizle)
        p = mock.patch("google.oauth2.id_token._fetch_certs", return_value={"k1": GENEL})
        p.start()
        self.addCleanup(p.stop)
        self.c = server.app.test_client()

    def giris(self, *a, **k):
        return self.c.post("/api/auth/google", json={"credential": token(*a, **k)})

    def test_oturumsuz_istek_reddedilir(self):
        for yol in ("/api/meta", "/api/overview", "/api/aktarim", "/api/benchmark"):
            self.assertEqual(self.c.get(yol).status_code, 401, yol)
        self.assertEqual(self.c.post("/api/csv-yukle", json={}).status_code, 401)

    def test_ilk_giris_kullanici_rolu_ve_son_giris(self):
        r = self.giris()
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json["kullanici"]["rol"], "Kullanıcı")
        self.assertIn("HttpOnly", r.headers["Set-Cookie"])
        self.assertTrue(sql("SELECT son_giris IS NOT NULL FROM kullanici WHERE google_sub = 'test-auth-uzman'")[0][0])
        meta = self.c.get("/api/meta")
        self.assertEqual(meta.status_code, 200)
        self.assertEqual([k["eposta"] for k in meta.json["kullanicilar"]], ["test-auth-uzman@example.test"])
        for yol in ("/api/aktarim", "/api/benchmark"):
            self.assertEqual(self.c.get(yol).status_code, 403, yol)
        self.assertEqual(self.c.post("/api/csv-yukle", json={}).status_code, 403)

    def test_yonetici_erisimi(self):
        self.assertEqual(self.giris("yonetici").json["kullanici"]["rol"], "Yönetici")
        self.assertEqual(self.c.get("/api/aktarim").status_code, 200)
        self.assertEqual(self.c.get("/api/benchmark").status_code, 200)

    def test_gecersiz_tokenlar(self):
        eski = int(time.time()) - 7200
        for ad, k, kod in (
            ("sahte imza", {"imzaci": SAHTE_IMZACI}, 401),
            ("başka uygulama", {"aud": "baska"}, 401),
            ("yanlış iss", {"iss": "https://kotu.example"}, 401),
            ("süresi dolmuş", {"iat": eski, "exp": eski + 60}, 401),
            ("listede yok", {"email": "x@example.test"}, 403),
            ("listede olmayan adin.ai", {"email": "x@adin.ai", "hd": "adin.ai"}, 403),
            ("doğrulanmamış e-posta", {"email_verified": False}, 403),
        ):
            with self.subTest(ad):
                self.assertEqual(self.giris(**k).status_code, kod)
        for govde in ({}, [], {"credential": 5}, {"credential": ""}):
            self.assertEqual(self.c.post("/api/auth/google", json=govde).status_code, 400)
        self.assertEqual(self.c.post("/api/auth/google", json={"credential": "bozuk"}).status_code, 401)
        self.assertEqual(self.c.get("/api/meta").status_code, 401)

    def test_onceden_tanimli_hesap_baglanir(self):
        sql("INSERT INTO kullanici (eposta, ad_soyad, google_sub, rol) VALUES "
            "('test-auth-uzman@example.test', 'Tanımlı', 'google_sub_test', 'Yönetici')")
        self.assertEqual(self.giris().json["kullanici"]["rol"], "Yönetici")
        # Aynı e-posta farklı bir Google hesabıyla devralınamaz
        self.assertEqual(self.giris(sub="test-auth-baska").status_code, 403)

    def test_pasif_kullanici(self):
        self.giris()
        sql("UPDATE kullanici SET aktif = FALSE WHERE google_sub = 'test-auth-uzman'")
        self.assertEqual(self.c.get("/api/meta").status_code, 401)
        self.assertEqual(self.giris().status_code, 403)

    def test_log_oturum_sahibine_yazilir(self):
        kid = self.giris().json["kullanici"]["kullanici_id"]
        self.addCleanup(sql, "DELETE FROM ice_disa_aktarim_log WHERE dosya_adi = 'test-auth.json'")
        self.c.post("/api/export-log", json={"kullanici_id": 1, "format": "JSON", "dosya_adi": "test-auth.json"})
        self.assertEqual(sql("SELECT kullanici_id FROM ice_disa_aktarim_log WHERE dosya_adi = 'test-auth.json'"), [(kid,)])

    def test_listeden_cikarilan_oturum_kapanir(self):
        self.giris()
        with mock.patch("auth.IZINLILER", set()):
            self.assertEqual(self.c.get("/api/meta").status_code, 401)

    def test_cikis(self):
        self.giris()
        self.c.post("/api/auth/cikis")
        self.assertIsNone(self.c.get("/api/auth/ben").json["kullanici"])
        self.assertEqual(self.c.get("/api/meta").status_code, 401)

    def test_demo_modu(self):
        with mock.patch("auth.CLIENT_ID", ""):
            self.assertFalse(self.c.get("/api/auth/config").json["aktif"])
            self.assertEqual(self.c.get("/api/meta").status_code, 200)
            self.assertEqual(self.giris().status_code, 503)


if __name__ == "__main__":
    unittest.main()

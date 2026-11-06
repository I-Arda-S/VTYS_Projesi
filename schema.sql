-- ==============================================================================
-- T.C. ESKİŞEHİR OSMANGAZİ ÜNİVERSİTESİ - BİLGİSAYAR MÜHENDİSLİĞİ BÖLÜMÜ
-- VERİ TABANI YÖNETİM SİSTEMLERİ DERSİ DÖNEM PROJESİ (VTYS A - GRUP 10)
-- 
-- Paydaş: ADIN.AI
-- Proje: Reklam Kampanya Verileri İçin İlişkisel Şema Yeniden Tasarımı
-- Veritabanı: vtys_proje (PostgreSQL 16 / 18)
--
-- Bu betik Rapor v2.0 Bölüm 6.1, ER Diyagramları (diyagram1-2-3.png) ve
-- anonim_sema_mysql.sql ile SÜTUN ADLARINA KADAR %100 birebir uyumludur.
-- ==============================================================================

-- Önce varsa eski görünüm ve tabloları bağımlılık sırasıyla temizle
DROP VIEW IF EXISTS v_aktarim_raporu CASCADE;
DROP VIEW IF EXISTS v_kampanya_ozet CASCADE;
DROP MATERIALIZED VIEW IF EXISTS mv_marka_platform_aylik CASCADE;

DROP TABLE IF EXISTS SKOR_CEKIRDEK_KODU CASCADE;
DROP TABLE IF EXISTS KAMPANYA_GUNLUK_SKOR CASCADE;
DROP TABLE IF EXISTS REKLAM_GRUBU_GUNLUK_METRIK CASCADE;
DROP TABLE IF EXISTS KAMPANYA_GUNLUK_METRIK CASCADE;
DROP TABLE IF EXISTS BILDIRIM_KUYRUGU CASCADE;
DROP TABLE IF EXISTS REKLAM CASCADE;
DROP TABLE IF EXISTS REKLAM_GRUBU CASCADE;
DROP TABLE IF EXISTS KAMPANYA CASCADE;
DROP TABLE IF EXISTS REKLAM_HESABI CASCADE;
DROP TABLE IF EXISTS PLATFORM CASCADE;
DROP TABLE IF EXISTS MARKA CASCADE;

DROP TABLE IF EXISTS ICE_DISA_AKTARIM_LOG CASCADE;
DROP TABLE IF EXISTS DEGISIKLIK_GECMISI CASCADE;
DROP TABLE IF EXISTS KULLANICI CASCADE;

DROP TABLE IF EXISTS SORGU_OLCUMU CASCADE;
DROP TABLE IF EXISTS HATALI_VERI_KONTROL CASCADE;
DROP TABLE IF EXISTS AKTARIM_HATASI CASCADE;
DROP TABLE IF EXISTS AKTARIM_CALISTIRMA CASCADE;

DROP TABLE IF EXISTS legacy_skor_gunluk CASCADE;
DROP TABLE IF EXISTS legacy_reklam_grubu_gunluk CASCADE;
DROP TABLE IF EXISTS legacy_kampanya_gunluk CASCADE;
DROP TABLE IF EXISTS legacy_kampanya_bilgi CASCADE;

-- ==============================================================================
-- BÖLÜM 1: REKLAM HİYERARŞİSİ, METRİKLER VE SKORLAR (11 TABLO - DİYAGRAM 1)
-- ==============================================================================

-- 1. MARKA (FR-008, FR-009, FR-043, FR-047)
CREATE TABLE MARKA (
    marka_id BIGSERIAL PRIMARY KEY,
    marka_kodu CHAR(7) NOT NULL UNIQUE,
    ad VARCHAR(120) NOT NULL UNIQUE,
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 2. PLATFORM (FR-012)
CREATE TABLE PLATFORM (
    platform_id SMALLSERIAL PRIMARY KEY,
    ad VARCHAR(40) NOT NULL UNIQUE
);

-- 3. REKLAM_HESABI (FR-010, FR-011, FR-045)
CREATE TABLE REKLAM_HESABI (
    hesap_id BIGSERIAL PRIMARY KEY,
    marka_id BIGINT NOT NULL REFERENCES MARKA(marka_id) ON DELETE RESTRICT,
    platform_id SMALLINT NOT NULL REFERENCES PLATFORM(platform_id) ON DELETE RESTRICT,
    hesap_kodu VARCHAR(64) NOT NULL,
    ad VARCHAR(120) NOT NULL,
    para_birimi CHAR(3) NOT NULL DEFAULT 'TRY',
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_hesap_platform UNIQUE (platform_id, hesap_kodu),
    CONSTRAINT chk_para_birimi CHECK (char_length(trim(para_birimi)) = 3)
);

-- 4. KAMPANYA (FR-013 - FR-017, FR-046, FR-048)
CREATE TABLE KAMPANYA (
    kampanya_id BIGSERIAL PRIMARY KEY,
    hesap_id BIGINT NOT NULL REFERENCES REKLAM_HESABI(hesap_id) ON DELETE RESTRICT,
    kampanya_kodu CHAR(64) NOT NULL UNIQUE,
    platform_kampanya_kodu VARCHAR(255) NOT NULL,
    kampanya_adi VARCHAR(255) NOT NULL,
    hedef VARCHAR(100),
    teklif_stratejisi VARCHAR(100),
    durum VARCHAR(20) NOT NULL DEFAULT 'Aktif',
    baslangic_tarihi DATE NOT NULL,
    bitis_tarihi DATE,
    butce NUMERIC(14,2) NOT NULL DEFAULT 0.00,
    butce_turu VARCHAR(20) NOT NULL DEFAULT 'GUNLUK',
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_kampanya_hesap_platform UNIQUE (hesap_id, platform_kampanya_kodu),
    CONSTRAINT chk_kampanya_durum CHECK (durum IN ('Aktif', 'Duraklatıldı', 'Bitti', 'Taslak')),
    CONSTRAINT chk_kampanya_butce_turu CHECK (butce_turu IN ('GUNLUK', 'TOPLAM', 'DAILY', 'LIFETIME')),
    CONSTRAINT chk_kampanya_butce CHECK (butce >= 0.00),
    CONSTRAINT chk_kampanya_tarih CHECK (bitis_tarihi IS NULL OR bitis_tarihi >= baslangic_tarihi)
);

-- 5. REKLAM_GRUBU (FR-008, FR-016, FR-018)
CREATE TABLE REKLAM_GRUBU (
    reklam_grubu_id BIGSERIAL PRIMARY KEY,
    kampanya_id BIGINT NOT NULL REFERENCES KAMPANYA(kampanya_id) ON DELETE CASCADE,
    platform_reklam_grubu_kodu VARCHAR(255) NOT NULL,
    ad VARCHAR(255) NOT NULL,
    durum VARCHAR(20) NOT NULL DEFAULT 'Aktif',
    max_teklif NUMERIC(10,2),
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_grup_kampanya_platform UNIQUE (kampanya_id, platform_reklam_grubu_kodu),
    CONSTRAINT chk_grup_durum CHECK (durum IN ('Aktif', 'Duraklatıldı', 'Bitti', 'Taslak')),
    CONSTRAINT chk_grup_max_teklif CHECK (max_teklif IS NULL OR max_teklif >= 0.00)
);

-- 6. REKLAM (FR-008, FR-016, FR-018)
CREATE TABLE REKLAM (
    reklam_id BIGSERIAL PRIMARY KEY,
    reklam_grubu_id BIGINT NOT NULL REFERENCES REKLAM_GRUBU(reklam_grubu_id) ON DELETE CASCADE,
    platform_reklam_kodu VARCHAR(255) NOT NULL,
    ad VARCHAR(255) NOT NULL,
    format VARCHAR(50),
    durum VARCHAR(20) NOT NULL DEFAULT 'Aktif',
    hedef_url TEXT,
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_reklam_grup_platform UNIQUE (reklam_grubu_id, platform_reklam_kodu),
    CONSTRAINT chk_reklam_durum CHECK (durum IN ('Aktif', 'Duraklatıldı', 'Bitti', 'Taslak'))
);

-- 7. KAMPANYA_GUNLUK_METRIK (Zayıf Varlık - FR-019 - FR-030, FR-044)
CREATE TABLE KAMPANYA_GUNLUK_METRIK (
    kampanya_id BIGINT NOT NULL REFERENCES KAMPANYA(kampanya_id) ON DELETE CASCADE,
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
);

-- 8. REKLAM_GRUBU_GUNLUK_METRIK (Zayıf Varlık - FR-021, FR-022, FR-044)
CREATE TABLE REKLAM_GRUBU_GUNLUK_METRIK (
    reklam_grubu_id BIGINT NOT NULL REFERENCES REKLAM_GRUBU(reklam_grubu_id) ON DELETE CASCADE,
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
);

-- 9. KAMPANYA_GUNLUK_SKOR (Zayıf Varlık - FR-092)
CREATE TABLE KAMPANYA_GUNLUK_SKOR (
    kampanya_id BIGINT NOT NULL REFERENCES KAMPANYA(kampanya_id) ON DELETE CASCADE,
    veri_tarihi DATE NOT NULL,
    farkindalik_skoru SMALLINT NOT NULL DEFAULT 0,
    degerlendirme_skoru SMALLINT NOT NULL DEFAULT 0,
    donusum_skoru SMALLINT NOT NULL DEFAULT 0,
    medya_skoru SMALLINT NOT NULL DEFAULT 0,
    kreatif_skoru SMALLINT NOT NULL DEFAULT 0,
    etkinlik_skoru SMALLINT NOT NULL DEFAULT 0,
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (kampanya_id, veri_tarihi),
    CONSTRAINT chk_skor_farkindalik CHECK (farkindalik_skoru BETWEEN 0 AND 100),
    CONSTRAINT chk_skor_degerlendirme CHECK (degerlendirme_skoru BETWEEN 0 AND 100),
    CONSTRAINT chk_skor_donusum CHECK (donusum_skoru BETWEEN 0 AND 100),
    CONSTRAINT chk_skor_medya CHECK (medya_skoru BETWEEN 0 AND 100),
    CONSTRAINT chk_skor_kreatif CHECK (kreatif_skoru BETWEEN 0 AND 100),
    CONSTRAINT chk_skor_etkinlik CHECK (etkinlik_skoru BETWEEN 0 AND 100)
);

-- 10. SKOR_CEKIRDEK_KODU (1NF Yardımcı Tablo - FR-043, FR-092)
CREATE TABLE SKOR_CEKIRDEK_KODU (
    kampanya_id BIGINT NOT NULL,
    veri_tarihi DATE NOT NULL,
    cekirdek_kodu VARCHAR(50) NOT NULL,
    PRIMARY KEY (kampanya_id, veri_tarihi, cekirdek_kodu),
    CONSTRAINT fk_skor_cekirdek FOREIGN KEY (kampanya_id, veri_tarihi)
        REFERENCES KAMPANYA_GUNLUK_SKOR(kampanya_id, veri_tarihi) ON DELETE CASCADE
);

-- 11. BILDIRIM_KUYRUGU (FR-066, FR-086, FR-087)
CREATE TABLE BILDIRIM_KUYRUGU (
    bildirim_id BIGSERIAL PRIMARY KEY,
    kampanya_id BIGINT NOT NULL REFERENCES KAMPANYA(kampanya_id) ON DELETE CASCADE,
    veri_tarihi DATE NOT NULL,
    butce NUMERIC(14,2) NOT NULL,
    gerceklesen_maliyet NUMERIC(14,2) NOT NULL,
    gonderim_durumu VARCHAR(20) NOT NULL DEFAULT 'BEKLIYOR',
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_bildirim_durum CHECK (gonderim_durumu IN ('BEKLIYOR', 'GONDERILDI', 'HATA'))
);

-- ==============================================================================
-- BÖLÜM 2: KULLANICI VE DENETİM (3 TABLO - DİYAGRAM 2)
-- ==============================================================================

-- 12. KULLANICI (FR-001 - FR-007, FR-050, FR-088)
CREATE TABLE KULLANICI (
    kullanici_id BIGSERIAL PRIMARY KEY,
    eposta VARCHAR(150) NOT NULL UNIQUE,
    ad_soyad VARCHAR(120) NOT NULL,
    google_sub VARCHAR(255) UNIQUE,
    rol VARCHAR(30) NOT NULL DEFAULT 'Kullanıcı',
    aktif BOOLEAN NOT NULL DEFAULT TRUE,
    son_giris TIMESTAMPTZ(6),
    olusturma_zamani TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_kullanici_rol CHECK (rol IN ('Yönetici', 'Kullanıcı'))
);

-- 13. DEGISIKLIK_GECMISI (FR-049, FR-065)
CREATE TABLE DEGISIKLIK_GECMISI (
    log_id BIGSERIAL PRIMARY KEY,
    kullanici_id BIGINT REFERENCES KULLANICI(kullanici_id) ON DELETE SET NULL,
    tablo_adi VARCHAR(64) NOT NULL,
    kayit_id BIGINT NOT NULL,
    islem VARCHAR(10) NOT NULL,
    eski_deger JSONB,
    yeni_deger JSONB,
    zaman TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_audit_islem CHECK (islem IN ('INSERT', 'UPDATE', 'DELETE'))
);

-- 14. ICE_DISA_AKTARIM_LOG (FR-040, FR-089 - FR-091)
CREATE TABLE ICE_DISA_AKTARIM_LOG (
    aktarim_id BIGSERIAL PRIMARY KEY,
    kullanici_id BIGINT REFERENCES KULLANICI(kullanici_id) ON DELETE SET NULL,
    yon VARCHAR(10) NOT NULL,
    format VARCHAR(10) NOT NULL,
    filtre JSONB,
    dosya_adi VARCHAR(255),
    zaman TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_log_yon CHECK (yon IN ('ICE', 'DISA')),
    CONSTRAINT chk_log_format CHECK (format IN ('CSV', 'XLSX', 'JSON'))
);

-- ==============================================================================
-- BÖLÜM 3: AKTARIM VE PERFORMANS ÖLÇÜMÜ (4 TABLO - DİYAGRAM 3)
-- ==============================================================================

-- 15. AKTARIM_CALISTIRMA (FR-052 - FR-060, FR-083)
CREATE TABLE AKTARIM_CALISTIRMA (
    calistirma_id BIGSERIAL PRIMARY KEY,
    kaynak_tablo VARCHAR(64) NOT NULL,
    baslangic TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    bitis TIMESTAMPTZ(6),
    okunan BIGINT NOT NULL DEFAULT 0,
    yazilan BIGINT NOT NULL DEFAULT 0,
    reddedilen BIGINT NOT NULL DEFAULT 0,
    durum VARCHAR(20) NOT NULL DEFAULT 'DEVAM_EDIYOR',
    CONSTRAINT chk_calistirma_durum CHECK (durum IN ('DEVAM_EDIYOR', 'BASARILI', 'HATALI'))
);

-- 16. AKTARIM_HATASI (FR-056, FR-057, FR-068)
CREATE TABLE AKTARIM_HATASI (
    hata_id BIGSERIAL PRIMARY KEY,
    calistirma_id BIGINT NOT NULL REFERENCES AKTARIM_CALISTIRMA(calistirma_id) ON DELETE CASCADE,
    kaynak_satir JSONB,
    hata_kodu VARCHAR(10),
    mesaj TEXT NOT NULL,
    zaman TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 17. HATALI_VERI_KONTROL (FR-036 - FR-041, FR-061)
CREATE TABLE HATALI_VERI_KONTROL (
    kontrol_id BIGSERIAL PRIMARY KEY,
    kaynak_tablo VARCHAR(64) NOT NULL,
    hata_turu VARCHAR(30) NOT NULL,
    adet BIGINT NOT NULL,
    seed_degeri BIGINT NOT NULL
);

-- 18. SORGU_OLCUMU (FR-077, FR-084)
CREATE TABLE SORGU_OLCUMU (
    olcum_id BIGSERIAL PRIMARY KEY,
    sorgu_adi VARCHAR(100) NOT NULL,
    yapi VARCHAR(10) NOT NULL,
    sure_ms NUMERIC(10,3) NOT NULL,
    satir_sayisi BIGINT NOT NULL,
    plan TEXT,
    zaman TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_olcum_yapi CHECK (yapi IN ('ESKI', 'YENI', 'eski', 'yeni'))
);

-- ==============================================================================
-- BÖLÜM 4: ESKİ YAPI SİMÜLASYONU (4 LEGACY TABLOSU - FR-031 - FR-035)
-- (sema/anonim_sema_mysql.sql ile birebir uyumlu, FK ve CHECK içermez)
-- ==============================================================================

-- 1. legacy_kampanya_bilgi (MUSTERI01_kampanya_bilgi karşılığı)
CREATE TABLE legacy_kampanya_bilgi (
    hesap_kodu VARCHAR(255) NOT NULL,
    marka_kodu CHAR(7) NOT NULL,
    ulke_kodu VARCHAR(5) NOT NULL DEFAULT 'TR',
    kaynak_platform VARCHAR(255) NOT NULL,
    kampanya_grubu_kodu VARCHAR(255) DEFAULT NULL,
    kampanya_grubu_adi VARCHAR(255) DEFAULT NULL,
    kampanya_kodu CHAR(64) NOT NULL,
    platform_kampanya_kodu VARCHAR(255) NOT NULL,
    kampanya_adi VARCHAR(512) NOT NULL,
    baslangic_tarihi DATE DEFAULT NULL,
    bitis_tarihi DATE DEFAULT NULL,
    durum VARCHAR(20) NOT NULL DEFAULT 'PAUSED',
    butce NUMERIC(17,2) NOT NULL DEFAULT 0.00,
    butce_turu VARCHAR(20) NOT NULL DEFAULT 'LIFETIME',
    butceleme_seviyesi VARCHAR(20) NOT NULL DEFAULT 'CAMPAIGN',
    hedef VARCHAR(255) DEFAULT NULL,
    satin_alma_turu VARCHAR(255) DEFAULT NULL,
    kanal_turu VARCHAR(255) DEFAULT NULL,
    kanal_alt_turu VARCHAR(255) DEFAULT NULL,
    teklif_stratejisi_turu VARCHAR(255) DEFAULT NULL,
    isletim_sistemi_turu VARCHAR(255) DEFAULT NULL,
    olusturma_zamani TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    guncelleme_zamani TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (kampanya_kodu),
    CONSTRAINT unq_legacy_platform_kampanya UNIQUE (platform_kampanya_kodu)
);

-- 2. legacy_kampanya_gunluk (MUSTERI01_kampanya_gunluk karşılığı)
CREATE TABLE legacy_kampanya_gunluk (
    kampanya_kodu CHAR(64) NOT NULL,
    veri_tarihi DATE NOT NULL,
    maliyet DOUBLE PRECISION DEFAULT NULL,
    gosterim BIGINT DEFAULT NULL,
    tiklama BIGINT DEFAULT NULL,
    erisim BIGINT DEFAULT NULL,
    donusum BIGINT DEFAULT NULL,
    donusum_degeri DOUBLE PRECISION DEFAULT NULL,
    tiklama_basi_maliyet DOUBLE PRECISION DEFAULT NULL,
    tiklama_orani DOUBLE PRECISION DEFAULT NULL,
    bin_gosterim_maliyeti DOUBLE PRECISION DEFAULT NULL,
    donusum_orani DOUBLE PRECISION DEFAULT NULL,
    olusturma_zamani TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    guncelleme_zamani TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT unq_legacy_kampanya_tarih UNIQUE (kampanya_kodu, veri_tarihi)
);

-- 3. legacy_reklam_grubu_gunluk (FR-031 gereği aynı düzende simülasyon tablosu)
CREATE TABLE legacy_reklam_grubu_gunluk (
    reklam_grubu_kodu VARCHAR(64) NOT NULL,
    kampanya_kodu CHAR(64) NOT NULL,
    reklam_grubu_adi VARCHAR(255) DEFAULT NULL,
    max_teklif DOUBLE PRECISION DEFAULT NULL,
    durum VARCHAR(20) DEFAULT 'ACTIVE',
    veri_tarihi DATE NOT NULL,
    maliyet DOUBLE PRECISION DEFAULT NULL,
    gosterim BIGINT DEFAULT NULL,
    tiklama BIGINT DEFAULT NULL,
    donusum BIGINT DEFAULT NULL,
    donusum_degeri DOUBLE PRECISION DEFAULT NULL,
    tiklama_basi_maliyet DOUBLE PRECISION DEFAULT NULL,
    tiklama_orani DOUBLE PRECISION DEFAULT NULL,
    olusturma_zamani TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    guncelleme_zamani TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT unq_legacy_grup_tarih UNIQUE (reklam_grubu_kodu, veri_tarihi)
);

-- 4. legacy_skor_gunluk (MUSTERI01_skor_gunluk karşılığı - 1NF/2NF/3NF ihlalli)
CREATE TABLE legacy_skor_gunluk (
    kampanya_kodu VARCHAR(64) NOT NULL,
    tarih VARCHAR(10) NOT NULL,
    marka_kodu VARCHAR(7) DEFAULT NULL,
    kampanya_metni TEXT,
    marka_adi TEXT,
    farkindalik_skoru INT DEFAULT NULL,
    degerlendirme_skoru INT DEFAULT NULL,
    donusum_skoru INT DEFAULT NULL,
    medya_skoru INT DEFAULT NULL,
    kreatif_skoru INT DEFAULT NULL,
    etkinlik_skoru INT DEFAULT NULL,
    cekirdek_kodlari TEXT,
    guncelleme_zamani TIMESTAMP NOT NULL DEFAULT '1970-01-01 00:00:00',
    PRIMARY KEY (kampanya_kodu, tarih)
);

-- ==============================================================================
-- BÖLÜM 5: RAPORLAMA GÖRÜNÜMLERİ (VIEW & MATERIALIZED VIEW - BÖLÜM 6.5)
-- ==============================================================================

-- 1. v_kampanya_ozet (Dashboard Ana Besleyicisi - FR-028, FR-051, FR-092)
CREATE OR REPLACE VIEW v_kampanya_ozet AS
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
    -- Dinamik Oran Hesaplamaları (Sıfıra bölünme korumalı - FR-028)
    ROUND((kgm.tiklama::numeric / NULLIF(kgm.gosterim, 0)::numeric) * 100, 2) AS ctr,
    ROUND((kgm.maliyet / NULLIF(kgm.tiklama, 0)::numeric), 2) AS cpc,
    ROUND((kgm.maliyet / NULLIF(kgm.donusum, 0)::numeric), 2) AS cpa,
    ROUND((kgm.donusum_degeri / NULLIF(kgm.maliyet, 0)), 2) AS roas,
    -- Günlük Kampanya Skorları (FR-092)
    ks.farkindalik_skoru,
    ks.degerlendirme_skoru,
    ks.donusum_skoru,
    ks.medya_skoru,
    ks.kreatif_skoru,
    ks.etkinlik_skoru
FROM KAMPANYA_GUNLUK_METRIK kgm
JOIN KAMPANYA k ON kgm.kampanya_id = k.kampanya_id
JOIN REKLAM_HESABI rh ON k.hesap_id = rh.hesap_id
JOIN PLATFORM p ON rh.platform_id = p.platform_id
JOIN MARKA m ON rh.marka_id = m.marka_id
LEFT JOIN KAMPANYA_GUNLUK_SKOR ks ON kgm.kampanya_id = ks.kampanya_id AND kgm.veri_tarihi = ks.veri_tarihi;

-- 2. mv_marka_platform_aylik (Önceden Toplanmış Özet - FR-075, FR-076)
CREATE MATERIALIZED VIEW mv_marka_platform_aylik AS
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
FROM KAMPANYA_GUNLUK_METRIK kgm
JOIN KAMPANYA k ON kgm.kampanya_id = k.kampanya_id
JOIN REKLAM_HESABI rh ON k.hesap_id = rh.hesap_id
JOIN PLATFORM p ON rh.platform_id = p.platform_id
JOIN MARKA m ON rh.marka_id = m.marka_id
GROUP BY m.marka_id, m.ad, p.ad, DATE_TRUNC('month', kgm.veri_tarihi);

-- 3. v_aktarim_raporu (Operasyonel İzleme Ekranı - FR-060, FR-083)
CREATE OR REPLACE VIEW v_aktarim_raporu AS
SELECT 
    c.calistirma_id,
    c.kaynak_tablo,
    c.baslangic,
    c.bitis,
    ROUND(EXTRACT(EPOCH FROM (c.bitis - c.baslangic))::numeric, 2) AS gecen_sure_sn,
    c.okunan,
    c.yazilan,
    c.reddedilen,
    ROUND((c.yazilan::numeric / NULLIF(c.okunan, 0)::numeric) * 100, 2) AS basari_yuzdesi,
    c.durum,
    COUNT(h.hata_id) AS kaydedilen_hata_sayisi
FROM AKTARIM_CALISTIRMA c
LEFT JOIN AKTARIM_HATASI h ON c.calistirma_id = h.calistirma_id
GROUP BY c.calistirma_id;

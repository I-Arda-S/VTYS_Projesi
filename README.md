# VTYS A – Grup 10 | Reklam Kampanya Verileri İçin İlişkisel Şema Yeniden Tasarımı ve Dashboard Uygulaması

**Paydaş:** ADIN.AI  
**Veritabanı:** PostgreSQL 16 / 18 (`vtys_proje`)

---

## 📂 Veritabanı Şeması ve Sentetik Veri Üretici Dosyaları

Bu dizinde projenin veri mimarisi, eski/yeni şema tanımları ve parametrik sentetik veri + hata enjeksiyon motoru yer almaktadır:

1. **`schema.sql`**: Rapor v2.0 Bölüm 6.1 ve ER diyagramları (`ER_Diyagramlari/`) ile birebir uyumlu:
   - **18 Yeni 3NF Tablo** (`MARKA`, `PLATFORM`, `REKLAM_HESABI`, `KAMPANYA`, `REKLAM_GRUBU`, `REKLAM`, `KAMPANYA_GUNLUK_METRIK`, `REKLAM_GRUBU_GUNLUK_METRIK`, `KAMPANYA_GUNLUK_SKOR`, `SKOR_CEKIRDEK_KODU`, `BILDIRIM_KUYRUGU`, `KULLANICI`, `DEGISIKLIK_GECMISI`, `ICE_DISA_AKTARIM_LOG`, `AKTARIM_CALISTIRMA`, `AKTARIM_HATASI`, `HATALI_VERI_KONTROL`, `SORGU_OLCUMU`)
   - **4 Legacy (Eski Yapı Simülasyon) Tablosu** (`legacy_kampanya_bilgi`, `legacy_kampanya_gunluk`, `legacy_reklam_grubu_gunluk`, `legacy_skor_gunluk`)
   - **3 Raporlama Görünümü** (`v_kampanya_ozet`, `mv_marka_platform_aylik`, `v_aktarim_raporu`)
2. **`veri_uretici.py`**: `FR-031` – `FR-042` gereksinimlerini karşılayan parametrik sentetik veri ve 4 hata türü enjeksiyon betiği (Ek harici Python kütüphanesi gerektirmez).
3. **`ornek_csv_yukleme_hatali.csv`**: `FR-040` ve `FR-091` kapsamında harici CSV içe aktarma testi için üretilen (1.000 geçerli + 150 mükerrer/duplicate + 50 negatif/tıklama aşımı hatalı) örnek dosya.

---

## 🚀 Hızlı Kurulum Adımları

### 1. Veritabanını Oluşturma ve Şemayı Yükleme
PostgreSQL kurulu bilgisayarda (varsayılan kullanıcı: `postgres`, veritabanı: `vtys_proje`):

```powershell
# 1. Veritabanını oluştur
& "C:\Program Files\PostgreSQL\18\bin\createdb.exe" -U postgres vtys_proje

# 2. Tabloları ve görünümleri yükle
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d vtys_proje -f schema.sql
```
*(Not: PostgreSQL 16 kullanıyorsanız yol içindeki `18` yerine `16` yazınız.)*

---

### 2. Sentetik Veri ve Hata Enjeksiyonu Çalıştırma Modları

`veri_uretici.py` betiği ihtiyaca göre farklı ölçek ve senaryolarda çalıştırılabilir:

| Komut | Açıklama | Üretilen Metrik Satırı | Yaklaşık Süre / Disk Boyutu |
| :--- | :--- | :--- | :--- |
| `python veri_uretici.py --mod hizli` | **Hızlı Test Modu:** Hem `legacy_*` hem yeni 3NF tabloları doldurur (Dashboard & Sorgu geliştirme için) | ~1.080.000 metrik satırı (~2.8M toplam satır) | ~1.5 dk / ~580 MB |
| `python veri_uretici.py --mod standart` | **Standart Rapor Modu (Varsayılan):** `FR-042` (>10M metrik satırı) hedefini karşılar | **11.150.000 metrik satırı** | ~5-6 dk / ~2.5 GB |
| `python veri_uretici.py --mod tam` | **Tam Kapasite Modu:** Rapor Bölüm 6.6 üst sınırını (730 gün × tüm gruplar) üretir | **21.900.000 metrik satırı** | ~10-12 dk / ~4.5 GB |
| `python veri_uretici.py --mod hizli --sadece-legacy` | **Saklı Yordam (ETL) Test Modu:** Sadece `legacy_*` ve `HATALI_VERI_KONTROL` tablolarını doldurur; yeni 3NF tabloları Efe'nin `sp_*` prosedürleriyle aktarılmak üzere **boş (0 satır)** bırakır | Legacy tablolarda ~1.080.000 metrik + 1.300 hatalı satır | ~1.5 dk / ~280 MB |
| `python veri_uretici.py --temizle` | **Disk Alanı Temizleme Modu:** Tüm tablolardaki satırları siler (`TRUNCATE`) ve diskte kaplanan alanı anında sıfırlar | 0 satır | ~1 sn / ~8 MB |

---

## 🧪 Enjekte Edilen 4 Hata Türü (`HATALI_VERI_KONTROL` Tablosu)

Veri üretici çalıştığında `seed = 202610` ile aşağıdaki hataları bilerek eski tablolara ve CSV dosyasına enjekte eder:

1. **Tip 1 (`FR-037` - `TIP1_NEGATIF_DEGER`):** `legacy_kampanya_gunluk` (250 satır) ve `legacy_reklam_grubu_gunluk` (250 satır) tablolarında negatif maliyet (`-250.75`) ve negatif tıklama (`-15`).
2. **Tip 2 (`FR-038` - `TIP2_TIKLAMA_ASIMI`):** `legacy_kampanya_gunluk` (250 satır) ve `legacy_reklam_grubu_gunluk` (250 satır) tablolarında `tiklama > gosterim` olan satırlar.
3. **Tip 3 (`FR-039` - `TIP3_TANIMSIZ_KAMPANYA`):** `legacy_kampanya_gunluk` (200 satır) ve `legacy_skor_gunluk` (100 satır) tablolarında `legacy_kampanya_bilgi` tablosunda karşılığı olmayan (`GHOST_CMP_0001` .. `GHOST_CMP_0200`) yetim kayıtlar.
4. **Tip 4 (`FR-040` - `TIP4_CSV_TEKRAR_KAYIT`):** `ornek_csv_yukleme_hatali.csv` içerisinde aynı `(kampanya_kodu, veri_tarihi)` anahtarına sahip 150 adet tekrar eden (duplicate) kayıt + 50 adet Tip 1/Tip 2 hatalı kayıt.

---

## 🖥️ Dashboard Arayüz Prototipi (`dashboard/`)

Rapor Bölüm 8'deki 3 ekranın (Genel Bakış, Veri Aktarımı/ETL, Performans Kıyaslama) React + Vite prototipi.
`main` dalına her push'ta GitHub Actions ile derlenip GitHub Pages'te yayınlanır (`.github/workflows/pages.yml`).
Rapor için ekran görüntüleri: `ekran_goruntuleri/`. Ayrıntılar: [`dashboard/README.md`](dashboard/README.md)

```powershell
cd dashboard
npm install
npm run dev   # http://localhost:5173
```

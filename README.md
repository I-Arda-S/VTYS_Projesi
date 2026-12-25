# VTYS A – Grup 10 | Reklam Kampanya Verileri İçin İlişkisel Şema Yeniden Tasarımı ve Dashboard Uygulaması

**Paydaş:** ADIN.AI  
**Veritabanı:** PostgreSQL 16 / 18 (`vtys_proje`)

---

## 📂 Proje Dizin Yapısı

```text
├── schema.sql                                   # 18 yeni 3NF tablo, 4 legacy_* tablo, 3 görünüm
├── veri_uretici.py                              # Parametrik sentetik veri + 4 tip hata enjeksiyonu (FR-031..042)
├── ornek_csv_yukleme_hatali.csv                 # Harici CSV içe aktarma test dosyası (FR-040, FR-091)
├── 01_partitioning/
│   └── partitioning_monthly.sql                 # Aylık RANGE bölümleme (50'şer partition)
├── 02_indexes/
│   ├── indexes.sql                              # B-Tree, BRIN ve partial indeksler
│   ├── optional_trigram_index.sql               # pg_trgm metin arama GIN indeksi
│   └── refresh_materialized_view.sql            # mv_marka_platform_aylik yenileme
├── 03_queries/
│   └── analytics_queries.sql                    # Yeni 3NF şema için 7 analitik sorgu (FR-069..074)
├── 05_legacy_queries/
│   └── legacy_analytics_queries.sql             # Eski (legacy_*) şema için 5 eşdeğer kıyaslama sorgusu
├── 04_docs/
│   ├── verify_setup.sql                         # Partition, indeks ve benchmark kurulum doğrulaması
│   ├── BENCHMARK_GUIDE.md                       # EXPLAIN (ANALYZE, BUFFERS) ölçüm prosedürü
│   ├── BENCHMARK_RESULTS_STANDART.md            # 11.15M metrik satırında gerçek ölçüm sonuçları ve planlar
│   └── WORK_SCOPE.md                            # Fiziksel tasarım ve sorgu kapsam özeti
├── 06_etl_and_triggers/
│   ├── 01_triggers.sql                          # 3 tetikleyici: yayın aralığı, bütçe aşımı, JSONB denetim logu (FR-063..068)
│   ├── 02_etl_procedures.sql                    # 5 PL/pgSQL aktarım saklı yordamı + EXCEPTION hata izolasyonu (FR-052..059)
│   ├── 03_maintenance_and_reconciliation.sql    # Otomatik partition, mutabakat, başarı oranı ve CSV içe aktarım (FR-060..062, FR-091)
│   └── 04_test_and_verify_etl.sql               # ETL, %100 hata ayıklama ve 3 tetikleyici canlı doğrulama betiği
├── dashboard/                                   # React + Vite Dashboard arayüz prototipi (Rapor Bölüm 8)
└── ekran_goruntuleri/                           # Rapor ve sunum için arayüz ekran görüntüleri
```

---

## 🚀 Adım Adım Kurulum ve Çalıştırma Sırası

> **Önemli:** `01_partitioning/partitioning_monthly.sql` betiği, metrik tablolarını aylık bölümlenmiş (RANGE partitioned) yapıya çevirmek için **veri yüklenmeden önce** (tablolar boşken) çalıştırılmalıdır.

### 1. Veritabanı, Şema, Bölümleme ve İndeks Kurulumu
PostgreSQL kurulu bilgisayarda (varsayılan kullanıcı: `postgres`, veritabanı: `vtys_proje`):

```powershell
$psql = "C:\Program Files\PostgreSQL\18\bin\psql.exe"

# 1. Veritabanını oluştur
& "C:\Program Files\PostgreSQL\18\bin\createdb.exe" -U postgres vtys_proje

# 2. Ana şemayı yükle (18 yeni 3NF + 4 legacy_* tablo + 3 görünüm)
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f schema.sql

# 3. Veri yüklemeden ÖNCE aylık RANGE bölümlemeyi kur
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 01_partitioning\partitioning_monthly.sql

# 4. B-Tree, BRIN ve (opsiyonel) pg_trgm indekslerini kur
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 02_indexes\indexes.sql
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 02_indexes\optional_trigram_index.sql

# 5. Tetikleyicileri, ETL saklı yordamlarını ve mutabakat/CSV yordamlarını kur
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 06_etl_and_triggers\01_triggers.sql
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 06_etl_and_triggers\02_etl_procedures.sql
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 06_etl_and_triggers\03_maintenance_and_reconciliation.sql
```
*(Not: PostgreSQL 16 kullanıyorsanız yol içindeki `18` yerine `16` yazınız.)*

---

### 2. Sentetik Veri ve Hata Enjeksiyonu (`veri_uretici.py`)

Harici Python paketi gerektirmez. İhtiyaca göre farklı ölçeklerde çalıştırılabilir:

| Komut | Açıklama | Üretilen Metrik Satırı | Yaklaşık Süre / Disk Boyutu |
| :--- | :--- | :--- | :--- |
| `python veri_uretici.py --mod hizli` | **Hızlı Test Modu:** Hem `legacy_*` hem yeni 3NF tabloları doldurur (geliştirme ve hızlı test için) | ~1.080.000 metrik (~2.8M toplam) | ~1.5 dk / ~590 MB |
| `python veri_uretici.py --mod standart` | **Standart Rapor Modu (Varsayılan):** `FR-042` (>10M metrik satırı) hedefini karşılar | **11.150.000 metrik** (~37M toplam) | ~15–20 dk / ~7.3 GB |
| `python veri_uretici.py --mod tam` | **Tam Kapasite Modu:** Rapor Bölüm 6.6 üst sınırını (730 gün × tüm gruplar) üretir | **21.900.000 metrik** | ~30–35 dk / ~13 GB |
| `python veri_uretici.py --mod hizli --sadece-legacy` | **Saklı Yordam (ETL) Test Modu:** Sadece `legacy_*` ve `HATALI_VERI_KONTROL` tablolarını doldurur; yeni 3NF tabloları `sp_*` testleri için **boş (0 satır)** bırakır | Legacy tablolarda ~1.080.000 metrik + 1.300 hatalı satır | ~1.5 dk / ~280 MB |
| `python veri_uretici.py --temizle` | **Disk Alanı Temizleme Modu:** Tüm tablolardaki satırları siler (`TRUNCATE`), partition/indeks yapısını koruyarak diski boşaltır | 0 satır | ~1 sn / ~8 MB |

---

### 3. İstatistik Güncelleme, Doğrulama ve Sorgu Testleri

Veri yüklendikten sonra Materialized View yenilenir, `ANALYZE` çalıştırılır ve kurulum doğrulanır:

```powershell
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 02_indexes\refresh_materialized_view.sql
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -c "ANALYZE;"
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 04_docs\verify_setup.sql
```

* Yeni 3NF şema analitik sorguları: `03_queries/analytics_queries.sql`
* Eski (`legacy_*`) şema eşdeğer sorguları: `05_legacy_queries/legacy_analytics_queries.sql`
* Ölçüm prosedürü: [`04_docs/BENCHMARK_GUIDE.md`](04_docs/BENCHMARK_GUIDE.md)

### 4. ETL Saklı Yordamları, Hata İzolasyonu ve Tetikleyici Testi (`06_etl_and_triggers/`)

`--sadece-legacy` ile doldurulmuş veritabanı üzerinden eski tablolardan yeni 3NF tablolara tam ETL aktarımı, harici CSV doğrulaması ve 3 tetikleyicinin testi:

```powershell
# 1. Eski tablolardan yeni 3NF şemaya tam aktarım (+ Materialized View yenileme)
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -c "CALL public.sp_tum_verileri_aktar('2020-01-01', CURRENT_DATE);"

# 2. Harici hatalı CSV dosyasının (FR-040 / FR-091) doğrulamalı aktarımı
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -c "\copy public.staging_csv_kampanya_metrik(kampanya_kodu, veri_tarihi, gosterim, tiklama, erisim, maliyet, donusum, donusum_degeri, kaynak) FROM 'ornek_csv_yukleme_hatali.csv' WITH (FORMAT csv, HEADER true);"
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -c "CALL public.sp_csv_metrik_aktar('ornek_csv_yukleme_hatali.csv', 2);"

# 3. Mutabakat, %100 hata ayıklama başarısı ve 3 tetikleyici doğrulaması
& $psql -U postgres -d vtys_proje -v ON_ERROR_STOP=1 -f 06_etl_and_triggers\04_test_and_verify_etl.sql
```

---

## 📊 Gerçek Benchmark Sonuçları (`--mod standart`, 11.15M Metrik Satırı)

PostgreSQL 18 üzerinde `ANALYZE;` sonrası `EXPLAIN (ANALYZE, BUFFERS)` ile ölçülmüş ve `public.sorgu_olcumu` tablosuna kaydedilmiş gerçek performans kıyaslaması (detaylı sorgu planları: [`04_docs/BENCHMARK_RESULTS_STANDART.md`](04_docs/BENCHMARK_RESULTS_STANDART.md)):

| Sorgu Adı | Eski Yapı (`ESKI`) | Yeni 3NF Şema (`YENI`) | Hızlanma | Satır (`ESKI = YENI`) |
| :--- | :---: | :---: | :---: | :---: |
| **`KPI_OZETI`** | 1.657,28 ms | **110,52 ms** | **14.99x** | 1 = 1 |
| **`HAREKETLI_7_GUN`** | 551,73 ms | **461,38 ms** | **1.20x** | 45.000 = 45.000 |
| **`DOD_WOW`** | 1.150,09 ms | **101,62 ms** | **11.32x** | 5.000 = 5.000 |
| **`MARKA_TOP_5`** | 136,29 ms | **96,70 ms** | **1.41x** | 250 = 250 |
| **`HIERARCHICAL_DRILLDOWN`** | 15.615,34 ms | **2.700,06 ms** | **5.78x** | 30.250 = 30.250 |
| **TOPLAM (5 Sorgu)** | **19.110,73 ms** | **3.470,28 ms** | **5.51x** | **5/5 Birebir Eşit** |

---

## 🧪 Enjekte Edilen 4 Hata Türü (`HATALI_VERI_KONTROL` Tablosu)

Veri üretici çalıştığında `seed = 202610` ile aşağıdaki hataları bilerek eski tablolara ve CSV dosyasına enjekte eder:

1. **Tip 1 (`FR-037` - `TIP1_NEGATIF_DEGER`):** `legacy_kampanya_gunluk` (250 satır) ve `legacy_reklam_grubu_gunluk` (250 satır) tablolarında negatif maliyet (`-250.75`) ve negatif tıklama (`-15`).
2. **Tip 2 (`FR-038` - `TIP2_TIKLAMA_ASIMI`):** `legacy_kampanya_gunluk` (250 satır) ve `legacy_reklam_grubu_gunluk` (250 satır) tablolarında `tiklama > gosterim` olan satırlar.
3. **Tip 3 (`FR-039` - `TIP3_TANIMSIZ_KAMPANYA`):** `legacy_kampanya_gunluk` (200 satır) ve `legacy_skor_gunluk` (100 satır) tablolarında `legacy_kampanya_bilgi` tablosunda karşılığı olmayan (`GHOST_CMP_0001` .. `GHOST_CMP_0200`) yetim kayıtlar.
4. **Tip 4 (`FR-040` - `TIP4_CSV_TEKRAR_KAYIT`):** `ornek_csv_yukleme_hatali.csv` içerisinde aynı `(kampanya_kodu, veri_tarihi)` anahtarına sahip 150 adet tekrar eden (duplicate) kayıt + 50 adet Tip 1/Tip 2 hatalı kayıt.

---

## 🖥️ Dashboard Arayüzü ve Canlı PostgreSQL Bağlantısı (`dashboard/` + `backend/`)

Rapor Bölüm 8'deki 3 ekranın (Genel Bakış, Veri Aktarımı/ETL, Performans Kıyaslama) React + Vite uygulaması.  
- **GitHub Pages (Statik Yayım):** `main` dalına her push'ta GitHub Actions ile derlenip yayınlanır (`.github/workflows/pages.yml`); yerel arka uç sunucusu olmadığında otomatik olarak tarayıcı içi örnek veriye (`mock.js`) düşer.
- **Yerel Canlı Mod (`localhost` ↔ PostgreSQL):** `backend/server.py` çalıştırıldığında tüm ekranlar doğrudan yerel `vtys_proje` veritabanına (`v_kampanya_ozet`, `v_aktarim_raporu`, `AKTARIM_HATASI`, `SORGU_OLCUMU`, `sp_csv_metrik_aktar()`) bağlanır ve üst çubukta **`● PostgreSQL Canlı`** rozeti görünür.

**1. Terminal (Arka Uç REST API — Port 5000):**
```powershell
pip install -r backend/requirements.txt
python backend/server.py
```

**2. Terminal (React + Vite Arayüzü — Port 5173):**
```powershell
cd dashboard
npm.cmd install
npm.cmd run dev   # http://127.0.0.1:5173
```

### 🔐 Google ile Giriş (FR-001..007, FR-088)

`GOOGLE_CLIENT_ID` tanımlı değilse uygulama **demo modunda** çalışır ve kimlik doğrulanmaz (GitHub Pages yayını da böyledir). Gerçek girişi açmak için:

1. [Google Cloud Console → Credentials](https://console.cloud.google.com/apis/credentials) → **Create credentials → OAuth client ID → Web application**.
2. **Authorized JavaScript origins** alanına `http://localhost` ve `http://localhost:5173` ekleyin. Redirect URI ve client secret gerekmez.
3. `backend/.env.example` dosyasını `backend/.env` olarak kopyalayıp `GOOGLE_CLIENT_ID`, `YONETICI_EPOSTALAR`, `IZINLI_EPOSTALAR` ve `SECRET_KEY` değerlerini doldurun.
4. Arka ucu yeniden başlatıp arayüzü `http://localhost:5173` adresinden açın (`127.0.0.1` değil; Google kayıtlı adresle birebir eşleşme ister).

ID token'ı arka uç doğrular (`backend/auth.py`: imza, `aud`, `iss`, süre, izinli e-posta listesi). Yalnızca `IZINLI_EPOSTALAR` ve `YONETICI_EPOSTALAR` listelerindeki hesaplar girebilir; alan adına göre toplu izin yoktur. İlk kez giren kişi `KULLANICI` tablosuna **Kullanıcı** rolüyle eklenir; `YONETICI_EPOSTALAR` listesindekiler **Yönetici** olur. Veri Aktarımı, CSV yükleme ve Performans Kıyaslama uçları sunucuda da yalnızca Yönetici'ye açıktır. `veri_uretici.py` `KULLANICI` tablosunu sıfırlar; sonrasında yeniden giriş yapmak gerekir.

Testler (şeması yüklü veritabanı gerekir): `python -m unittest discover backend`

macOS'ta 5000 portu doluysa iki terminalde de `API_PORT=5050` tanımlayın.

### 📧 Bütçe Aşımı E-Posta Bildirimi (SMTP — FR-066, FR-086, FR-087)

`KAMPANYA_GUNLUK_METRIK` tablosuna bütçeyi aşan bir harcama işlendiğinde PostgreSQL `trg_butce_asimi_bildirim` tetikleyicisi `BILDIRIM_KUYRUGU` tablosuna `'BEKLIYOR'` durumunda uyarı kaydı açar. Gerçek e-posta gönderimini açmak için `backend/.env` dosyasına şu satırları ekleyin:

```env
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USER=gonderici_gmailiniz@gmail.com
SMTP_PASS=16_haneli_gmail_uygulama_sifresi
BILDIRIM_ALICILAR=alici_yonetici@gmail.com
```

Ardından Yönetici panelindeki (Ekran 2) **Bütçe Aşımı Bildirim Kuyruğu** kartından **Bütçe Aşımı Tetikle (Trigger)** ve **Bekleyenleri E-Posta Gönder (SMTP)** butonlarıyla canlı uyarı e-postası gönderilebilir.

Rapor için ekran görüntüleri: `ekran_goruntuleri/`. Ayrıntılar: [`dashboard/README.md`](dashboard/README.md)

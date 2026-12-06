# Dashboard — Arayüz Prototipi (Rapor v3, Bölüm 8)

React + Vite ile yazılmış, raporun 8. bölümündeki 3 ekranı birebir karşılayan arayüz prototipi.

| Ekran | Gereksinimler | Veri kaynağı (gerçek sistemde) |
| --- | --- | --- |
| Giriş (Google OAuth 2.0) | FR-001..007, FR-088 | KULLANICI |
| 1 · Genel Bakış + drill-down | FR-078..082, FR-089/090, FR-092, NFR-011/012 | `v_kampanya_ozet`, REKLAM_GRUBU_GUNLUK_METRIK |
| 2 · Veri Aktarımı (yalnızca Yönetici) | FR-083, FR-057, FR-061, FR-091 | `v_aktarim_raporu`, AKTARIM_HATASI, HATALI_VERI_KONTROL |
| 3 · Performans Kıyaslama | FR-077, FR-084 | SORGU_OLCUMU |

> **Not:** Şu an veriler `src/data/mock.js` içinde, `veri_uretici.py` ile aynı adlandırmayla (MRK0001, ACC_GOOGLE_0001, CMP_000001…)
> tarayıcıda üretilen **örnek verilerdir**. Benchmark süreleri temsilidir. Arka uç (FastAPI/Node) hazır olduğunda yalnızca
> `src/api.js` içindeki fonksiyonlar `fetch('/api/...')` çağrılarına çevrilecek (FR-051).
> CSV yükleme kutusu `ornek_csv_yukleme_hatali.csv` dosyasını gerçekten doğrular (1.000 geçerli, 150 mükerrer, 25 negatif, 25 tıklama aşımı).

## Çalıştırma

```powershell
cd dashboard
npm install
npm run dev        # http://localhost:5173
```

## Rapor için ekran görüntüleri

Dev sunucusu açıkken ayrı bir terminalde:

```powershell
npm run ekran      # ../ekran_goruntuleri/*.png (Chrome veya Edge gerekir)
```

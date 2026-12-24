// ============================================================================
// PROTOTİP VERİ KATMANI
// Bu dosyadaki veriler, veri_uretici.py ile aynı adlandırma kurallarına
// (MRK0001, ACC_GOOGLE_0001, CMP_000001 ...) uyan, tarayıcıda deterministik
// üretilen ÖRNEK verilerdir. Satırların şekli raporlama görünümleriyle
// (v_kampanya_ozet, v_aktarim_raporu, SORGU_OLCUMU) birebir aynıdır;
// arka uç API hazır olduğunda yalnızca src/api.js değişecektir (FR-051).
// ============================================================================

function mulberry32(seed) {
  return function () {
    seed |= 0
    seed = (seed + 0x6d2b79f5) | 0
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}
const rng = mulberry32(20261206)
const uni = (a, b) => a + rng() * (b - a)
const pick = (arr) => arr[Math.floor(rng() * arr.length)]

export const BUGUN = '2026-12-06'
const GUN_SAYISI = 120

export const MARKA_ISIMLERI = [
  'Trendyol', 'Hepsiburada', 'Getir', 'Yemeksepeti', 'N11',
  'Boyner', 'LC Waikiki', 'DeFacto', 'Koton', 'Mavi',
  'Teknosa', 'MediaMarkt', 'Vatan Bilgisayar', 'Monster Notebook', 'Casper',
  'THY', 'Pegasus', 'Obilet', 'Enuygun', 'Jolly Tur',
  'Garanti BBVA', 'İş Bankası', 'Akbank', 'Yapı Kredi', 'QNB Finansbank',
  'Turkcell', 'Vodafone TR', 'Türk Telekom', 'Superonline', 'Millenicom',
  'Arçelik', 'Beko', 'Vestel', 'Karaca', 'Paşabahçe',
  'Migros', 'CarrefourSA', 'Şok Market', 'A101', 'File Market',
  'Sahibinden', 'Hepsiemlak', 'Arabam.com', 'Letgo', 'Dolap',
  'Flo', 'InStreet', 'Skechers TR', 'Decathlon TR', 'Koçtaş',
]

export const PLATFORMLAR = [
  { platform_id: 1, ad: 'Google Ads', kisa: 'GOOGLE' },
  { platform_id: 2, ad: 'Meta Ads', kisa: 'META' },
  { platform_id: 3, ad: 'TikTok Ads', kisa: 'TIKTOK' },
]

export const HEDEFLER = ['SATIS', 'WEB_TRAFIGI', 'MARKA_BILINIRLIGI', 'UYGULAMA_YUKLEME', 'POTANSIYEL_MUSTERI']
export const HEDEF_ETIKET = {
  SATIS: 'Satış',
  WEB_TRAFIGI: 'Web Trafiği',
  MARKA_BILINIRLIGI: 'Marka Bilinirliği',
  UYGULAMA_YUKLEME: 'Uygulama Yükleme',
  POTANSIYEL_MUSTERI: 'Potansiyel Müşteri',
}
const TEKLIF = ['MAKSIMUM_TIKLAMA', 'HEDEF_CPA', 'HEDEF_ROAS', 'MAKSIMUM_DONUSUM', 'MANUEL_CPC']
const DURUMLAR = ['Aktif', 'Aktif', 'Aktif', 'Duraklatıldı', 'Bitti', 'Taslak']

export const markalar = MARKA_ISIMLERI.map((ad, i) => ({
  marka_id: i + 1,
  marka_kodu: `MRK${String(i + 1).padStart(4, '0')}`,
  ad,
}))

const HESAP_SAYISI = 200
export const hesaplar = Array.from({ length: HESAP_SAYISI }, (_, i) => {
  const h_id = i + 1
  const m = markalar[i % markalar.length]
  const p = PLATFORMLAR[i % PLATFORMLAR.length]
  return {
    hesap_id: h_id,
    marka_id: m.marka_id,
    platform_id: p.platform_id,
    hesap_kodu: `ACC_${p.kisa}_${String(h_id).padStart(4, '0')}`,
    ad: `${m.ad} - ${p.ad} Hesabı #${h_id}`,
    para_birimi: 'TRY',
  }
})

// Prototipte tarayıcı performansı için 600 kampanya (gerçek sistemde 5.000)
const KAMPANYA_SAYISI = 600
export const kampanyalar = Array.from({ length: KAMPANYA_SAYISI }, (_, i) => {
  const k_id = i + 1
  const h = hesaplar[i % HESAP_SAYISI]
  const m = markalar[h.marka_id - 1]
  const p = PLATFORMLAR[h.platform_id - 1]
  const hedef = HEDEFLER[k_id % HEDEFLER.length]
  const butce_turu = k_id % 3 !== 0 ? 'GUNLUK' : 'TOPLAM'
  return {
    kampanya_id: k_id,
    hesap_id: h.hesap_id,
    kampanya_kodu: `CMP_${String(k_id).padStart(6, '0')}`,
    kampanya_adi: `${m.ad} ${p.kisa} ${HEDEF_ETIKET[hedef]} Kampanyası #${k_id}`,
    hedef,
    teklif_stratejisi: TEKLIF[k_id % TEKLIF.length],
    durum: DURUMLAR[k_id % DURUMLAR.length],
    butce: butce_turu === 'GUNLUK' ? Math.round(uni(1500, 25000) * 100) / 100 : Math.round(uni(50000, 500000) * 100) / 100,
    butce_turu,
    // kampanya ölçeği ve verimlilik karakteri
    _olcek: uni(0.3, 2.2),
    _ctr: uni(0.012, 0.055),
    _cvr: uni(0.01, 0.07),
    _cpc: uni(1.4, 9.5),
    _aov: uni(180, 900),
  }
})

export function tarihEkle(iso, gun) {
  const d = new Date(iso + 'T00:00:00Z')
  d.setUTCDate(d.getUTCDate() + gun)
  return d.toISOString().slice(0, 10)
}
export const TARIHLER = Array.from({ length: GUN_SAYISI }, (_, i) => tarihEkle(BUGUN, i - GUN_SAYISI))

// KAMPANYA_GUNLUK_METRIK — kampanya_id -> tarih dizisine paralel metrik dizisi
export const metrikler = new Map()
for (const k of kampanyalar) {
  const satirlar = []
  const trend = uni(-0.003, 0.006)
  for (let g = 0; g < TARIHLER.length; g++) {
    const dow = new Date(TARIHLER[g] + 'T00:00:00Z').getUTCDay()
    const haftasonu = dow === 0 || dow === 6 ? uni(0.65, 0.75) : 1 // FR-034
    const aktif = k.durum === 'Taslak' ? 0 : k.durum === 'Bitti' && g > 30 ? 0 : 1
    const f = k._olcek * haftasonu * (1 + trend * g) * uni(0.8, 1.2) * aktif
    const gosterim = Math.round(24000 * f)
    const tiklama = Math.round(gosterim * k._ctr * uni(0.85, 1.15))
    const maliyet = Math.round(tiklama * k._cpc * uni(0.9, 1.1) * 100) / 100
    const donusum = Math.round(tiklama * k._cvr * uni(0.7, 1.3))
    const donusum_degeri = Math.round(donusum * k._aov * uni(0.85, 1.15) * 100) / 100
    satirlar.push({ gosterim, tiklama, erisim: Math.round(gosterim * uni(0.62, 0.8)), maliyet, donusum, donusum_degeri })
  }
  metrikler.set(k.kampanya_id, satirlar)
}

// KAMPANYA_GUNLUK_SKOR — marka bazında karakteristik skor profili
export const SKOR_ALANLARI = [
  ['farkindalik_skoru', 'Farkındalık'],
  ['degerlendirme_skoru', 'Değerlendirme'],
  ['donusum_skoru', 'Dönüşüm'],
  ['medya_skoru', 'Medya'],
  ['kreatif_skoru', 'Kreatif'],
  ['etkinlik_skoru', 'Etkinlik'],
]
export const markaSkorProfili = new Map(
  markalar.map((m) => [m.marka_id, Object.fromEntries(SKOR_ALANLARI.map(([k]) => [k, Math.round(uni(42, 92))]))]),
)

// REKLAM_GRUBU + REKLAM_GRUBU_GUNLUK_METRIK (kampanya metriğinin paylaştırılmasıyla)
const GRUP_ADLARI = ['Geniş Kitle', 'Yeniden Pazarlama', 'Benzer Kitle', 'Marka Anahtar Kelime', 'Rakip Anahtar Kelime', 'İlgi Alanı', 'Sepet Terk']
export function reklamGruplari(kampanya_id) {
  const r = mulberry32(kampanya_id * 7919)
  const adet = 3 + Math.floor(r() * 4)
  const agirliklar = Array.from({ length: adet }, () => 0.3 + r())
  const toplam = agirliklar.reduce((a, b) => a + b, 0)
  const k = kampanyalar[kampanya_id - 1]
  return agirliklar.map((w, i) => ({
    reklam_grubu_id: kampanya_id * 10 + i,
    platform_reklam_grubu_kodu: `ADG_${String(kampanya_id).padStart(6, '0')}_${i + 1}`,
    ad: `${GRUP_ADLARI[(kampanya_id + i) % GRUP_ADLARI.length]} ${i + 1}`,
    durum: i === adet - 1 && k.durum !== 'Aktif' ? 'Duraklatıldı' : k.durum === 'Taslak' ? 'Taslak' : 'Aktif',
    max_teklif: Math.round(k._cpc * (1.2 + r()) * 100) / 100,
    pay: w / toplam,
    ctrCarpani: 0.75 + r() * 0.5,
    cpcCarpani: 0.8 + r() * 0.45,
    cvrCarpani: 0.6 + r() * 0.9,
    tohum: kampanya_id * 31 + i,
  }))
}

// ---------------------------------------------------------------------------
// v_aktarim_raporu + AKTARIM_HATASI + HATALI_VERI_KONTROL (Ekran 2)
// ---------------------------------------------------------------------------
export const hataliVeriKontrol = [
  { kontrol_id: 1, kaynak_tablo: 'legacy_kampanya_gunluk', hata_turu: 'NEGATIF_DEGER', adet: 250, seed_degeri: 42 },
  { kontrol_id: 2, kaynak_tablo: 'legacy_kampanya_gunluk', hata_turu: 'TIKLAMA_ASIMI', adet: 250, seed_degeri: 42 },
  { kontrol_id: 3, kaynak_tablo: 'legacy_kampanya_gunluk', hata_turu: 'TANIMSIZ_KAMPANYA', adet: 200, seed_degeri: 42 },
  { kontrol_id: 4, kaynak_tablo: 'legacy_skor_gunluk', hata_turu: 'TANIMSIZ_KAMPANYA', adet: 100, seed_degeri: 42 },
  { kontrol_id: 5, kaynak_tablo: 'legacy_reklam_grubu_gunluk', hata_turu: 'NEGATIF_DEGER', adet: 300, seed_degeri: 42 },
  { kontrol_id: 6, kaynak_tablo: 'ornek_csv_yukleme', hata_turu: 'MUKERRER_KAYIT', adet: 150, seed_degeri: 42 },
  { kontrol_id: 7, kaynak_tablo: 'ornek_csv_yukleme', hata_turu: 'NEGATIF_DEGER', adet: 25, seed_degeri: 42 },
  { kontrol_id: 8, kaynak_tablo: 'ornek_csv_yukleme', hata_turu: 'TIKLAMA_ASIMI', adet: 25, seed_degeri: 42 },
]

export const aktarimRaporu = [
  { calistirma_id: 7, kaynak_tablo: 'ornek_csv_yukleme_hatali.csv', baslangic: '2026-12-06 09:14:02', bitis: '2026-12-06 09:14:05', okunan: 1200, yazilan: 1000, reddedilen: 200, durum: 'BASARILI' },
  { calistirma_id: 6, kaynak_tablo: 'legacy_skor_gunluk', baslangic: '2026-12-06 03:21:40', bitis: '2026-12-06 03:24:58', okunan: 365100, yazilan: 365000, reddedilen: 100, durum: 'BASARILI' },
  { calistirma_id: 5, kaynak_tablo: 'legacy_reklam_grubu_gunluk', baslangic: '2026-12-06 03:08:11', bitis: '2026-12-06 03:21:39', okunan: 730300, yazilan: 730000, reddedilen: 300, durum: 'BASARILI' },
  { calistirma_id: 4, kaynak_tablo: 'legacy_kampanya_gunluk', baslangic: '2026-12-06 03:02:37', bitis: '2026-12-06 03:08:10', okunan: 365700, yazilan: 365000, reddedilen: 700, durum: 'BASARILI' },
  { calistirma_id: 3, kaynak_tablo: 'legacy_kampanya_bilgi', baslangic: '2026-12-06 03:00:05', bitis: '2026-12-06 03:02:36', okunan: 5000, yazilan: 5000, reddedilen: 0, durum: 'BASARILI' },
  { calistirma_id: 2, kaynak_tablo: 'legacy_kampanya_gunluk', baslangic: '2026-12-05 03:02:12', bitis: '2026-12-05 03:02:49', okunan: 365700, yazilan: 0, reddedilen: 0, durum: 'HATALI' },
  { calistirma_id: 1, kaynak_tablo: 'legacy_kampanya_bilgi', baslangic: '2026-12-05 03:00:03', bitis: '2026-12-05 03:02:10', okunan: 5000, yazilan: 5000, reddedilen: 0, durum: 'BASARILI' },
].map((c) => {
  const sure = (new Date(c.bitis.replace(' ', 'T')) - new Date(c.baslangic.replace(' ', 'T'))) / 1000
  return {
    ...c,
    gecen_sure_sn: sure,
    basari_yuzdesi: c.okunan ? Math.round((c.yazilan / c.okunan) * 10000) / 100 : null,
    kaydedilen_hata_sayisi: c.calistirma_id === 2 ? 1 : c.reddedilen,
  }
})

const HATA_SABLON = [
  { hata_kodu: '23514', tur: 'NEGATIF_DEGER', mesaj: 'new row for relation "kampanya_gunluk_metrik" violates check constraint "chk_kmp_metrik_maliyet"', satir: () => ({ maliyet: -Math.round(uni(10, 900) * 100) / 100, gosterim: Math.round(uni(5000, 30000)), tiklama: Math.round(uni(80, 900)) }) },
  { hata_kodu: '23514', tur: 'TIKLAMA_ASIMI', mesaj: 'new row for relation "kampanya_gunluk_metrik" violates check constraint "chk_kmp_metrik_tiklama_gosterim"', satir: () => ({ gosterim: 400, tiklama: 1950, maliyet: 450.0 }) },
  { hata_kodu: '23503', tur: 'TANIMSIZ_KAMPANYA', mesaj: 'insert or update on table "kampanya_gunluk_metrik" violates foreign key constraint "kampanya_gunluk_metrik_kampanya_id_fkey"', satir: () => ({ maliyet: Math.round(uni(100, 3000) * 100) / 100, gosterim: Math.round(uni(5000, 30000)), tiklama: Math.round(uni(80, 900)) }), yetim: true },
  { hata_kodu: '23505', tur: 'MUKERRER_KAYIT', mesaj: 'duplicate key value violates unique constraint "kampanya_gunluk_metrik_pkey"', satir: () => ({ maliyet: Math.round(uni(100, 3000) * 100) / 100, gosterim: Math.round(uni(5000, 30000)), tiklama: Math.round(uni(80, 900)) }) },
]
export const aktarimHatalari = Array.from({ length: 64 }, (_, i) => {
  const s = HATA_SABLON[i % HATA_SABLON.length]
  const calistirma_id = s.tur === 'MUKERRER_KAYIT' ? 7 : s.tur === 'NEGATIF_DEGER' && i % 3 === 0 ? 5 : 4
  const kod = s.yetim ? `CMP_9${String(Math.floor(uni(10000, 99999))).padStart(5, '0')}` : pick(kampanyalar).kampanya_kodu
  return {
    hata_id: 1000 + i,
    calistirma_id,
    hata_kodu: s.hata_kodu,
    hata_turu: s.tur,
    mesaj: s.mesaj,
    kaynak_satir: { kampanya_kodu: kod, veri_tarihi: pick(TARIHLER.slice(-40)), ...s.satir() },
    zaman: `2026-12-06 0${calistirma_id === 7 ? '9:14:0' + (i % 6) : '3:0' + (i % 9) + ':' + String(10 + (i % 50)).padStart(2, '0')}`,
  }
})

// ---------------------------------------------------------------------------
// SORGU_OLCUMU (Ekran 3) — TEMSİLİ değerler; gerçek ölçümler
// EXPLAIN (ANALYZE, BUFFERS) sonuçları geldiğinde bu tablodan okunacaktır.
// ---------------------------------------------------------------------------
export const SORGULAR = [
  { kod: 'Q1', ad: 'KPI Özeti (Marka + Tarih Filtresi)', aciklama: 'Seçilen marka/platform/tarih için toplam gösterim, tıklama, harcama, dönüşüm ve ortalama CTR/CPC/CPA.', yeniYapi: 'v_kampanya_ozet + B-Tree (veri_tarihi) + partition pruning' },
  { kod: 'Q2', ad: '7 Günlük Hareketli Ortalama', aciklama: 'Kampanya başına son 7 günlük hareketli harcama ve CTR (window function, FR-069).', yeniYapi: 'B-Tree (veri_tarihi) + partition pruning' },
  { kod: 'Q3', ad: 'DoD / WoW Karşılaştırma', aciklama: 'Bugün vs dün vs geçen haftanın aynı günü (self-join, FR-070).', yeniYapi: 'B-Tree (veri_tarihi) + partition pruning' },
  { kod: 'Q4', ad: 'Marka Bazında İlk 5 Kampanya', aciklama: 'Her markada en yüksek harcamalı ilk 5 kampanya (ROW_NUMBER, FR-071).', yeniYapi: 'FK join (MARKA→HESAP→KAMPANYA) + B-Tree' },
  { kod: 'Q5', ad: 'Hiyerarşik Drill-Down ve Mutabakat', aciklama: 'Marka→Hesap→Kampanya→Reklam Grubu toplamları ve grup/kampanya uyumsuzluğu (FR-072, FR-074).', yeniYapi: 'FK + kompozit PK indeksleri' },
]
export const OLCEKLER = {
  hizli: { etiket: 'Hızlı (~1,08 M satır)', carpan: 0.11, satir: 1080000 },
  standart: { etiket: 'Standart (~11,15 M satır)', carpan: 1, satir: 11150000 },
  tam: { etiket: 'Tam (~21,9 M satır)', carpan: 1.96, satir: 21900000 },
}
const TABAN_MS = {
  Q1: { ESKI: 8420, YENI: 46.3 },
  Q2: { ESKI: 15230, YENI: 612.8 },
  Q3: { ESKI: 6915, YENI: 188.4 },
  Q4: { ESKI: 11870, YENI: 941.2 },
  Q5: { ESKI: 21460, YENI: 1385.6 },
}
export function sorguOlcumleri(olcek) {
  const { carpan, satir } = OLCEKLER[olcek]
  return SORGULAR.flatMap((q, i) =>
    ['ESKI', 'YENI'].map((yapi) => ({
      olcum_id: i * 2 + (yapi === 'YENI' ? 2 : 1),
      sorgu_adi: `${q.kod} - ${q.ad}`,
      yapi,
      sure_ms: Math.round(TABAN_MS[q.kod][yapi] * (yapi === 'ESKI' ? carpan : Math.pow(carpan, 0.55)) * 1000) / 1000,
      satir_sayisi: q.kod === 'Q4' ? 250 : q.kod === 'Q1' ? 1 : Math.round(satir / (q.kod === 'Q5' ? 40 : 730)),
      plan:
        yapi === 'ESKI'
          ? `Hash Join  (cost=48211.40..${Math.round(912000 * carpan)}.55 rows=${Math.round(satir / 30)})\n  Hash Cond: (g.kampanya_kodu = b.kampanya_kodu)\n  ->  Seq Scan on legacy_kampanya_gunluk g  (rows=${satir})\n        Filter: ((veri_tarihi >= '2026-11-06') AND (veri_tarihi <= '2026-12-05'))\n  ->  Hash  ->  Seq Scan on legacy_kampanya_bilgi b  (rows=5000)\nBuffers: shared read=${Math.round(118000 * carpan)}`
          : `Append  (cost=0.43..${Math.round(21000 * Math.pow(carpan, 0.5))}.12 rows=${Math.round(satir / 730)})\n  Subplans Removed: 23\n  ->  Index Scan using kampanya_gunluk_metrik_2026_11_pkey on kampanya_gunluk_metrik_2026_11\n        Index Cond: ((veri_tarihi >= '2026-11-06') AND (veri_tarihi <= '2026-12-05'))\n  ->  Index Scan using kampanya_gunluk_metrik_2026_12_pkey on kampanya_gunluk_metrik_2026_12\nBuffers: shared hit=${Math.round(3100 * Math.pow(carpan, 0.5))}`,
      zaman: '2026-12-06 04:10:00',
    })),
  )
}

export const kullanicilar = [
  { kullanici_id: 1, ad_soyad: 'Kerem Rıza Özerdem', eposta: 'kerem.ozerdem@adin.ai', rol: 'Yönetici' },
  { kullanici_id: 6, ad_soyad: 'Demo Kullanıcı', eposta: 'demo.kullanici@adin.ai', rol: 'Kullanıcı' },
]

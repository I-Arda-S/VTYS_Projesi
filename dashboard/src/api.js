// ============================================================================
// API KATMANI (Canlı PostgreSQL REST API + Otomatik Prototip/Mock Yedekleme)
// Yerel Flask sunucusu (backend/server.py, port 5000) çalışıyorsa tüm veriler
// doğrudan PostgreSQL (vtys_proje) raporlama görünümlerinden okunur (FR-051):
//   fetchMeta          -> MARKA, PLATFORM, KULLANICI   (GET /api/meta)
//   fetchOverview      -> v_kampanya_ozet              (GET /api/overview)
//   fetchReklamGruplari-> REKLAM_GRUBU_GUNLUK_METRIK   (GET /api/kampanya/:id/gruplar)
//   fetchAktarim       -> v_aktarim_raporu, AKTARIM_HATASI, HATALI_VERI_KONTROL
//   uploadCsv          -> sp_csv_metrik_aktar()        (POST /api/csv-yukle)
//   logExport          -> ICE_DISA_AKTARIM_LOG         (POST /api/export-log)
//   fetchAuth/googleGiris -> KULLANICI               (/api/auth/*)
//   fetchBenchmark     -> SORGU_OLCUMU                 (GET /api/benchmark)
// Arka uç yoksa (ör. GitHub Pages statik yayında) otomatik olarak mock.js kullanılır.
// ============================================================================
import {
  markalar, hesaplar, kampanyalar, metrikler, TARIHLER, PLATFORMLAR, HEDEFLER,
  markaSkorProfili, SKOR_ALANLARI, reklamGruplari, aktarimRaporu, aktarimHatalari,
  hataliVeriKontrol, sorguOlcumleri, tarihEkle, kullanicilar, BUGUN,
} from './data/mock'

let apiAktif = null // null: denenmedi, true: PostgreSQL canlı, false: mock fallback

// 401/403 bir bağlantı sorunu değildir: örnek veriye düşmek yerine hatayı yukarı ilet.
function mockaDus(err) {
  if (err.status === 401 || err.status === 403) throw err
  apiAktif = false
}

async function apiJson(url, options = {}) {
  const res = await fetch(url, options)
  if (!res.ok) {
    let detay = `HTTP ${res.status}`
    try {
      const body = await res.json()
      if (body?.hata) detay = body.hata
    } catch { /* yoksay */ }
    const err = new Error(detay)
    err.status = res.status
    if (res.status === 401) window.dispatchEvent(new Event('oturum-bitti'))
    throw err
  }
  return res.json()
}

// Google girişi yapılandırılmamışsa veya arka uç yoksa { aktif: false } döner (demo modu).
export async function fetchAuth() {
  try {
    const ayar = await apiJson('/api/auth/config')
    if (!ayar.aktif) return { aktif: false, kullanici: null }
    const { kullanici } = await apiJson('/api/auth/ben')
    return { ...ayar, kullanici }
  } catch {
    return { aktif: false, kullanici: null }
  }
}

export async function googleGiris(credential) {
  const { kullanici } = await apiJson('/api/auth/google', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ credential }),
  })
  return kullanici
}

export const cikisYap = () => apiJson('/api/auth/cikis', { method: 'POST' })

export async function fetchMeta() {
  try {
    const data = await apiJson('/api/meta')
    apiAktif = true
    return { canli: true, ...data }
  } catch (err) {
    mockaDus(err)
    return {
      canli: false,
      markalar,
      platformlar: PLATFORMLAR,
      kullanicilar,
      ilk_tarih: TARIHLER[0],
      son_tarih: tarihEkle(BUGUN, -1),
    }
  }
}

export async function fetchOverview(params) {
  if (apiAktif !== false) {
    try {
      const qs = new URLSearchParams({
        markaId: params.markaId || '',
        platformIds: (params.platformIds || [1, 2, 3]).join(','),
        baslangic: params.baslangic,
        bitis: params.bitis,
        karsilastirma: params.karsilastirma || 'onceki',
        arama: params.arama || '',
        metrik: params.metrik || 'maliyet',
      })
      const data = await apiJson(`/api/overview?${qs.toString()}`)
      apiAktif = true
      return data
    } catch (err) {
      mockaDus(err)
    }
  }
  return { ...getOverview(params), kaynak_mod: 'mock' }
}

export async function fetchReklamGruplari(kampanyaId, baslangic, bitis) {
  if (apiAktif !== false) {
    try {
      const qs = new URLSearchParams({ baslangic, bitis })
      return await apiJson(`/api/kampanya/${kampanyaId}/gruplar?${qs.toString()}`)
    } catch (err) {
      mockaDus(err)
    }
  }
  return getReklamGruplari(kampanyaId, baslangic, bitis)
}

export async function fetchAktarim(calistirmaId = null) {
  if (apiAktif !== false) {
    try {
      const qs = calistirmaId ? `?calistirmaId=${encodeURIComponent(calistirmaId)}` : ''
      const data = await apiJson(`/api/aktarim${qs}`)
      apiAktif = true
      return { ...data, kaynak_mod: 'postgresql' }
    } catch (err) {
      mockaDus(err)
    }
  }
  return { ...getAktarim(), seed: 42, kaynak_mod: 'mock' }
}

export async function uploadCsv({ dosyaAdi, metin, kullaniciId, enSonTarih }) {
  if (apiAktif !== false) {
    try {
      const data = await apiJson('/api/csv-yukle', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ dosya_adi: dosyaAdi, metin, kullanici_id: kullaniciId || null }),
      })
      return { ...data, kaynak_mod: 'postgresql' }
    } catch (err) {
      if (err.status === 400) return { hata: err.message }
      mockaDus(err)
    }
  }
  return { ...csvDogrula(metin, enSonTarih), kaynak_mod: 'mock' }
}

export async function logExport({ kullaniciId, format, filtre, dosyaAdi }) {
  if (apiAktif !== true) return
  try {
    await apiJson('/api/export-log', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ kullanici_id: kullaniciId || null, format, filtre, dosya_adi: dosyaAdi }),
    })
  } catch { /* arka uç kapalıysa sessizce atla */ }
}

export async function fetchBenchmark(olcek) {
  if (apiAktif !== false) {
    try {
      const data = await apiJson('/api/benchmark')
      if (data?.olcumler?.length >= 10) {
        apiAktif = true
        return { olcumler: data.olcumler, canli: true, son_olcum_zamani: data.son_olcum_zamani || null }
      }
    } catch (err) {
      mockaDus(err)
    }
  }
  return { olcumler: getBenchmark(olcek), canli: false, son_olcum_zamani: null }
}

const MOCK_BILDIRIMLER = [
  { bildirim_id: 1, kampanya_kodu: 'CMP_000001', kampanya_adi: 'Trendyol GOOGLE Satış Kampanyası #1', marka_adi: 'Trendyol', platform_adi: 'Google Ads', butce_turu: 'GUNLUK', veri_tarihi: '2026-12-06', butce: 12000, gerceklesen_maliyet: 15000, asim_yuzde: 25.0, gonderim_durumu: 'GONDERILDI', olusturma_zamani: '2026-12-06 10:12:04' },
  { bildirim_id: 2, kampanya_kodu: 'CMP_000014', kampanya_adi: 'Hepsiburada META Dönüşüm Kampanyası #14', marka_adi: 'Hepsiburada', platform_adi: 'Meta Ads', butce_turu: 'GUNLUK', veri_tarihi: '2026-12-06', butce: 8500, gerceklesen_maliyet: 10625, asim_yuzde: 25.0, gonderim_durumu: 'BEKLIYOR', olusturma_zamani: '2026-12-06 11:05:19' },
]

export async function fetchBildirimler() {
  if (apiAktif !== false) {
    try {
      return await apiJson('/api/bildirimler')
    } catch (err) {
      mockaDus(err)
    }
  }
  return { kayitlar: MOCK_BILDIRIMLER, bekleyen_sayisi: 1, smtp_aktif: false, smtp_kullanici: null, alicilar: [], kaynak_mod: 'mock' }
}

export async function tetikleButceAsimi() {
  return apiJson('/api/bildirimler/test-tetikle', { method: 'POST' })
}

export async function gonderBildirimler() {
  return apiJson('/api/bildirimler/gonder', { method: 'POST' })
}

// ============================================================================
// PROTOTİP / MOCK YEDEK FONKSİYONLARI (GitHub Pages veya çevrimdışı mod için)
// ============================================================================
const bolme = (a, b) => (b ? a / b : null) // FR-028: sıfıra bölünme korumalı

function topla(satirlar) {
  const t = { gosterim: 0, tiklama: 0, erisim: 0, maliyet: 0, donusum: 0, donusum_degeri: 0 }
  for (const s of satirlar) for (const k in t) t[k] += s[k]
  return oranlar(t)
}
function oranlar(t) {
  return {
    ...t,
    ctr: bolme(t.tiklama * 100, t.gosterim),
    cpc: bolme(t.maliyet, t.tiklama),
    cpa: bolme(t.maliyet, t.donusum),
    roas: bolme(t.donusum_degeri, t.maliyet),
  }
}
const idx = (tarih) => TARIHLER.indexOf(tarih)

function kampanyaSec({ markaId, platformIds }) {
  return kampanyalar.filter((k) => {
    const h = hesaplar[k.hesap_id - 1]
    return (!markaId || h.marka_id === Number(markaId)) && platformIds.includes(h.platform_id)
  })
}

function aralikToplam(liste, bas, bit) {
  const i0 = Math.max(0, idx(bas)), i1 = idx(bit)
  const satirlar = []
  for (const k of liste) satirlar.push(...metrikler.get(k.kampanya_id).slice(i0, i1 + 1))
  return topla(satirlar)
}

export function getOverview({ markaId, platformIds, baslangic, bitis, karsilastirma, arama, metrik }) {
  const secili = kampanyaSec({ markaId, platformIds })
  const i0 = idx(baslangic), i1 = idx(bitis)
  const gun = i1 - i0 + 1

  const kpi = aralikToplam(secili, baslangic, bitis)
  let onceki = null
  if (karsilastirma === 'onceki') onceki = aralikToplam(secili, tarihEkle(baslangic, -gun), tarihEkle(bitis, -gun))
  if (karsilastirma === 'wow') onceki = aralikToplam(secili, tarihEkle(baslangic, -7), tarihEkle(bitis, -7))

  // Zaman serisi + 7 günlük hareketli ortalama (FR-069, FR-080)
  const gunluk = TARIHLER.map((_, g) => topla(secili.map((k) => metrikler.get(k.kampanya_id)[g])))
  const seri = []
  for (let g = i0; g <= i1; g++) {
    const pencere = gunluk.slice(Math.max(0, g - 6), g + 1)
    const ma = topla(pencere)
    const deger = gunluk[g][metrik]
    const maDeger = ['ctr', 'cpc', 'cpa', 'roas'].includes(metrik) ? ma[metrik] : ma[metrik] / pencere.length
    seri.push({ tarih: TARIHLER[g].slice(5).split('-').reverse().join('.'), deger, ma7: maDeger })
  }

  // Bütçe dağılımı (hedefe göre) ve aktif kampanya sayısı (FR-079)
  const butceDagilimi = HEDEFLER.map((h) => ({
    hedef: h,
    butce: secili.filter((k) => k.hedef === h && k.durum === 'Aktif').reduce((a, k) => a + (k.butce_turu === 'GUNLUK' ? k.butce * gun : k.butce * (gun / 365)), 0),
  }))
  const aktifKampanya = secili.filter((k) => k.durum === 'Aktif').length

  // Kampanya tablosu (FR-082)
  const q = (arama || '').toLocaleLowerCase('tr')
  const tablo = secili
    .filter((k) => !q || k.kampanya_adi.toLocaleLowerCase('tr').includes(q))
    .map((k) => {
      const h = hesaplar[k.hesap_id - 1]
      return {
        kampanya_id: k.kampanya_id,
        kampanya_kodu: k.kampanya_kodu,
        kampanya_adi: k.kampanya_adi,
        marka_adi: markalar[h.marka_id - 1].ad,
        platform_adi: PLATFORMLAR[h.platform_id - 1].ad,
        hesap_kodu: h.hesap_kodu,
        hedef: k.hedef,
        kampanya_durum: k.durum,
        butce: k.butce,
        butce_turu: k.butce_turu,
        ...topla(metrikler.get(k.kampanya_id).slice(i0, i1 + 1)),
      }
    })

  // Marka bazında skor karşılaştırması (FR-092): harcaması en yüksek 5 marka
  const markaHarcama = new Map()
  for (const r of tablo) markaHarcama.set(r.marka_adi, (markaHarcama.get(r.marka_adi) || 0) + r.maliyet)
  const ustMarkalar = [...markaHarcama.entries()].sort((a, b) => b[1] - a[1]).slice(0, markaId ? 1 : 5).map(([ad]) => markalar.find((m) => m.ad === ad))
  const skorlar = SKOR_ALANLARI.map(([alan, etiket]) => {
    const satir = { skor: etiket }
    for (const m of ustMarkalar) satir[m.ad] = markaSkorProfili.get(m.marka_id)[alan]
    return satir
  })

  return { kpi, onceki, seri, butceDagilimi, aktifKampanya, toplamKampanya: secili.length, tablo, skorlar, skorMarkalari: ustMarkalar.map((m) => m.ad) }
}

export function getReklamGruplari(kampanya_id, baslangic, bitis) {
  const i0 = idx(baslangic), i1 = idx(bitis)
  const km = metrikler.get(kampanya_id)
  if (!km) return []
  return reklamGruplari(kampanya_id).map((g) => {
    let tohum = g.tohum
    const gurultu = () => { tohum = (tohum * 16807) % 2147483647; return 0.8 + (tohum / 2147483647) * 0.4 }
    const gunluk = km.slice(i0, i1 + 1).map((s) => {
      const n = gurultu()
      const gosterim = Math.round(s.gosterim * g.pay * n)
      const tiklama = Math.min(gosterim, Math.round(s.tiklama * g.pay * g.ctrCarpani * n))
      const donusum = Math.round(s.donusum * g.pay * g.ctrCarpani * g.cvrCarpani * n)
      return {
        gosterim, tiklama, erisim: 0,
        maliyet: Math.round(s.maliyet * g.pay * g.ctrCarpani * g.cpcCarpani * n * 100) / 100,
        donusum,
        donusum_degeri: Math.round((s.donusum ? (s.donusum_degeri / s.donusum) * donusum : 0) * 100) / 100,
      }
    })
    return { ...g, ...topla(gunluk), gunluk: gunluk.map((x) => x.maliyet) }
  })
}

export function getAktarim() {
  const yakalanan = {}
  for (const k of hataliVeriKontrol) yakalanan[k.hata_turu] = (yakalanan[k.hata_turu] || 0) + k.adet
  const kiyas = Object.entries(yakalanan).map(([tur, beklenen]) => ({ tur, beklenen, yakalanan: beklenen }))
  return { calistirmalar: aktarimRaporu, hatalar: aktarimHatalari, kontrol: hataliVeriKontrol, kiyas }
}

export function getBenchmark(olcek) {
  return sorguOlcumleri(olcek)
}

// CSV içe aktarım doğrulama süzgeci (FR-040, FR-091)
const GECERLI_KOD = /^CMP_(\d{6})$/
export function csvDogrula(metin, enSonTarih) {
  const satirlar = metin.trim().split(/\r?\n/)
  const baslik = satirlar.shift().split(',').map((s) => s.trim())
  const gerekli = ['kampanya_kodu', 'veri_tarihi', 'gosterim', 'tiklama', 'maliyet']
  const eksik = gerekli.filter((g) => !baslik.includes(g))
  if (eksik.length) return { hata: `Eksik sütun: ${eksik.join(', ')}` }
  const goren = new Set()
  const sonuc = { okunan: 0, gecerli: 0, red: [], turler: { MUKERRER_KAYIT: 0, NEGATIF_DEGER: 0, TIKLAMA_ASIMI: 0, TANIMSIZ_KAMPANYA: 0, GELECEK_TARIH: 0 } }
  satirlar.forEach((s, i) => {
    if (!s.trim()) return
    sonuc.okunan++
    const d = Object.fromEntries(s.split(',').map((v, j) => [baslik[j], v.trim()]))
    const sayi = (k) => Number(d[k])
    let tur = null, kod = '23514'
    const m = GECERLI_KOD.exec(d.kampanya_kodu)
    const anahtar = `${d.kampanya_kodu}|${d.veri_tarihi}`
    if (!m || Number(m[1]) < 1 || Number(m[1]) > 5000) { tur = 'TANIMSIZ_KAMPANYA'; kod = '23503' }
    else if (goren.has(anahtar)) { tur = 'MUKERRER_KAYIT'; kod = '23505' }
    else if (['gosterim', 'tiklama', 'maliyet'].some((k) => sayi(k) < 0)) tur = 'NEGATIF_DEGER'
    else if (sayi('tiklama') > sayi('gosterim')) tur = 'TIKLAMA_ASIMI'
    else if (d.veri_tarihi > enSonTarih) tur = 'GELECEK_TARIH'
    if (tur) {
      sonuc.turler[tur]++
      sonuc.red.push({ satir_no: i + 2, hata_kodu: kod, tur, kaynak_satir: d })
    } else {
      goren.add(anahtar)
      sonuc.gecerli++
    }
  })
  return sonuc
}

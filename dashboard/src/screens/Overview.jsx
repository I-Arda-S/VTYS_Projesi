import { Fragment, useEffect, useMemo, useState } from 'react'
import {
  ResponsiveContainer, LineChart, Line, XAxis, YAxis, Tooltip, CartesianGrid, Legend,
  PieChart, Pie, Cell, BarChart, Bar,
} from 'recharts'
import * as XLSX from 'xlsx'
import { fetchOverview, fetchReklamGruplari, logExport } from '../api'
import { markalar as mockMarkalar, PLATFORMLAR, BUGUN, TARIHLER, HEDEF_ETIKET, tarihEkle } from '../data/mock'
import { sayi, kisa, tl, tlKisa, yuzde } from '../format'

const ARALIKLAR = [
  { id: 'dun', ad: 'Dün', gun: 1 },
  { id: '7', ad: 'Son 7 Gün', gun: 7 },
  { id: '30', ad: 'Son 30 Gün', gun: 30 },
  { id: 'ozel', ad: 'Özel Aralık' },
]
const METRIKLER = [
  { id: 'maliyet', ad: 'Harcama', fmt: tlKisa },
  { id: 'gosterim', ad: 'Gösterim', fmt: kisa },
  { id: 'tiklama', ad: 'Tıklama', fmt: kisa },
  { id: 'donusum', ad: 'Dönüşüm', fmt: kisa },
  { id: 'ctr', ad: 'CTR', fmt: (v) => yuzde(v) },
  { id: 'cpc', ad: 'CPC', fmt: (v) => tl(v) },
  { id: 'cpa', ad: 'CPA', fmt: (v) => tl(v) },
]
const KPI = [
  { id: 'maliyet', ad: 'Toplam Harcama', fmt: (v) => tl(v, 0) },
  { id: 'gosterim', ad: 'Toplam Gösterim', fmt: sayi },
  { id: 'tiklama', ad: 'Toplam Tıklama', fmt: sayi },
  { id: 'donusum', ad: 'Toplam Dönüşüm', fmt: sayi },
  { id: 'ctr', ad: 'Ort. CTR', fmt: (v) => yuzde(v) },
  { id: 'cpc', ad: 'Ort. CPC', fmt: (v) => tl(v), dusukIyi: true },
  { id: 'cpa', ad: 'Ort. CPA', fmt: (v) => tl(v), dusukIyi: true },
]
const RENKLER = ['#4f46e5', '#0ea5e9', '#10b981', '#f59e0b', '#ef4444', '#8b5cf6']
const SUTUNLAR = [
  { id: 'kampanya_adi', ad: 'Kampanya', sol: true },
  { id: 'platform_adi', ad: 'Platform', sol: true },
  { id: 'kampanya_durum', ad: 'Durum', sol: true },
  { id: 'maliyet', ad: 'Harcama', fmt: (v) => tl(v, 0) },
  { id: 'gosterim', ad: 'Gösterim', fmt: sayi },
  { id: 'tiklama', ad: 'Tıklama', fmt: sayi },
  { id: 'ctr', ad: 'CTR', fmt: (v) => yuzde(v) },
  { id: 'cpc', ad: 'CPC', fmt: (v) => tl(v) },
  { id: 'cpa', ad: 'CPA', fmt: (v) => tl(v) },
  { id: 'roas', ad: 'ROAS', fmt: (v) => (v == null ? '—' : v.toFixed(2) + 'x') },
]
const SAYFA = 10

const platSinif = (ad) => {
  const k = (ad || '').toLowerCase()
  if (k.includes('google')) return 'p1'
  if (k.includes('meta')) return 'p2'
  return 'p3'
}

export default function Overview({ kullanici, meta }) {
  const markaListesi = meta?.markalar?.length ? meta.markalar : mockMarkalar
  const platformListesi = meta?.platformlar?.length ? meta.platformlar : PLATFORMLAR
  const sonVeri = meta?.son_tarih || tarihEkle(BUGUN, -1)
  const ilkVeri = meta?.ilk_tarih || TARIHLER[0]

  const [markaId, setMarkaId] = useState('')
  const [platformIds, setPlatformIds] = useState(() => platformListesi.map((p) => p.platform_id))
  const [aralik, setAralik] = useState('30')
  const [ozel, setOzel] = useState({ bas: tarihEkle(sonVeri, -13), bit: sonVeri })
  const [karsilastirma, setKarsilastirma] = useState('onceki')
  const [arama, setArama] = useState('')
  const [aramaGecikmeli, setAramaGecikmeli] = useState('')
  const [metrik, setMetrik] = useState('maliyet')
  const [siralama, setSiralama] = useState({ alan: 'maliyet', yon: -1 })
  const [sayfa, setSayfa] = useState(0)
  const [acik, setAcik] = useState(null)
  const [veri, setVeri] = useState(null)
  const [yukleniyor, setYukleniyor] = useState(true)

  useEffect(() => {
    setPlatformIds(platformListesi.map((p) => p.platform_id))
  }, [platformListesi])

  useEffect(() => {
    setOzel({ bas: tarihEkle(sonVeri, -13), bit: sonVeri })
  }, [sonVeri])

  useEffect(() => {
    const t = setTimeout(() => setAramaGecikmeli(arama), 220)
    return () => clearTimeout(t)
  }, [arama])

  // NFR-012: geçersiz tarih aralığı engellenir (bitiş >= başlangıç, gelecek tarih yok)
  const ozelHata = ozel.bit < ozel.bas ? 'Bitiş tarihi başlangıçtan önce olamaz.' : null
  const { baslangic, bitis } = useMemo(() => {
    if (aralik === 'ozel' && !ozelHata) return { baslangic: ozel.bas, bitis: ozel.bit }
    const g = ARALIKLAR.find((a) => a.id === aralik)?.gun || 30
    return { baslangic: tarihEkle(sonVeri, -(g - 1)), bitis: sonVeri }
  }, [aralik, ozel, ozelHata, sonVeri])

  useEffect(() => {
    let iptal = false
    setYukleniyor(true)
    fetchOverview({ markaId, platformIds, baslangic, bitis, karsilastirma, arama: aramaGecikmeli, metrik })
      .then((res) => {
        if (!iptal) {
          setVeri(res)
          setYukleniyor(false)
        }
      })
    return () => { iptal = true }
  }, [markaId, platformIds, baslangic, bitis, karsilastirma, aramaGecikmeli, metrik])

  const sirali = useMemo(() => {
    if (!veri?.tablo) return []
    const { alan, yon } = siralama
    return [...veri.tablo].sort((a, b) => {
      const x = a[alan], y = b[alan]
      if (typeof x === 'string') return x.localeCompare(y, 'tr') * yon
      return ((x ?? -Infinity) - (y ?? -Infinity)) * yon
    })
  }, [veri?.tablo, siralama])

  const sayfaSayisi = Math.max(1, Math.ceil(sirali.length / SAYFA))
  const gorunen = sirali.slice(sayfa * SAYFA, sayfa * SAYFA + SAYFA)

  const platformDegistir = (id) => {
    const yeni = platformIds.includes(id) ? platformIds.filter((p) => p !== id) : [...platformIds, id]
    if (yeni.length) { setPlatformIds(yeni.sort()); setSayfa(0) }
  }
  const sirala = (alan) =>
    setSiralama((s) => ({ alan, yon: s.alan === alan ? -s.yon : alan.endsWith('adi') || alan.endsWith('durum') ? 1 : -1 }))

  const disaAktar = (tur) => {
    const satirlar = sirali.map((r) => ({
      kampanya_kodu: r.kampanya_kodu, kampanya_adi: r.kampanya_adi, marka_adi: r.marka_adi, platform_adi: r.platform_adi,
      kampanya_durum: r.kampanya_durum, gosterim: r.gosterim, tiklama: r.tiklama, maliyet: +r.maliyet.toFixed(2),
      donusum: r.donusum, donusum_degeri: +r.donusum_degeri.toFixed(2),
      ctr: r.ctr && +r.ctr.toFixed(2), cpc: r.cpc && +r.cpc.toFixed(2), cpa: r.cpa && +r.cpa.toFixed(2), roas: r.roas && +r.roas.toFixed(2),
    }))
    const ad = `kampanya_ozet_${baslangic}_${bitis}`
    const filtre = { marka_id: markaId || null, platform_id: platformIds, baslangic, bitis, arama: arama || null }
    const dosyaAdi = ad + (tur === 'json' ? '.json' : '.xlsx')

    if (tur === 'json') {
      const blob = new Blob([JSON.stringify({ filtre, kayitlar: satirlar }, null, 2)], { type: 'application/json' })
      const a = document.createElement('a')
      a.href = URL.createObjectURL(blob)
      a.download = dosyaAdi
      a.click()
    } else {
      const wb = XLSX.utils.book_new()
      XLSX.utils.book_append_sheet(wb, XLSX.utils.json_to_sheet(satirlar), 'Kampanyalar')
      XLSX.utils.book_append_sheet(wb, XLSX.utils.json_to_sheet(veri?.seri || []), 'Günlük Seri')
      XLSX.writeFile(wb, dosyaAdi)
    }

    logExport({
      kullaniciId: kullanici?.kullanici_id,
      format: tur === 'json' ? 'JSON' : 'XLSX',
      filtre,
      dosyaAdi,
    })
  }

  const metrikTanim = METRIKLER.find((m) => m.id === metrik)
  const toplamButce = veri ? veri.butceDagilimi.reduce((a, b) => a + b.butce, 0) : 0

  return (
    <div className="overview">
      {/* Üst filtre ve arama çubuğu (FR-078) */}
      <section className="filtre-bar kart">
        <label className="alan">
          <span>Marka</span>
          <select value={markaId} onChange={(e) => { setMarkaId(e.target.value); setSayfa(0); setAcik(null) }}>
            <option value="">Tüm Markalar ({markaListesi.length})</option>
            {markaListesi.map((m) => <option key={m.marka_id} value={m.marka_id}>{m.ad}</option>)}
          </select>
        </label>
        <div className="alan">
          <span>Platform</span>
          <div className="cipler">
            {platformListesi.map((p) => (
              <button key={p.platform_id} className={`cip ${platSinif(p.ad)} ${platformIds.includes(p.platform_id) ? 'secili' : ''}`} onClick={() => platformDegistir(p.platform_id)}>
                {p.ad}
              </button>
            ))}
          </div>
        </div>
        <div className="alan">
          <span>Tarih Aralığı</span>
          <div className="segment">
            {ARALIKLAR.map((a) => (
              <button key={a.id} className={aralik === a.id ? 'secili' : ''} onClick={() => setAralik(a.id)}>{a.ad}</button>
            ))}
          </div>
        </div>
        {aralik === 'ozel' && (
          <div className="alan">
            <span>Özel Aralık</span>
            <div className="tarihler">
              <input type="date" value={ozel.bas} min={ilkVeri} max={ozel.bit} onChange={(e) => e.target.value && setOzel({ ...ozel, bas: e.target.value })} />
              <span>–</span>
              <input type="date" value={ozel.bit} min={ozel.bas} max={sonVeri} onChange={(e) => e.target.value && setOzel({ ...ozel, bit: e.target.value })} />
            </div>
            {ozelHata && <em className="hata">{ozelHata}</em>}
          </div>
        )}
        <label className="alan">
          <span>Karşılaştırma</span>
          <select value={karsilastirma} onChange={(e) => setKarsilastirma(e.target.value)}>
            <option value="yok">Kapalı</option>
            <option value="onceki">{aralik === 'dun' ? 'Önceki Gün (DoD)' : 'Önceki Dönem'}</option>
            <option value="wow">Geçen Hafta (WoW)</option>
          </select>
        </label>
        <label className="alan arama">
          <span>Kampanya Ara</span>
          <input type="search" placeholder="Kampanya adı veya kodu…" value={arama} onChange={(e) => { setArama(e.target.value); setSayfa(0) }} />
        </label>
      </section>

      <div className="donem-bilgi">
        <b>{fmtTarih(baslangic)} – {fmtTarih(bitis)}</b>
        {karsilastirma !== 'yok' && <span> · karşılaştırma: {karsilastirma === 'wow' ? '7 gün öncesi' : 'önceki eşit uzunlukta dönem'}</span>}
        {yukleniyor && <span> · güncelleniyor…</span>}
        <span className="sag">
          Kaynak: <code>v_kampanya_ozet</code> {veri?.kaynak_mod === 'postgresql' ? '(PostgreSQL canlı)' : '(örnek veri)'}
        </span>
      </div>

      {!veri ? (
        <section className="kart bos">Veriler PostgreSQL&apos;den yükleniyor…</section>
      ) : (
        <>
          {/* KPI kartları (FR-079, NFR-011) */}
          <section className="kpi-satir">
            {KPI.map((k) => {
              const v = veri.kpi[k.id]
              const o = veri.onceki?.[k.id]
              const d = o ? ((v - o) / o) * 100 : null
              const iyi = d == null ? null : k.dusukIyi ? d <= 0 : d >= 0
              return (
                <div key={k.id} className={`kart kpi ${metrik === k.id ? 'secili' : ''}`} onClick={() => setMetrik(k.id)} title="Grafikte göster">
                  <span className="kpi-ad">{k.ad}</span>
                  <b className="kpi-deger">{k.fmt(v)}</b>
                  {d != null && (
                    <span className={`delta ${iyi ? 'iyi' : 'kotu'}`}>
                      {d >= 0 ? '▲' : '▼'} {Math.abs(d).toLocaleString('tr-TR', { maximumFractionDigits: 1 })}%
                    </span>
                  )}
                </div>
              )
            })}
          </section>

          <section className="grafik-satir">
            <div className="kart ozet-kutu">
              <div className="aktif-kampanya">
                <span className="kpi-ad">Aktif Kampanya</span>
                <b className="kpi-deger buyuk">{sayi(veri.aktifKampanya)}</b>
                <small>{sayi(veri.toplamKampanya)} kampanyadan</small>
              </div>
              <div className="butce">
                <span className="kpi-ad">Hedeflere Göre Bütçe Dağılımı</span>
                <div className="butce-ic">
                  <ResponsiveContainer width={110} height={110}>
                    <PieChart>
                      <Pie isAnimationActive={false} data={veri.butceDagilimi} dataKey="butce" nameKey="hedef" innerRadius={32} outerRadius={52} strokeWidth={1}>
                        {veri.butceDagilimi.map((_, i) => <Cell key={i} fill={RENKLER[i % RENKLER.length]} />)}
                      </Pie>
                    </PieChart>
                  </ResponsiveContainer>
                  <ul className="lejant">
                    {veri.butceDagilimi.map((b, i) => (
                      <li key={b.hedef}>
                        <i style={{ background: RENKLER[i % RENKLER.length] }} />
                        {HEDEF_ETIKET[b.hedef] || b.hedef}
                        <b>{toplamButce ? yuzde((b.butce / toplamButce) * 100, 0) : '—'}</b>
                      </li>
                    ))}
                  </ul>
                </div>
              </div>
            </div>

            {/* Zaman serisi (FR-080, FR-069) */}
            <div className="kart seri">
              <div className="kart-baslik">
                <h3>Günlük {metrikTanim.ad} Seyri</h3>
                <div className="segment kucuk">
                  {METRIKLER.map((m) => (
                    <button key={m.id} className={metrik === m.id ? 'secili' : ''} onClick={() => setMetrik(m.id)}>{m.ad}</button>
                  ))}
                </div>
              </div>
              <ResponsiveContainer width="100%" height={210}>
                <LineChart data={veri.seri} margin={{ top: 8, right: 12, left: 4, bottom: 0 }}>
                  <CartesianGrid stroke="#eef0f4" vertical={false} />
                  <XAxis dataKey="tarih" tick={{ fontSize: 11, fill: '#6b7280' }} tickLine={false} axisLine={false} minTickGap={24} />
                  <YAxis tick={{ fontSize: 11, fill: '#6b7280' }} tickLine={false} axisLine={false} width={64} tickFormatter={metrikTanim.fmt} />
                  <Tooltip formatter={(v) => metrikTanim.fmt(v)} labelStyle={{ fontWeight: 600 }} />
                  <Legend iconType="plainline" wrapperStyle={{ fontSize: 12 }} />
                  <Line isAnimationActive={false} type="monotone" dataKey="deger" name={`Günlük ${metrikTanim.ad}`} stroke="#4f46e5" strokeWidth={2} dot={veri.seri.length <= 7} />
                  <Line isAnimationActive={false} type="monotone" dataKey="ma7" name="7 Günlük Hareketli Ort." stroke="#f59e0b" strokeWidth={2} strokeDasharray="5 4" dot={false} />
                </LineChart>
              </ResponsiveContainer>
            </div>

            {/* Marka bazında skorlar (FR-092) */}
            <div className="kart skor">
              <div className="kart-baslik">
                <h3>Marka Bazında Kampanya Skorları</h3>
                <small>{markaId ? 'seçili marka' : 'harcaması en yüksek 5 marka'}</small>
              </div>
              <ResponsiveContainer width="100%" height={210}>
                <BarChart data={veri.skorlar} margin={{ top: 8, right: 8, left: -18, bottom: 0 }} barCategoryGap="18%">
                  <CartesianGrid stroke="#eef0f4" vertical={false} />
                  <XAxis dataKey="skor" tick={{ fontSize: 10, fill: '#6b7280' }} tickLine={false} axisLine={false} interval={0} />
                  <YAxis domain={[0, 100]} tick={{ fontSize: 11, fill: '#6b7280' }} tickLine={false} axisLine={false} />
                  <Tooltip />
                  <Legend wrapperStyle={{ fontSize: 11 }} iconSize={8} />
                  {veri.skorMarkalari.map((m, i) => <Bar isAnimationActive={false} key={m} dataKey={m} fill={RENKLER[i % RENKLER.length]} radius={[3, 3, 0, 0]} />)}
                </BarChart>
              </ResponsiveContainer>
            </div>
          </section>

          {/* Kampanya tablosu + drill-down (FR-081, FR-082, FR-089, FR-090) */}
          <section className="kart tablo-kart">
            <div className="kart-baslik">
              <h3>Kampanyalar <small>({sayi(sirali.length)} kayıt · satıra tıklayarak reklam gruplarına inin)</small></h3>
              <div className="butonlar">
                <button className="btn" onClick={() => disaAktar('xlsx')}>⬇ Excel (.xlsx) İndir</button>
                <button className="btn ikincil" onClick={() => disaAktar('json')}>⬇ JSON İndir</button>
              </div>
            </div>
            <table className="tablo">
              <thead>
                <tr>
                  <th style={{ width: 28 }} />
                  {SUTUNLAR.map((s) => (
                    <th key={s.id} className={s.sol ? 'sol' : ''} onClick={() => sirala(s.id)}>
                      {s.ad}
                      <span className="ok">{siralama.alan === s.id ? (siralama.yon === 1 ? '▲' : '▼') : '↕'}</span>
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {gorunen.map((r) => (
                    <Fragment key={r.kampanya_id}>
                      <tr className={`satir ${acik === r.kampanya_id ? 'acik' : ''}`} onClick={() => setAcik(acik === r.kampanya_id ? null : r.kampanya_id)}>
                        <td className="ok-hucre">{acik === r.kampanya_id ? '▾' : '▸'}</td>
                        <td className="sol">
                          <div className="kampanya-ad">{r.kampanya_adi}</div>
                          <small>{r.kampanya_kodu} · {r.marka_adi}</small>
                        </td>
                        <td className="sol"><span className={`plat ${platSinif(r.platform_adi)}`}>{r.platform_adi}</span></td>
                        <td className="sol"><span className={`durum d-${(r.kampanya_durum || '').slice(0, 3)}`}>{r.kampanya_durum}</span></td>
                        {SUTUNLAR.slice(3).map((s) => <td key={s.id}>{s.fmt(r[s.id])}</td>)}
                      </tr>
                      {acik === r.kampanya_id && (
                        <tr className="detay">
                          <td colSpan={SUTUNLAR.length + 1}>
                            <ReklamGrubuDetay kampanya={r} baslangic={baslangic} bitis={bitis} />
                          </td>
                        </tr>
                      )}
                    </Fragment>
                  ))}
                {!gorunen.length && (
                  <tr><td colSpan={SUTUNLAR.length + 1} className="bos">Filtreye uygun kampanya bulunamadı.</td></tr>
                )}
              </tbody>
            </table>
            <div className="sayfalama">
              <button disabled={sayfa === 0} onClick={() => setSayfa(sayfa - 1)}>‹ Önceki</button>
              <span>Sayfa {sayfa + 1} / {sayfaSayisi}</span>
              <button disabled={sayfa >= sayfaSayisi - 1} onClick={() => setSayfa(sayfa + 1)}>Sonraki ›</button>
            </div>
          </section>
        </>
      )}
    </div>
  )
}

function ReklamGrubuDetay({ kampanya, baslangic, bitis }) {
  const [gruplar, setGruplar] = useState(null)

  useEffect(() => {
    let iptal = false
    setGruplar(null)
    fetchReklamGruplari(kampanya.kampanya_id, baslangic, bitis).then((res) => {
      if (!iptal) setGruplar(res || [])
    })
    return () => { iptal = true }
  }, [kampanya.kampanya_id, baslangic, bitis])

  if (!gruplar) {
    return <div className="drill"><small>Reklam grupları yükleniyor…</small></div>
  }

  return (
    <div className="drill">
      <div className="drill-yol">
        <span>{kampanya.marka_adi}</span> › <span>{kampanya.hesap_kodu}</span> › <span>{kampanya.kampanya_kodu}</span> › <b>Reklam Grupları ({gruplar.length})</b>
        <span className="sag">Bütçe: {tl(kampanya.butce, 0)} ({kampanya.butce_turu === 'GUNLUK' ? 'Günlük' : 'Toplam'}) · Hedef: {HEDEF_ETIKET[kampanya.hedef] || kampanya.hedef}</span>
      </div>
      <table className="tablo ic">
        <thead>
          <tr>
            <th className="sol">Reklam Grubu</th><th className="sol">Durum</th><th>Maks. Teklif</th><th>Harcama</th>
            <th>Gösterim</th><th>Tıklama</th><th>CTR</th><th>CPC</th><th>Dönüşüm</th><th>CPA</th><th className="sol">Günlük Harcama</th>
          </tr>
        </thead>
        <tbody>
          {gruplar.map((g) => (
            <tr key={g.reklam_grubu_id}>
              <td className="sol"><div className="kampanya-ad">{g.ad}</div><small>{g.platform_reklam_grubu_kodu}</small></td>
              <td className="sol"><span className={`durum d-${(g.durum || '').slice(0, 3)}`}>{g.durum}</span></td>
              <td>{tl(g.max_teklif)}</td>
              <td>{tl(g.maliyet, 0)}</td>
              <td>{sayi(g.gosterim)}</td>
              <td>{sayi(g.tiklama)}</td>
              <td>{yuzde(g.ctr)}</td>
              <td>{tl(g.cpc)}</td>
              <td>{sayi(g.donusum)}</td>
              <td>{tl(g.cpa)}</td>
              <td className="sol"><Spark degerler={g.gunluk || []} /></td>
            </tr>
          ))}
          {!gruplar.length && (
            <tr><td colSpan={11} className="bos">Bu kampanyaya bağlı reklam grubu bulunamadı.</td></tr>
          )}
        </tbody>
      </table>
    </div>
  )
}

function Spark({ degerler }) {
  if (degerler.length < 2) return <span className="soluk">—</span>
  const w = 120, h = 26
  const max = Math.max(...degerler), min = Math.min(...degerler)
  const pts = degerler.map((v, i) => `${(i / (degerler.length - 1)) * w},${h - 2 - ((v - min) / (max - min || 1)) * (h - 4)}`).join(' ')
  return <svg width={w} height={h}><polyline points={pts} fill="none" stroke="#4f46e5" strokeWidth="1.5" /></svg>
}

const fmtTarih = (iso) => new Date(iso + 'T00:00:00').toLocaleDateString('tr-TR', { day: 'numeric', month: 'long', year: 'numeric' })

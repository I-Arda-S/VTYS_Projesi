import { useEffect, useState } from 'react'
import { ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, CartesianGrid, Legend, LabelList } from 'recharts'
import { fetchBenchmark } from '../api'
import { SORGULAR, OLCEKLER } from '../data/mock'
import { sayi, ms } from '../format'

// Ekran 3 — Eski yapı vs yeni 3NF şema sorgu süreleri (FR-077, FR-084)
export default function Benchmark() {
  const [olcek, setOlcek] = useState('standart')
  const [log, setLog] = useState(true)
  const [secili, setSecili] = useState('Q1')
  const [durum, setDurum] = useState({ olcumler: [], canli: false, yuklendi: false })

  useEffect(() => {
    let iptal = false
    fetchBenchmark(olcek).then((res) => {
      if (!iptal) setDurum({ ...res, yuklendi: true })
    })
    return () => { iptal = true }
  }, [olcek])

  if (!durum.yuklendi) {
    return <section className="kart bos">Benchmark ölçümleri yükleniyor…</section>
  }

  const satirlar = SORGULAR.map((q) => {
    const eski = durum.olcumler.find((o) => o.sorgu_adi.startsWith(q.kod) && o.yapi === 'ESKI')
    const yeni = durum.olcumler.find((o) => o.sorgu_adi.startsWith(q.kod) && o.yapi === 'YENI')
    if (!eski || !yeni) return null
    return { ...q, eski, yeni, ESKI: eski.sure_ms, YENI: yeni.sure_ms, hiz: eski.sure_ms / yeni.sure_ms }
  }).filter(Boolean)

  if (!satirlar.length) {
    return <section className="kart bos">SORGU_OLCUMU tablosunda ölçüm bulunamadı.</section>
  }

  const toplamEski = satirlar.reduce((a, s) => a + s.ESKI, 0)
  const toplamYeni = satirlar.reduce((a, s) => a + s.YENI, 0)
  const enIyi = satirlar.reduce((a, s) => (s.hiz > a.hiz ? s : a))
  const sec = satirlar.find((s) => s.kod === secili) || satirlar[0]
  // Logaritmik eksen, en kısa sürenin altındaki 10'un kuvvetinden başlar; sabit sınır kısa süreleri gizler
  const enKisa = Math.min(...satirlar.flatMap((s) => [s.ESKI, s.YENI]))
  const logAlt = 10 ** Math.floor(Math.log10(Math.max(enKisa, 0.01) * 0.9))

  return (
    <div className="benchmark">
      <div className="sayfa-baslik">
        <div>
          <h2>Eski Yapı vs Yeni 3NF Şema — Sorgu Performansı</h2>
          <p>
            5 temel Overview sorgusunun <code>legacy_*</code> tabloları ve yeni şema (Partition + B-Tree/BRIN + Materialized View) üzerindeki <code>EXPLAIN (ANALYZE, BUFFERS)</code> süreleri.
            Kaynak: <code>SORGU_OLCUMU</code> {durum.canli ? '(PostgreSQL canlı ölçüm)' : '(temsilî ölçek önizlemesi)'}
          </p>
        </div>
        {durum.canli ? (
          <div className="alan" style={{ alignItems: 'flex-end' }}>
            <span className="rozet buyuk canli">● Canlı · SORGU_OLCUMU</span>
            {durum.son_olcum_zamani && <small>Son kayıt: {durum.son_olcum_zamani}</small>}
          </div>
        ) : (
          <div className="alan">
            <span>Veri Hacmi</span>
            <div className="segment">
              {Object.entries(OLCEKLER).map(([k, v]) => (
                <button key={k} className={olcek === k ? 'secili' : ''} onClick={() => setOlcek(k)}>{v.etiket}</button>
              ))}
            </div>
          </div>
        )}
      </div>

      <section className="kpi-satir dort">
        <div className="kart kpi"><span className="kpi-ad">Toplam Süre — Eski Yapı</span><b className="kpi-deger kirmizi">{ms(toplamEski)}</b><small>{durum.canli ? '5 sorgu · SORGU_OLCUMU canlı kaydı' : `5 sorgu, ${sayi(OLCEKLER[olcek].satir)} metrik satırı`}</small></div>
        <div className="kart kpi"><span className="kpi-ad">Toplam Süre — Yeni 3NF</span><b className="kpi-deger yesil">{ms(toplamYeni)}</b><small>aynı sorgular, aynı veri</small></div>
        <div className="kart kpi"><span className="kpi-ad">Ortalama Hızlanma</span><b className="kpi-deger">{(toplamEski / toplamYeni).toFixed(2)}×</b><small>toplam süre oranı</small></div>
        <div className="kart kpi"><span className="kpi-ad">En Büyük Kazanç</span><b className="kpi-deger">{enIyi.hiz.toFixed(1)}×</b><small>{enIyi.kod} · {enIyi.ad}</small></div>
      </section>

      <section className="iki-kolon genis-sol">
        <div className="kart">
          <div className="kart-baslik">
            <h3>Yürütme Süresi (sure_ms)</h3>
            <label className="kutu"><input type="checkbox" checked={log} onChange={(e) => setLog(e.target.checked)} /> Logaritmik eksen</label>
          </div>
          <ResponsiveContainer width="100%" height={330}>
            <BarChart data={satirlar} margin={{ top: 22, right: 16, left: 8, bottom: 0 }} barCategoryGap="22%"
              onClick={(e) => e?.activeLabel && setSecili(e.activeLabel)}>
              <CartesianGrid stroke="#eef0f4" vertical={false} />
              <XAxis dataKey="kod" tick={{ fontSize: 12, fill: '#374151' }} tickLine={false} axisLine={false} />
              <YAxis scale={log ? 'log' : 'auto'} domain={log ? [logAlt, 'auto'] : [0, 'auto']} allowDataOverflow tickFormatter={ms} tick={{ fontSize: 11, fill: '#6b7280' }} tickLine={false} axisLine={false} width={70} />
              <Tooltip formatter={(v) => ms(v)} labelFormatter={(k) => `${k} · ${SORGULAR.find((q) => q.kod === k)?.ad || ''}`} />
              <Legend wrapperStyle={{ fontSize: 12 }} />
              <Bar isAnimationActive={false} dataKey="ESKI" name="Eski Yapı (legacy_*)" fill="#f87171" radius={[3, 3, 0, 0]} cursor="pointer">
                <LabelList dataKey="ESKI" position="top" formatter={ms} style={{ fontSize: 10, fill: '#6b7280' }} />
              </Bar>
              <Bar isAnimationActive={false} dataKey="YENI" name="Yeni 3NF Şema" fill="#4f46e5" radius={[3, 3, 0, 0]} cursor="pointer">
                <LabelList dataKey="YENI" position="top" formatter={ms} style={{ fontSize: 10, fill: '#6b7280' }} />
              </Bar>
            </BarChart>
          </ResponsiveContainer>
        </div>

        <div className="kart">
          <div className="kart-baslik"><h3>Hızlanma Çarpanı</h3><small>eski / yeni</small></div>
          <ul className="hiz-liste">
            {satirlar.map((s) => (
              <li key={s.kod} className={sec.kod === s.kod ? 'secili' : ''} onClick={() => setSecili(s.kod)}>
                <div className="hiz-ust"><b>{s.kod}</b> {s.ad}<span className="hiz">{s.hiz.toFixed(2)}×</span></div>
                <div className="bar-hucre genis"><div className="bar-dolgu" style={{ width: `${Math.min(100, Math.max(8, (Math.log10(Math.max(1.05, s.hiz)) / Math.log10(Math.max(1.1, enIyi.hiz))) * 100))}%` }} /></div>
              </li>
            ))}
          </ul>
        </div>
      </section>

      <section className="kart">
        <div className="kart-baslik"><h3>{sec.kod} · {sec.ad}</h3><small>{sec.aciklama}</small></div>
        <div className="plan-kiyas">
          <div>
            <div className="plan-baslik kirmizi">Eski Yapı — {ms(sec.ESKI)} · {sayi(sec.eski.satir_sayisi)} satır</div>
            <pre className="json">{sec.eski.plan}</pre>
          </div>
          <div>
            <div className="plan-baslik mor">Yeni 3NF — {ms(sec.YENI)} · {sayi(sec.yeni.satir_sayisi)} satır <small>({sec.yeniYapi})</small></div>
            <pre className="json">{sec.yeni.plan}</pre>
          </div>
        </div>
      </section>
      <p className="dipnot">
        {durum.canli
          ? '* Veriler doğrudan yerel PostgreSQL (vtys_proje) SORGU_OLCUMU tablosundan canlı okunmaktadır (gerçek EXPLAIN (ANALYZE, BUFFERS) ölçümleri).'
          : '* Bu görünümdeki süreler prototip için temsilîdir; yerel PostgreSQL sunucusu çalıştırıldığında veriler doğrudan SORGU_OLCUMU tablosundan canlı okunur.'}
      </p>
    </div>
  )
}

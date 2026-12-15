import { useEffect, useState } from 'react'
import Overview from './screens/Overview'
import Aktarim from './screens/Aktarim'
import Benchmark from './screens/Benchmark'
import Giris from './screens/Giris'
import { fetchMeta } from './api'
import { kullanicilar as mockKullanicilar, markalar as mockMarkalar, PLATFORMLAR, TARIHLER, BUGUN, tarihEkle } from './data/mock'

const SEKMELER = [
  { id: 'overview', ad: 'Genel Bakış', alt: 'Overview & Karar Destek' },
  { id: 'aktarim', ad: 'Veri Aktarımı', alt: 'ETL & Hata İzolasyonu', yonetici: true },
  { id: 'benchmark', ad: 'Performans Kıyaslama', alt: 'Eski Yapı vs Yeni 3NF', yonetici: true },
]

const VARSAYILAN_META = {
  canli: false,
  yuklendi: false,
  markalar: mockMarkalar,
  platformlar: PLATFORMLAR,
  kullanicilar: mockKullanicilar,
  ilk_tarih: TARIHLER[0],
  son_tarih: tarihEkle(BUGUN, -1),
}

export default function App() {
  const [meta, setMeta] = useState(VARSAYILAN_META)
  const [kullanici, setKullanici] = useState(null)
  const [sekme, setSekme] = useState(() => new URLSearchParams(location.search).get('ekran') || 'overview')
  const [menu, setMenu] = useState(false)

  useEffect(() => {
    let iptal = false
    fetchMeta().then((m) => {
      if (!iptal) setMeta({ ...m, yuklendi: true })
    })
    return () => { iptal = true }
  }, [])

  const kullaniciListesi = meta.kullanicilar?.length ? meta.kullanicilar : mockKullanicilar

  if (!kullanici) return <Giris onGiris={setKullanici} kullanicilar={kullaniciListesi} canli={meta.canli} />

  const yonetici = kullanici.rol === 'Yönetici'
  const gorunen = SEKMELER.filter((s) => !s.yonetici || yonetici)
  const aktif = gorunen.some((s) => s.id === sekme) ? sekme : 'overview'

  return (
    <div className="uygulama">
      <header className="ust">
        <div className="logo">
          <span className="logo-isaret">A</span>
          <div>
            <b>ADIN.AI Kampanya Analitiği</b>
            <small>VTYS A · Grup 10</small>
          </div>
        </div>
        <nav className="sekmeler">
          {gorunen.map((s) => (
            <button key={s.id} className={aktif === s.id ? 'aktif' : ''} onClick={() => setSekme(s.id)}>
              {s.ad}
              {s.yonetici && <span className="rozet">Yönetici</span>}
            </button>
          ))}
        </nav>
        <div className="kullanici" onClick={() => setMenu(!menu)}>
          <span className={`durum-pil ${meta.canli ? 'canli' : 'mock'}`} title={meta.canli ? 'Yerel PostgreSQL (vtys_proje) bağlı' : 'Statik örnek veri (mock.js)'}>
            {meta.canli ? '● PostgreSQL Canlı' : '● Prototip Modu'}
          </span>
          <span className="avatar">{kullanici.ad_soyad.split(' ').map((x) => x[0]).slice(0, 2).join('')}</span>
          <div>
            <b>{kullanici.ad_soyad}</b>
            <small>{kullanici.rol}</small>
          </div>
          {menu && (
            <div className="menu" onClick={(e) => e.stopPropagation()}>
              <div className="menu-baslik">Rol değiştir ({meta.canli ? 'KULLANICI tablosu' : 'demo'})</div>
              {kullaniciListesi.map((k) => (
                <button key={k.kullanici_id} onClick={() => { setKullanici(k); setMenu(false) }}>
                  {k.ad_soyad} — {k.rol}
                </button>
              ))}
              <button className="cikis" onClick={() => { setKullanici(null); setMenu(false) }}>Çıkış Yap</button>
            </div>
          )}
        </div>
      </header>
      <main className="icerik">
        {aktif === 'overview' && <Overview kullanici={kullanici} meta={meta} />}
        {aktif === 'aktarim' && <Aktarim kullanici={kullanici} meta={meta} />}
        {aktif === 'benchmark' && <Benchmark meta={meta} />}
      </main>
    </div>
  )
}

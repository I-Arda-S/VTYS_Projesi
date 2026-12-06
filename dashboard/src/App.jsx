import { useState } from 'react'
import Overview from './screens/Overview'
import Aktarim from './screens/Aktarim'
import Benchmark from './screens/Benchmark'
import Giris from './screens/Giris'
import { kullanicilar } from './data/mock'

const SEKMELER = [
  { id: 'overview', ad: 'Genel Bakış', alt: 'Overview & Karar Destek' },
  { id: 'aktarim', ad: 'Veri Aktarımı', alt: 'ETL & Hata İzolasyonu', yonetici: true },
  { id: 'benchmark', ad: 'Performans Kıyaslama', alt: 'Eski Yapı vs Yeni 3NF' },
]

export default function App() {
  const [kullanici, setKullanici] = useState(null)
  const [sekme, setSekme] = useState(() => new URLSearchParams(location.search).get('ekran') || 'overview')
  const [menu, setMenu] = useState(false)

  if (!kullanici) return <Giris onGiris={setKullanici} />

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
          <span className="avatar">{kullanici.ad_soyad.split(' ').map((x) => x[0]).slice(0, 2).join('')}</span>
          <div>
            <b>{kullanici.ad_soyad}</b>
            <small>{kullanici.rol}</small>
          </div>
          {menu && (
            <div className="menu" onClick={(e) => e.stopPropagation()}>
              <div className="menu-baslik">Rol değiştir (demo)</div>
              {kullanicilar.map((k) => (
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
        {aktif === 'overview' && <Overview kullanici={kullanici} />}
        {aktif === 'aktarim' && <Aktarim />}
        {aktif === 'benchmark' && <Benchmark />}
      </main>
    </div>
  )
}

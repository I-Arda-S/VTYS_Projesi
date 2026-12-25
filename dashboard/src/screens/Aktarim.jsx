import { useEffect, useRef, useState } from 'react'
import { ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, CartesianGrid, Legend } from 'recharts'
import { fetchAktarim, uploadCsv, fetchBildirimler, tetikleButceAsimi, gonderBildirimler } from '../api'
import { BUGUN, tarihEkle } from '../data/mock'
import { sayi, yuzde, tl } from '../format'

const TUR_ETIKET = {
  NEGATIF_DEGER: 'Negatif Değer',
  TIKLAMA_ASIMI: 'Tıklama > Gösterim',
  TANIMSIZ_KAMPANYA: 'Tanımsız Kampanya',
  MUKERRER_KAYIT: 'Mükerrer Kayıt',
  GELECEK_TARIH: 'Gelecek Tarih',
}
const SQLSTATE = { '23514': 'check_violation', '23503': 'foreign_key_violation', '23505': 'unique_violation', 'P0001': 'raise_exception' }

// Ekran 2 — yalnızca Yönetici rolü (FR-083)
export default function Aktarim({ kullanici, meta }) {
  const [veri, setVeri] = useState(null)
  const [yenile, setYenile] = useState(0)
  const [secili, setSecili] = useState(null)
  const [hataFiltre, setHataFiltre] = useState('')
  const [incelenen, setIncelenen] = useState(null)
  const [csv, setCsv] = useState(null)
  const [yukluyor, setYukluyor] = useState(false)
  const [bildirim, setBildirim] = useState(null)
  const [bildirimIslem, setBildirimIslem] = useState(false)
  const [bildirimMesaj, setBildirimMesaj] = useState(null)
  const dosyaRef = useRef()

  useEffect(() => {
    let iptal = false
    fetchAktarim(secili).then((res) => {
      if (!iptal) {
        setVeri(res)
        setIncelenen(res.hatalar[0]?.hata_id || null)
      }
    })
    return () => { iptal = true }
  }, [yenile, secili])

  useEffect(() => {
    let iptal = false
    fetchBildirimler().then((res) => {
      if (!iptal) setBildirim(res)
    })
    return () => { iptal = true }
  }, [yenile])

  const butceAsimiTetikle = async () => {
    setBildirimIslem(true)
    setBildirimMesaj(null)
    try {
      const r = await tetikleButceAsimi()
      setBildirimMesaj({ tip: 'yesil', metin: `trg_butce_asimi_bildirim tetiklendi: ${r.kampanya_kodu} (Bütçe ${tl(r.butce, 0)} → Harcama ${tl(r.gerceklesen_maliyet, 0)}). Kuyruğa eklendi (#${r.bildirim_id}).` })
      setYenile((n) => n + 1)
    } catch (e) {
      setBildirimMesaj({ tip: 'kirmizi', metin: e.message || 'Tetikleyici çalıştırılamadı.' })
    } finally {
      setBildirimIslem(false)
    }
  }

  const epostaGonder = async () => {
    setBildirimIslem(true)
    setBildirimMesaj(null)
    try {
      const r = await gonderBildirimler()
      if (r.gonderilen > 0) {
        setBildirimMesaj({ tip: 'yesil', metin: `${r.gonderilen} adet bütçe aşımı uyarı e-postası gönderildi → ${(r.alicilar || []).join(', ')}` })
      } else if (r.hatali > 0) {
        setBildirimMesaj({ tip: 'kirmizi', metin: `SMTP gönderim hatası: ${r.hata_detay || 'Ayarları kontrol edin.'}` })
      } else {
        setBildirimMesaj({ tip: 'soluk', metin: r.mesaj || 'Gönderilecek bekleyen bildirim yok.' })
      }
      setYenile((n) => n + 1)
    } catch (e) {
      setBildirimMesaj({ tip: 'kirmizi', metin: e.message || 'E-posta gönderilemedi.' })
    } finally {
      setBildirimIslem(false)
    }
  }

  const dosyaYukle = async (dosya) => {
    if (!dosya) return
    if (!dosya.name.toLowerCase().endsWith('.csv')) return setCsv({ ad: dosya.name, hata: 'Yalnızca .csv uzantılı dosyalar kabul edilir.' })
    setYukluyor(true)
    const metin = await dosya.text()
    const sonTarih = meta?.son_tarih || tarihEkle(BUGUN, 0)
    const res = await uploadCsv({
      dosyaAdi: dosya.name,
      metin,
      kullaniciId: kullanici?.kullanici_id,
      enSonTarih: sonTarih,
    })
    setCsv({ ad: dosya.name, boyut: dosya.size, ...res })
    setYukluyor(false)
    if (!res.hata && res.kaynak_mod === 'postgresql') {
      setYenile((n) => n + 1)
    }
  }

  if (!veri) {
    return <section className="kart bos">Aktarım verileri yükleniyor…</section>
  }

  const top = veri.calistirmalar.reduce((a, c) => ({ okunan: a.okunan + c.okunan, yazilan: a.yazilan + c.yazilan, reddedilen: a.reddedilen + c.reddedilen }), { okunan: 0, yazilan: 0, reddedilen: 0 })
  const beklenen = veri.kontrol.reduce((a, k) => a + k.adet, 0)
  const sonCalisma = veri.calistirmalar[0]
  const hatalar = veri.hatalar.filter((h) => (!secili || h.calistirma_id === secili) && (!hataFiltre || h.hata_kodu === hataFiltre))
  const inceleme = veri.hatalar.find((h) => h.hata_id === incelenen) || hatalar[0]
  const ayiklamaOrani = beklenen ? Math.min(100, (top.reddedilen / beklenen) * 100) : 100

  return (
    <div className="aktarim">
      <div className="sayfa-baslik">
        <div>
          <h2>Veri Aktarımı (ETL) ve Hata İzolasyonu</h2>
          <p>
            Eski yapıdan (legacy_*) yeni 3NF şemaya yapılan aktarımların ve reddedilen kayıtların izlenmesi.
            Kaynak: <code>v_aktarim_raporu</code>, <code>AKTARIM_HATASI</code>, <code>HATALI_VERI_KONTROL</code>
            {veri.kaynak_mod === 'postgresql' ? ' (PostgreSQL canlı)' : ' (örnek veri)'}
          </p>
        </div>
        <span className="rozet buyuk">Yönetici Paneli</span>
      </div>

      <section className="kpi-satir dort">
        <div className="kart kpi">
          <span className="kpi-ad">Son Çalıştırma</span>
          {sonCalisma ? (
            <>
              <b className="kpi-deger">#{sonCalisma.calistirma_id} <span className={`durum d-${sonCalisma.durum}`}>{sonCalisma.durum}</span></b>
              <small>{sonCalisma.kaynak_tablo} · {sonCalisma.bitis}</small>
            </>
          ) : (
            <b className="kpi-deger">—</b>
          )}
        </div>
        <div className="kart kpi">
          <span className="kpi-ad">Okunan / Yazılan Satır</span>
          <b className="kpi-deger">{sayi(top.okunan)}</b>
          <small>{sayi(top.yazilan)} satır yeni şemaya yazıldı</small>
        </div>
        <div className="kart kpi">
          <span className="kpi-ad">Reddedilen Satır</span>
          <b className="kpi-deger kirmizi">{sayi(top.reddedilen)}</b>
          <small>AKTARIM_HATASI tablosunda izole edildi</small>
        </div>
        <div className="kart kpi">
          <span className="kpi-ad">Ayıklama Başarı Oranı</span>
          <b className="kpi-deger yesil">{yuzde(ayiklamaOrani, 1)}</b>
          <small>{sayi(top.reddedilen)} yakalanan / {sayi(beklenen)} enjekte edilen hata (hedef %100)</small>
        </div>
      </section>

      <section className="iki-kolon">
        <div className="kart">
          <div className="kart-baslik"><h3>Aktarım Çalıştırmaları</h3><small>satıra tıklayarak hataları filtreleyin</small></div>
          <table className="tablo">
            <thead>
              <tr>
                <th>#</th><th className="sol">Kaynak Tablo</th><th className="sol">Başlangıç</th><th>Süre</th>
                <th>Okunan</th><th>Yazılan</th><th>Reddedilen</th><th className="sol">Başarı</th><th className="sol">Durum</th>
              </tr>
            </thead>
            <tbody>
              {veri.calistirmalar.map((c) => (
                <tr key={c.calistirma_id} className={`satir ${secili === c.calistirma_id ? 'acik' : ''}`} onClick={() => setSecili(secili === c.calistirma_id ? null : c.calistirma_id)}>
                  <td>{c.calistirma_id}</td>
                  <td className="sol"><code>{c.kaynak_tablo}</code></td>
                  <td className="sol">{c.baslangic}</td>
                  <td>{c.gecen_sure_sn} sn</td>
                  <td>{sayi(c.okunan)}</td>
                  <td>{sayi(c.yazilan)}</td>
                  <td className={c.reddedilen ? 'kirmizi' : ''}>{sayi(c.reddedilen)}</td>
                  <td className="sol">
                    <div className="bar-hucre"><div className="bar-dolgu" style={{ width: `${c.basari_yuzdesi ?? 0}%`, background: c.durum === 'HATALI' ? '#ef4444' : '#10b981' }} /></div>
                    <small>{yuzde(c.basari_yuzdesi)}</small>
                  </td>
                  <td className="sol"><span className={`durum d-${c.durum}`}>{c.durum}</span></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        <div className="kart">
          <div className="kart-baslik"><h3>Beklenen vs Yakalanan Hata</h3><small>HATALI_VERI_KONTROL (seed = {veri.seed ?? 42})</small></div>
          <ResponsiveContainer width="100%" height={250}>
            <BarChart data={veri.kiyas.map((k) => ({ ...k, ad: TUR_ETIKET[k.tur] || k.tur }))} layout="vertical" margin={{ left: 30, right: 16 }}>
              <CartesianGrid stroke="#eef0f4" horizontal={false} />
              <XAxis type="number" tick={{ fontSize: 11 }} />
              <YAxis type="category" dataKey="ad" tick={{ fontSize: 11 }} width={110} />
              <Tooltip />
              <Legend wrapperStyle={{ fontSize: 12 }} />
              <Bar isAnimationActive={false} dataKey="beklenen" name="Enjekte edilen" fill="#c7d2fe" radius={[0, 3, 3, 0]} />
              <Bar isAnimationActive={false} dataKey="yakalanan" name="Yakalanan" fill="#4f46e5" radius={[0, 3, 3, 0]} />
            </BarChart>
          </ResponsiveContainer>
        </div>
      </section>

      <section className="iki-kolon genis-sol">
        <div className="kart">
          <div className="kart-baslik">
            <h3>Yakalanan Hata Kayıtları <small>({hatalar.length}{secili ? ` · çalıştırma #${secili}` : ''})</small></h3>
            <div className="butonlar">
              <select value={hataFiltre} onChange={(e) => setHataFiltre(e.target.value)}>
                <option value="">Tüm SQLSTATE kodları</option>
                {Object.entries(SQLSTATE).map(([k, v]) => <option key={k} value={k}>{k} · {v}</option>)}
              </select>
              <button className="btn ikincil" onClick={() => indir(hatalar)}>⬇ JSON</button>
            </div>
          </div>
          <div className="kaydir">
            <table className="tablo">
              <thead><tr><th>Hata #</th><th>Çalışt.</th><th className="sol">SQLSTATE</th><th className="sol">Tür</th><th className="sol">Mesaj</th></tr></thead>
              <tbody>
                {hatalar.map((h) => (
                  <tr key={h.hata_id} className={`satir ${inceleme?.hata_id === h.hata_id ? 'acik' : ''}`} onClick={() => setIncelenen(h.hata_id)}>
                    <td>{h.hata_id}</td>
                    <td>#{h.calistirma_id}</td>
                    <td className="sol"><code className="kod">{h.hata_kodu}</code></td>
                    <td className="sol">{TUR_ETIKET[h.hata_turu] || h.hata_turu}</td>
                    <td className="sol mesaj">{h.mesaj}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <div className="sag-yigin">
          <div className="kart">
            <div className="kart-baslik"><h3>Ham Satır (JSONB)</h3><small>{inceleme ? `hata #${inceleme.hata_id}` : '—'}</small></div>
            {inceleme && (
              <>
                <div className="hata-ozet"><code className="kod">{inceleme.hata_kodu}</code> {SQLSTATE[inceleme.hata_kodu] || ''}</div>
                <pre className="json">{JSON.stringify(inceleme.kaynak_satir, null, 2)}</pre>
              </>
            )}
          </div>

          {/* CSV içe aktarım (FR-040, FR-091) */}
          <div className="kart">
            <div className="kart-baslik"><h3>CSV Metrik Dosyası Yükle</h3></div>
            <div
              className="dropzone"
              onClick={() => !yukluyor && dosyaRef.current.click()}
              onDragOver={(e) => e.preventDefault()}
              onDrop={(e) => { e.preventDefault(); !yukluyor && dosyaYukle(e.dataTransfer.files[0]) }}
            >
              <b>{yukluyor ? 'PostgreSQL sp_csv_metrik_aktar() çalışıyor…' : 'Dosyayı sürükleyin veya seçin'}</b>
              <small>kampanya_kodu, veri_tarihi, gosterim, tiklama, erisim, maliyet, donusum, donusum_degeri</small>
              <input ref={dosyaRef} type="file" accept=".csv" hidden onChange={(e) => dosyaYukle(e.target.files[0])} />
            </div>
            {csv && (
              <div className="csv-sonuc">
                <div className="csv-ad">📄 {csv.ad}{csv.boyut ? ` · ${(csv.boyut / 1024).toFixed(1)} KB` : ''}</div>
                {csv.hata ? <em className="hata">{csv.hata}</em> : (
                  <>
                    <div className="csv-sayilar">
                      <span><b>{sayi(csv.okunan)}</b> okunan</span>
                      <span className="yesil"><b>{sayi(csv.gecerli)}</b> geçerli</span>
                      <span className="kirmizi"><b>{sayi(csv.red.length)}</b> reddedilen</span>
                    </div>
                    <ul className="csv-turler">
                      {Object.entries(csv.turler).filter(([, n]) => n).map(([t, n]) => <li key={t}>{TUR_ETIKET[t] || t}: <b>{n}</b></li>)}
                    </ul>
                    <small className="soluk">
                      {csv.kaynak_mod === 'postgresql'
                        ? `Canlı PostgreSQL sp_csv_metrik_aktar() tamamlandı (Çalıştırma #${csv.calistirma_id}). Tablolar güncellendi.`
                        : 'Geçerli satırlar ana tabloya UPSERT edilir; reddedilenler AKTARIM_HATASI tablosuna yazılır.'}
                    </small>
                  </>
                )}
              </div>
            )}
          </div>
        </div>
      </section>

      {/* Bütçe Aşımı Bildirim Kuyruğu & SMTP E-Posta Entegrasyonu (FR-066, FR-086, FR-087) */}
      {bildirim && (
        <section className="kart" style={{ marginTop: 12 }}>
          <div className="kart-baslik">
            <div>
              <h3>
                Bütçe Aşımı Bildirim Kuyruğu <small>(<code>BILDIRIM_KUYRUGU</code> · {bildirim.bekleyen_sayisi} bekliyor)</small>
              </h3>
              <small>
                {bildirim.kaynak_mod === 'postgresql'
                  ? (bildirim.smtp_aktif
                    ? `SMTP aktif (${bildirim.smtp_kullanici}) · Alıcılar: ${bildirim.alicilar?.length ? bildirim.alicilar.join(', ') : 'tanımsız'}`
                    : 'SMTP yapılandırılmadı (backend/.env içine SMTP_USER ve SMTP_PASS ekleyin)')
                  : 'Prototip önizleme modu · Gerçek gönderim yerel PostgreSQL + SMTP sunucusunda çalışır'}
              </small>
            </div>
            <div className="butonlar">
              <span className={`durum-pil ${bildirim.smtp_aktif ? 'canli' : 'mock'}`}>
                {bildirim.smtp_aktif ? '● SMTP Hazır' : '● SMTP Kapalı'}
              </span>
              {bildirim.kaynak_mod === 'postgresql' && (
                <>
                  <button className="btn ikincil" disabled={bildirimIslem} onClick={butceAsimiTetikle}>
                    ⚡ Bütçe Aşımı Tetikle (Trigger)
                  </button>
                  <button className="btn" disabled={bildirimIslem || !bildirim.bekleyen_sayisi} onClick={epostaGonder}>
                    ✉ Bekleyenleri E-Posta Gönder ({bildirim.bekleyen_sayisi})
                  </button>
                </>
              )}
            </div>
          </div>
          {bildirimMesaj && (
            <div className={bildirimMesaj.tip} style={{ marginBottom: 10, fontSize: 13, fontWeight: 500 }}>
              {bildirimMesaj.metin}
            </div>
          )}
          <div className="kaydir">
            <table className="tablo">
              <thead>
                <tr>
                  <th>#</th>
                  <th className="sol">Kampanya / Marka</th>
                  <th className="sol">Tarih</th>
                  <th>Bütçe</th>
                  <th>Gerçekleşen</th>
                  <th>Aşım</th>
                  <th className="sol">Durum</th>
                  <th className="sol">Oluşturma</th>
                </tr>
              </thead>
              <tbody>
                {bildirim.kayitlar.map((b) => (
                  <tr key={b.bildirim_id}>
                    <td>{b.bildirim_id}</td>
                    <td className="sol">
                      <div className="kampanya-ad">{b.kampanya_adi}</div>
                      <small>{b.kampanya_kodu} · {b.marka_adi} · {b.platform_adi}</small>
                    </td>
                    <td className="sol">{b.veri_tarihi}</td>
                    <td>{tl(b.butce, 0)}</td>
                    <td className="kirmizi"><b>{tl(b.gerceklesen_maliyet, 0)}</b></td>
                    <td className="kirmizi">+%{b.asim_yuzde}</td>
                    <td className="sol"><span className={`durum d-${b.gonderim_durumu}`}>{b.gonderim_durumu}</span></td>
                    <td className="sol"><small>{b.olusturma_zamani}</small></td>
                  </tr>
                ))}
                {!bildirim.kayitlar.length && (
                  <tr><td colSpan={8} className="bos">Henüz bütçe aşımı bildirimi yok. "Bütçe Aşımı Tetikle" ile trg_butce_asimi_bildirim tetikleyicisini test edebilirsiniz.</td></tr>
                )}
              </tbody>
            </table>
          </div>
        </section>
      )}
    </div>
  )
}

function indir(hatalar) {
  const blob = new Blob([JSON.stringify(hatalar, null, 2)], { type: 'application/json' })
  const a = document.createElement('a')
  a.href = URL.createObjectURL(blob)
  a.download = 'aktarim_hatalari.json'
  a.click()
}

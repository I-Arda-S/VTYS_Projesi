// Rapor için ekran görüntülerini otomatik alır.
// Kullanım: önce `npm run dev`, sonra ayrı terminalde `npm run ekran`
// Çıktı: ../ekran_goruntuleri/*.png
import puppeteer from 'puppeteer-core'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const kok = path.dirname(fileURLToPath(import.meta.url))
const cikti = path.resolve(kok, '../../ekran_goruntuleri')
const csv = path.resolve(kok, '../../ornek_csv_yukleme_hatali.csv')
const URL = process.env.URL || 'http://localhost:5173/'
const TARAYICI = [
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/usr/bin/google-chrome',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find((p) => fs.existsSync(p))

fs.mkdirSync(cikti, { recursive: true })
const browser = await puppeteer.launch({ executablePath: TARAYICI, headless: true, defaultViewport: { width: 1600, height: 1000, deviceScaleFactor: 2 } })
const page = await browser.newPage()
const bekle = (ms) => new Promise((r) => setTimeout(r, ms))
const kaydet = async (ad, tamSayfa = false) => {
  await bekle(400)
  await page.screenshot({ path: path.join(cikti, ad), fullPage: tamSayfa })
  console.log('✓', ad)
}
const tikla = async (metin, secici = 'button') => {
  const [el] = await page.$$(`xpath/.//${secici}[contains(normalize-space(.), "${metin}")]`)
  if (!el) throw new Error('Bulunamadı: ' + metin)
  await el.click()
}

await page.goto(URL, { waitUntil: 'networkidle0' })
await kaydet('0_giris.png')
await tikla('Google ile Kurumsal Giriş')
await page.waitForSelector('.kpi-satir')

// Ekran 1 — ilk açılış (NFR-011: KPI'lar kaydırmadan görünür)
await kaydet('1a_genel_bakis.png')
// Ekran 1 — drill-down: ilk kampanyaya tıkla
await page.click('tbody tr.satir')
await page.waitForSelector('.drill')
await page.evaluate(() => window.scrollTo(0, document.querySelector('.tablo-kart').getBoundingClientRect().top + window.scrollY - 72))
await kaydet('1b_kampanya_drilldown.png')
await kaydet('1c_genel_bakis_tam_sayfa.png', true)

// Ekran 2 — ETL ve hata izolasyonu, örnek CSV yüklenmiş halde
await page.evaluate(() => window.scrollTo(0, 0))
await tikla('Veri Aktarımı')
await page.waitForSelector('.dropzone')
const input = await page.$('.dropzone input[type=file]')
await input.uploadFile(csv)
await page.waitForSelector('.csv-sayilar')
await kaydet('2_veri_aktarimi_etl.png', true)

// Ekran 3 — performans kıyaslama
await page.evaluate(() => window.scrollTo(0, 0))
await tikla('Performans Kıyaslama')
await page.waitForSelector('.plan-kiyas')
await kaydet('3_performans_kiyaslama.png', true)

await browser.close()
console.log('Kaydedildi:', cikti)

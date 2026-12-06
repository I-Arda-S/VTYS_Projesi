import puppeteer from 'puppeteer-core'
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath, pathToFileURL } from 'node:url'
const kok = path.dirname(fileURLToPath(import.meta.url))
const exe = ['C:/Program Files/Google/Chrome/Application/chrome.exe','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'].find(p=>fs.existsSync(p))
const b = await puppeteer.launch({ executablePath: exe, headless: true, defaultViewport: { width: 1400, height: 860, deviceScaleFactor: 2 } })
const p = await b.newPage(); await p.goto(pathToFileURL(path.join(kok,'mimari.html')).href)
const el = await p.$('#sema'); await el.screenshot({ path: path.resolve(kok,'../../ekran_goruntuleri/4_sistem_mimarisi.png') })
await b.close(); console.log('ok')

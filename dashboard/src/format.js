const tr = 'tr-TR'
export const sayi = (v) => (v == null ? '—' : Math.round(v).toLocaleString(tr))
export const kisa = (v) => {
  if (v == null) return '—'
  const a = Math.abs(v)
  if (a >= 1e9) return (v / 1e9).toLocaleString(tr, { maximumFractionDigits: 2 }) + ' Mr'
  if (a >= 1e6) return (v / 1e6).toLocaleString(tr, { maximumFractionDigits: 2 }) + ' M'
  if (a >= 1e4) return (v / 1e3).toLocaleString(tr, { maximumFractionDigits: 1 }) + ' B'
  return Math.round(v).toLocaleString(tr)
}
export const tl = (v, ondalik = 2) =>
  v == null ? '—' : '₺' + v.toLocaleString(tr, { minimumFractionDigits: ondalik, maximumFractionDigits: ondalik })
export const tlKisa = (v) => (v == null ? '—' : '₺' + kisa(v))
export const yuzde = (v, d = 2) => (v == null ? '—' : '%' + v.toLocaleString(tr, { minimumFractionDigits: d, maximumFractionDigits: d }))
export const ms = (v) =>
  v >= 1000 ? (v / 1000).toLocaleString(tr, { maximumFractionDigits: 2 }) + ' sn' : v.toLocaleString(tr, { maximumFractionDigits: 1 }) + ' ms'

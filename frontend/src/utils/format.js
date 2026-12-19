export const GUNLER = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar']
export const AYLAR = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara']
export const AYLAR_UZUN = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık']

const tl = new Intl.NumberFormat('tr-TR', { style: 'currency', currency: 'TRY', maximumFractionDigits: 0 })
const tlKisa = new Intl.NumberFormat('tr-TR', { notation: 'compact', maximumFractionDigits: 1 })

export const para = (n) => tl.format(Number(n || 0))
export const paraKisa = (n) => `₺${tlKisa.format(Number(n || 0))}`

/** "2026-12-25T00:00:00" -> 25.12.2026 (saat dilimi kaydırmadan) */
export const tarih = (s) => (s ? new Date(s).toLocaleDateString('tr-TR') : '—')
export const tarihSaat = (s) =>
  s ? new Date(s).toLocaleString('tr-TR', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' }) : '—'
export const saat = (s) => (s ? new Date(s).toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit' }) : '—')

/** "18:00:00" -> "18:00" */
export const kisaSaat = (t) => (t ? String(t).slice(0, 5) : '')

/** JS Date.getDay(): 0 = Pazar */
export const bugununGunu = () => GUNLER[(new Date().getDay() + 6) % 7]

export const yontemEtiketi = { 'Kredi Karti': 'Kredi Kartı', Nakit: 'Nakit', Havale: 'Havale' }
export const odemeDurumEtiketi = { Tamamlandi: 'Tamamlandı', Beklemede: 'Beklemede', Iade: 'İade' }
export const uyeDurumEtiketi = { Aktif: 'Aktif', Pasif: 'Pasif', Dondurulmus: 'Dondurulmuş' }
export const rolEtiketi = { Uye: 'Üye', Antrenor: 'Antrenör', Yonetici: 'Yönetici' }

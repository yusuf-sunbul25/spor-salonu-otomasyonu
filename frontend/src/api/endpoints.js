import api from './client'

const veri = (p) => p.then((r) => r.data)

// ------------------------------------------------------------- Auth
export const authApi = {
  login: (email, sifre, rol) => veri(api.post('/auth/login', { email, sifre, rol })),
  registerUye: (form) => veri(api.post('/auth/register-uye', form)),
}

// ------------------------------------------------------------- Paket & Üyelik
export const paketApi = {
  listele: (tumu = false) => veri(api.get('/paketler', { params: { tumu } })),
  ekle: (paket) => veri(api.post('/paketler', paket)),
  guncelle: (id, paket) => veri(api.put(`/paketler/${id}`, paket)),
  satinAl: ({ uyeId, paketId, odemeYontemi }) =>
    veri(api.post('/uyelik/satin-al', { uyeId, paketId, odemeYontemi })),
}

// ------------------------------------------------------------- Üyeler
export const uyeApi = {
  listele: (arama, durum) => veri(api.get('/uyeler', { params: { arama: arama || undefined, durum: durum || undefined } })),
  durum: (id) => veri(api.get(`/uyeler/${id}/durum`)),
  odemeler: (id) => veri(api.get(`/uyeler/${id}/odemeler`)),
  dersKayitlari: (id) => veri(api.get(`/uyeler/${id}/ders-kayitlari`)),
  girisler: (id) => veri(api.get(`/uyeler/${id}/girisler`)),
  durumGuncelle: (id, durum) => veri(api.put(`/uyeler/${id}/durum`, { durum })),
}

// ------------------------------------------------------------- Ders & Program
export const dersApi = {
  dersler: () => veri(api.get('/dersler')),
  dersEkle: (ders) => veri(api.post('/dersler', ders)),
  program: (gun, antrenorId) => veri(api.get('/program', { params: { gun: gun || undefined, antrenorId: antrenorId || undefined } })),
  programEkle: (p) => veri(api.post('/program', p)),
  programSil: (id) => veri(api.delete(`/program/${id}`)),
  kayitOl: (programId, uyeId) => veri(api.post('/ders-kayit', { programId, uyeId })),
  kayitIptal: (programId, uyeId) => veri(api.delete(`/ders-kayit/${programId}`, { params: { uyeId } })),
}

// ------------------------------------------------------------- Antrenör
export const antrenorApi = {
  listele: () => veri(api.get('/antrenorler')),
  ekle: (a) => veri(api.post('/antrenorler', a)),
  derslerim: (id) => veri(api.get(`/antrenor/${id}/derslerim`)),
}

// ------------------------------------------------------------- Turnike
export const girisApi = {
  girisYap: (anahtar, turnikeNo = 1) => veri(api.post('/salon-giris', { anahtar, turnikeNo })),
  cikisYap: (girisId) => veri(api.post(`/salon-giris/${girisId}/cikis`)),
  sonGirisler: (adet = 15) => veri(api.get('/salon-giris/son-girisler', { params: { adet } })),
}

// ------------------------------------------------------------- Raporlar
export const raporApi = {
  ozet: () => veri(api.get('/raporlar/ozet')),
  aylikGelir: (yil, ay) => veri(api.get('/raporlar/aylik-gelir', { params: { yil, ay } })),
  enDoluDersler: (ilk) => veri(api.get('/raporlar/en-dolu-dersler', { params: { ilk } })),
  dersBazli: () => veri(api.get('/raporlar/ders-bazli-doluluk')),
}

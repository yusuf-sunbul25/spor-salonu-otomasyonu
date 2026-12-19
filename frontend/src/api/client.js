import axios from 'axios'

/**
 * Tek axios istemcisi. Tüm veriler ASP.NET Core API üzerinden MSSQL'den gelir.
 * Tarayıcıda yalnızca JWT token (localStorage) tutulur; kullanıcı bilgisi token'ın içinden okunur.
 */
export const API_URL = import.meta.env.VITE_API_URL || 'http://localhost:5080/api'
export const TOKEN_KEY = 'ironpulse_token'

const api = axios.create({ baseURL: API_URL, timeout: 15000 })

api.interceptors.request.use((config) => {
  const token = localStorage.getItem(TOKEN_KEY)
  if (token) config.headers.Authorization = `Bearer ${token}`
  return config
})

api.interceptors.response.use(
  (res) => res,
  (err) => {
    // Oturum süresi dolduysa girişe yönlendir
    if (err.response?.status === 401 && !err.config?.url?.includes('/auth/')) {
      localStorage.removeItem(TOKEN_KEY)
      if (!location.pathname.startsWith('/giris')) location.assign('/giris')
    }
    return Promise.reject(err)
  },
)

/** API'nin { hata: "..." } yanıtından (SQL trigger mesajı dahil) okunur Türkçe mesaj üretir. */
export function hataMesaji(err) {
  if (err?.response?.data?.hata) return err.response.data.hata
  if (err?.code === 'ERR_NETWORK') return 'API sunucusuna ulaşılamadı. Backend çalışıyor mu? (' + API_URL + ')'
  if (err?.code === 'ECONNABORTED') return 'Sunucu zamanında yanıt vermedi.'
  return err?.message || 'Bilinmeyen bir hata oluştu.'
}

export default api

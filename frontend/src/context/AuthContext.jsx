import { createContext, useCallback, useContext, useMemo, useState } from 'react'
import { TOKEN_KEY } from '../api/client'
import { authApi } from '../api/endpoints'

const AuthContext = createContext(null)

/** JWT payload'ını çözer (imza doğrulaması backend'de yapılır). */
function tokenCoz(token) {
  try {
    const base64 = token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/')
    const json = decodeURIComponent(
      atob(base64).split('').map((c) => '%' + c.charCodeAt(0).toString(16).padStart(2, '0')).join(''),
    )
    const p = JSON.parse(json)
    if (p.exp * 1000 < Date.now()) return null
    return { id: Number(p.sub), rol: p.role, adSoyad: p.name, email: p.email }
  } catch {
    return null
  }
}

function baslangicKullanicisi() {
  const t = localStorage.getItem(TOKEN_KEY)
  const k = t ? tokenCoz(t) : null
  if (!k) localStorage.removeItem(TOKEN_KEY)
  return k
}

export function AuthProvider({ children }) {
  const [kullanici, setKullanici] = useState(baslangicKullanicisi)

  const oturumAc = useCallback((yanit) => {
    localStorage.setItem(TOKEN_KEY, yanit.token)
    const k = tokenCoz(yanit.token)
    setKullanici(k)
    return k
  }, [])

  const login = useCallback(
    async (email, sifre, rol) => oturumAc(await authApi.login(email, sifre, rol)),
    [oturumAc],
  )

  const register = useCallback(async (form) => oturumAc(await authApi.registerUye(form)), [oturumAc])

  const logout = useCallback(() => {
    localStorage.removeItem(TOKEN_KEY)
    setKullanici(null)
  }, [])

  const deger = useMemo(() => ({ kullanici, login, register, logout }), [kullanici, login, register, logout])
  return <AuthContext.Provider value={deger}>{children}</AuthContext.Provider>
}

export const useAuth = () => useContext(AuthContext)

/** Role göre ana sayfa */
export const anaSayfa = (rol) => ({ Yonetici: '/yonetim', Antrenor: '/antrenor', Uye: '/uye' })[rol] || '/giris'

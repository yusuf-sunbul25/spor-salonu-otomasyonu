import { Navigate, Outlet } from 'react-router-dom'
import { anaSayfa, useAuth } from '../context/AuthContext'

/** Oturum yoksa girişe, rol uymuyorsa kendi ana sayfasına yönlendirir. */
export default function ProtectedRoute({ roller }) {
  const { kullanici } = useAuth()
  if (!kullanici) return <Navigate to="/giris" replace />
  if (roller && !roller.includes(kullanici.rol)) return <Navigate to={anaSayfa(kullanici.rol)} replace />
  return <Outlet />
}

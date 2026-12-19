import { Navigate, Route, Routes } from 'react-router-dom'
import { anaSayfa, useAuth } from './context/AuthContext'
import Layout from './components/Layout'
import ProtectedRoute from './components/ProtectedRoute'
import LoginPage from './pages/LoginPage'
import TurnikePage from './pages/TurnikePage'
import AdminDashboard from './pages/yonetici/AdminDashboard'
import UyeYonetimi from './pages/yonetici/UyeYonetimi'
import PaketYonetimi from './pages/yonetici/PaketYonetimi'
import AntrenorYonetimi from './pages/yonetici/AntrenorYonetimi'
import ProgramYonetimi from './pages/yonetici/ProgramYonetimi'
import UyePanel from './pages/uye/UyePanel'
import UyeProgram from './pages/uye/UyeProgram'
import UyePaketler from './pages/uye/UyePaketler'
import AntrenorPanel from './pages/antrenor/AntrenorPanel'

export default function App() {
  const { kullanici } = useAuth()

  return (
    <Routes>
      <Route path="/giris" element={kullanici ? <Navigate to={anaSayfa(kullanici.rol)} replace /> : <LoginPage />} />

      <Route element={<ProtectedRoute roller={['Yonetici']} />}>
        <Route element={<Layout />}>
          <Route path="/yonetim" element={<AdminDashboard />} />
          <Route path="/yonetim/uyeler" element={<UyeYonetimi />} />
          <Route path="/yonetim/paketler" element={<PaketYonetimi />} />
          <Route path="/yonetim/antrenorler" element={<AntrenorYonetimi />} />
          <Route path="/yonetim/program" element={<ProgramYonetimi />} />
          <Route path="/turnike" element={<TurnikePage />} />
        </Route>
      </Route>

      <Route element={<ProtectedRoute roller={['Uye']} />}>
        <Route element={<Layout />}>
          <Route path="/uye" element={<UyePanel />} />
          <Route path="/uye/program" element={<UyeProgram />} />
          <Route path="/uye/paketler" element={<UyePaketler />} />
        </Route>
      </Route>

      <Route element={<ProtectedRoute roller={['Antrenor']} />}>
        <Route element={<Layout />}>
          <Route path="/antrenor" element={<AntrenorPanel />} />
          <Route path="/antrenor/program" element={<ProgramYonetimi antrenorModu />} />
        </Route>
      </Route>

      <Route path="*" element={<Navigate to={kullanici ? anaSayfa(kullanici.rol) : '/giris'} replace />} />
    </Routes>
  )
}

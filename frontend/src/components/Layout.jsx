import { useState } from 'react'
import { NavLink, Outlet, useNavigate } from 'react-router-dom'
import {
  LayoutDashboard, Users, Package, Dumbbell, CalendarDays, ScanLine, LogOut, Menu, X,
  CreditCard, ClipboardList, UserCircle2,
} from 'lucide-react'
import { useAuth } from '../context/AuthContext'
import { rolEtiketi } from '../utils/format'
import Logo from './Logo'

const MENULER = {
  Yonetici: [
    { to: '/yonetim', label: 'Dashboard', icon: LayoutDashboard, end: true },
    { to: '/turnike', label: 'Canlı Turnike', icon: ScanLine },
    { to: '/yonetim/uyeler', label: 'Üye Yönetimi', icon: Users },
    { to: '/yonetim/paketler', label: 'Paketler & Fiyat', icon: Package },
    { to: '/yonetim/antrenorler', label: 'Antrenörler', icon: Dumbbell },
    { to: '/yonetim/program', label: 'Ders Programı', icon: CalendarDays },
  ],
  Uye: [
    { to: '/uye', label: 'Panelim', icon: LayoutDashboard, end: true },
    { to: '/uye/program', label: 'Ders Programı', icon: CalendarDays },
    { to: '/uye/paketler', label: 'Paket & Ödemeler', icon: CreditCard },
  ],
  Antrenor: [
    { to: '/antrenor', label: 'Derslerim', icon: ClipboardList, end: true },
    { to: '/antrenor/program', label: 'Program Ekle', icon: CalendarDays },
  ],
}

export default function Layout() {
  const { kullanici, logout } = useAuth()
  const navigate = useNavigate()
  const [acik, setAcik] = useState(false)
  const menu = MENULER[kullanici?.rol] || []

  const cikis = () => {
    logout()
    navigate('/giris')
  }

  const linkler = (
    <nav className="flex flex-col gap-1">
      {menu.map(({ to, label, icon: Icon, end }) => (
        <NavLink
          key={to}
          to={to}
          end={end}
          onClick={() => setAcik(false)}
          className={({ isActive }) =>
            `group flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium transition ${
              isActive
                ? 'bg-lime/10 text-lime shadow-[inset_2px_0_0_0_var(--color-lime)]'
                : 'text-muted hover:bg-white/[0.04] hover:text-white'
            }`
          }
        >
          <Icon className="size-[18px] transition group-hover:scale-110" />
          {label}
        </NavLink>
      ))}
    </nav>
  )

  const profil = (
    <div className="mt-auto border-t border-white/[0.06] pt-4">
      <div className="mb-3 flex items-center gap-3 px-1">
        <span className="grid size-9 place-items-center rounded-full bg-gradient-to-br from-lime/30 to-ember/20 text-white">
          <UserCircle2 className="size-5" />
        </span>
        <div className="min-w-0">
          <p className="truncate text-sm font-semibold text-white">{kullanici?.adSoyad}</p>
          <p className="text-xs text-muted">{rolEtiketi[kullanici?.rol]}</p>
        </div>
      </div>
      <button
        onClick={cikis}
        className="flex w-full items-center gap-2 rounded-xl px-3 py-2 text-sm text-muted transition hover:bg-danger/10 hover:text-danger"
      >
        <LogOut className="size-4" /> Çıkış Yap
      </button>
    </div>
  )

  return (
    <div className="min-h-screen lg:flex">
      {/* Masaüstü kenar çubuğu */}
      <aside className="sticky top-0 hidden h-screen w-64 shrink-0 flex-col border-r border-white/[0.06] bg-panel/50 p-5 backdrop-blur-xl lg:flex">
        <Logo className="mb-8" />
        {linkler}
        {profil}
      </aside>

      {/* Mobil üst çubuk */}
      <header className="sticky top-0 z-40 flex items-center justify-between border-b border-white/[0.06] bg-obsidian/80 px-4 py-3 backdrop-blur-xl lg:hidden">
        <Logo />
        <button onClick={() => setAcik(true)} className="rounded-lg p-2 text-soft hover:bg-white/5" aria-label="Menüyü aç">
          <Menu className="size-5" />
        </button>
      </header>

      {/* Mobil çekmece */}
      {acik && (
        <div className="fixed inset-0 z-50 lg:hidden" onClick={() => setAcik(false)}>
          <div className="absolute inset-0 bg-black/60 backdrop-blur-sm" />
          <aside
            className="absolute inset-y-0 left-0 flex w-72 animate-fade-up flex-col bg-panel p-5"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="mb-8 flex items-center justify-between">
              <Logo />
              <button onClick={() => setAcik(false)} className="rounded-lg p-1 text-muted" aria-label="Menüyü kapat">
                <X className="size-5" />
              </button>
            </div>
            {linkler}
            {profil}
          </aside>
        </div>
      )}

      <main className="min-w-0 flex-1 px-4 py-6 sm:px-6 lg:px-10 lg:py-10">
        <div className="mx-auto max-w-7xl">
          <Outlet />
        </div>
      </main>
    </div>
  )
}

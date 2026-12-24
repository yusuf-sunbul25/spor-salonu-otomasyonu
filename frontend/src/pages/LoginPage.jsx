import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { User, Dumbbell, ShieldCheck, Mail, Lock, ArrowRight, Flame, Timer, Trophy, Eye, EyeOff } from 'lucide-react'
import { anaSayfa, useAuth } from '../context/AuthContext'
import { hataMesaji } from '../api/client'
import { Button, Field } from '../components/ui'
import Logo from '../components/Logo'
import SifreKurallari from '../components/SifreKurallari'
import { sifreGecerli } from '../utils/sifrePolitikasi'

const ROLLER = [
  { id: 'Uye', label: 'Üye', icon: User },
  { id: 'Antrenor', label: 'Antrenör', icon: Dumbbell },
  { id: 'Yonetici', label: 'Yönetici', icon: ShieldCheck },
]

// Kurulum scriptindeki (SporSalonuDB.sql) örnek hesaplar — hepsinin şifresi: Kuvvet#Hedef47
const ORNEK_SIFRE = 'Kuvvet#Hedef47'
const ORNEK_HESAPLAR = {
  Uye: 'ayse.demir@ornek.com',
  Antrenor: 'ece.karaca@sporsalonu.com',
  Yonetici: 'admin@sporsalonu.com',
}

export default function LoginPage() {
  const [sekme, setSekme] = useState('giris')

  return (
    <div className="grid min-h-screen lg:grid-cols-[1.1fr_1fr]">
      {/* Sol: marka / motivasyon alanı */}
      <section className="relative hidden overflow-hidden border-r border-white/[0.06] lg:flex lg:flex-col lg:justify-between lg:p-12">
        <div className="pointer-events-none absolute inset-0">
          <div className="absolute -left-24 top-1/4 size-[28rem] rounded-full bg-lime/10 blur-[120px]" />
          <div className="absolute -right-16 bottom-0 size-[22rem] rounded-full bg-ember/10 blur-[120px]" />
          <svg className="absolute inset-0 h-full w-full opacity-[0.04]" aria-hidden>
            <defs>
              <pattern id="izgara" width="40" height="40" patternUnits="userSpaceOnUse">
                <path d="M40 0H0V40" fill="none" stroke="white" strokeWidth="1" />
              </pattern>
            </defs>
            <rect width="100%" height="100%" fill="url(#izgara)" />
          </svg>
        </div>

        <Logo className="relative" />

        <div className="relative max-w-lg">
          <p className="mb-4 text-xs font-semibold uppercase tracking-[0.3em] text-lime">Spor Salonu Otomasyonu</p>
          <h1 className="font-display text-5xl font-bold leading-[1.05] text-white xl:text-6xl">
            Limitlerini
            <br />
            <span className="bg-gradient-to-r from-lime to-ember bg-clip-text text-transparent">yeniden yaz.</span>
          </h1>
          <p className="mt-6 text-base leading-relaxed text-muted">
            Üyelik, ders programı, turnike ve gelir raporları tek panelde. Tüm veriler gerçek zamanlı olarak
            SQL Server veritabanından gelir.
          </p>

          <div className="mt-10 grid grid-cols-3 gap-3">
            {[
              { icon: Flame, baslik: 'Grup Dersleri', alt: 'CrossFit · Yoga · Spinning' },
              { icon: Timer, baslik: 'Akıllı Turnike', alt: 'Trigger korumalı giriş' },
              { icon: Trophy, baslik: 'Gelişim', alt: 'Ölçüm & takip' },
            ].map(({ icon: Icon, baslik, alt }) => (
              <div key={baslik} className="glass p-4">
                <Icon className="mb-3 size-5 text-lime" />
                <p className="text-sm font-semibold text-white">{baslik}</p>
                <p className="mt-1 text-xs text-muted">{alt}</p>
              </div>
            ))}
          </div>
        </div>

        <p className="relative text-xs text-muted">© {new Date().getFullYear()} IronPulse · Veritabanı Yönetimi Projesi</p>
      </section>

      {/* Sağ: form */}
      <section className="flex items-center justify-center px-5 py-10 sm:px-10">
        <div className="w-full max-w-md animate-fade-up">
          <Logo className="mb-10 lg:hidden" />

          <div className="mb-8 flex rounded-xl border border-white/[0.06] bg-panel/60 p-1">
            {[
              ['giris', 'Giriş Yap'],
              ['kayit', 'Yeni Üye Kaydı'],
            ].map(([id, ad]) => (
              <button
                key={id}
                onClick={() => setSekme(id)}
                className={`flex-1 rounded-lg py-2.5 text-sm font-semibold transition ${
                  sekme === id ? 'bg-lime text-obsidian' : 'text-muted hover:text-white'
                }`}
              >
                {ad}
              </button>
            ))}
          </div>

          {sekme === 'giris' ? <GirisFormu /> : <KayitFormu />}
        </div>
      </section>
    </div>
  )
}

function GirisFormu() {
  const { login } = useAuth()
  const navigate = useNavigate()
  const [rol, setRol] = useState('Uye')
  const [email, setEmail] = useState('')
  const [sifre, setSifre] = useState('')
  const [goster, setGoster] = useState(false)
  const [hata, setHata] = useState('')
  const [yukleniyor, setYukleniyor] = useState(false)

  const gonder = async (e) => {
    e.preventDefault()
    setHata('')
    setYukleniyor(true)
    try {
      const k = await login(email, sifre, rol)
      navigate(anaSayfa(k.rol))
    } catch (err) {
      setHata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  return (
    <form onSubmit={gonder} className="space-y-5">
      <div>
        <h2 className="font-display text-2xl font-bold text-white">Tekrar hoş geldin</h2>
        <p className="mt-1 text-sm text-muted">Rolünü seç ve hesabına giriş yap.</p>
      </div>

      <div className="grid grid-cols-3 gap-2">
        {ROLLER.map(({ id, label, icon: Icon }) => (
          <button
            type="button"
            key={id}
            onClick={() => setRol(id)}
            className={`flex flex-col items-center gap-2 rounded-xl border px-2 py-4 text-sm font-semibold transition ${
              rol === id
                ? 'border-lime/60 bg-lime/10 text-lime shadow-[0_0_0_4px_rgb(163_230_53/0.08)]'
                : 'border-white/[0.06] bg-panel/60 text-muted hover:border-white/15 hover:text-white'
            }`}
          >
            <Icon className="size-5" />
            {label}
          </button>
        ))}
      </div>

      <Field label="E-posta">
        <div className="relative">
          <Mail className="pointer-events-none absolute left-3.5 top-1/2 size-4 -translate-y-1/2 text-muted" />
          <input className="input pl-10" type="email" required value={email} onChange={(e) => setEmail(e.target.value)} placeholder="ornek@mail.com" autoComplete="email" />
        </div>
      </Field>

      <Field label="Şifre">
        <div className="relative">
          <Lock className="pointer-events-none absolute left-3.5 top-1/2 size-4 -translate-y-1/2 text-muted" />
          <input className="input px-10" type={goster ? 'text' : 'password'} required value={sifre} onChange={(e) => setSifre(e.target.value)} placeholder="••••••••" autoComplete="current-password" />
          <button type="button" onClick={() => setGoster((g) => !g)} className="absolute right-3 top-1/2 -translate-y-1/2 text-muted hover:text-white" aria-label="Şifreyi göster">
            {goster ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
          </button>
        </div>
      </Field>

      {hata && <p className="animate-shake rounded-xl border border-danger/30 bg-danger/10 px-3.5 py-2.5 text-sm text-danger">{hata}</p>}

      <Button type="submit" loading={yukleniyor} className="w-full py-3">
        Giriş Yap <ArrowRight className="size-4" />
      </Button>

      <button
        type="button"
        onClick={() => {
          setEmail(ORNEK_HESAPLAR[rol])
          setSifre(ORNEK_SIFRE)
        }}
        className="w-full rounded-xl border border-dashed border-white/10 px-3 py-2.5 text-xs text-muted transition hover:border-lime/40 hover:text-lime"
      >
        Demo: örnek {ROLLER.find((r) => r.id === rol).label.toLowerCase()} hesabını doldur ({ORNEK_HESAPLAR[rol]})
      </button>
    </form>
  )
}

function KayitFormu() {
  const { register } = useAuth()
  const navigate = useNavigate()
  const [form, setForm] = useState({ ad: '', soyad: '', tcNo: '', telefon: '', email: '', dogumTarihi: '', sifre: '' })
  const [hata, setHata] = useState('')
  const [yukleniyor, setYukleniyor] = useState(false)
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const gonder = async (e) => {
    e.preventDefault()
    setHata('')
    setYukleniyor(true)
    try {
      await register({ ...form, dogumTarihi: form.dogumTarihi || null, telefon: form.telefon || null })
      navigate('/uye/paketler')
    } catch (err) {
      setHata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  return (
    <form onSubmit={gonder} className="space-y-4">
      <div>
        <h2 className="font-display text-2xl font-bold text-white">Aramıza katıl</h2>
        <p className="mt-1 text-sm text-muted">Kaydını oluştur, ardından sana uygun paketi seç.</p>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Ad"><input className="input" required value={form.ad} onChange={set('ad')} /></Field>
        <Field label="Soyad"><input className="input" required value={form.soyad} onChange={set('soyad')} /></Field>
      </div>
      <Field label="TC Kimlik No">
        <input className="input" required inputMode="numeric" maxLength={11} pattern="[1-9][0-9]{10}" title="11 haneli, 0 ile başlamayan" value={form.tcNo} onChange={(e) => setForm((f) => ({ ...f, tcNo: e.target.value.replace(/\D/g, '') }))} />
      </Field>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Telefon"><input className="input" value={form.telefon} onChange={set('telefon')} placeholder="05xx..." /></Field>
        <Field label="Doğum Tarihi"><input className="input" type="date" value={form.dogumTarihi} onChange={set('dogumTarihi')} /></Field>
      </div>
      <Field label="E-posta"><input className="input" type="email" required value={form.email} onChange={set('email')} /></Field>
      <Field label="Şifre"><input className="input" type="password" required minLength={10} value={form.sifre} onChange={set('sifre')} autoComplete="new-password" /></Field>
      <SifreKurallari sifre={form.sifre} baglam={form} />

      {hata && <p className="animate-shake rounded-xl border border-danger/30 bg-danger/10 px-3.5 py-2.5 text-sm text-danger">{hata}</p>}

      <Button type="submit" loading={yukleniyor} disabled={!sifreGecerli(form.sifre, form)} className="w-full py-3">
        Kaydı Tamamla <ArrowRight className="size-4" />
      </Button>
    </form>
  )
}

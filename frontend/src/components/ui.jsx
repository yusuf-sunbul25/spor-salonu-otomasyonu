import { useCallback, useEffect, useState } from 'react'
import { Loader2, RefreshCw, X, Inbox } from 'lucide-react'
import { hataMesaji } from '../api/client'

/** API çağrısını yöneten küçük hook: { veri, yukleniyor, hata, yenile } */
export function useApi(fn, deps = []) {
  const [durum, setDurum] = useState({ veri: null, yukleniyor: true, hata: null })

  // eslint-disable-next-line react-hooks/exhaustive-deps
  const yenile = useCallback(async () => {
    setDurum((d) => ({ ...d, yukleniyor: true, hata: null }))
    try {
      const veri = await fn()
      setDurum({ veri, yukleniyor: false, hata: null })
      return veri
    } catch (e) {
      setDurum({ veri: null, yukleniyor: false, hata: hataMesaji(e) })
    }
  }, deps)

  useEffect(() => {
    yenile()
  }, [yenile])

  return { ...durum, yenile }
}

export function Card({ className = '', children, ...rest }) {
  return (
    <div className={`glass p-5 ${className}`} {...rest}>
      {children}
    </div>
  )
}

export function CardHeader({ title, subtitle, icon: Icon, action }) {
  return (
    <div className="mb-4 flex items-start justify-between gap-3">
      <div className="flex items-start gap-3">
        {Icon && (
          <span className="grid size-9 shrink-0 place-items-center rounded-xl bg-lime/10 text-lime">
            <Icon className="size-[18px]" />
          </span>
        )}
        <div>
          <h3 className="font-display text-base font-semibold text-white">{title}</h3>
          {subtitle && <p className="mt-0.5 text-xs text-muted">{subtitle}</p>}
        </div>
      </div>
      {action}
    </div>
  )
}

const varyantlar = {
  primary: 'bg-lime text-obsidian hover:bg-lime-deep shadow-[0_8px_24px_-12px_rgb(163_230_53/0.7)]',
  ghost: 'bg-white/[0.04] text-soft hover:bg-white/[0.08] hover:text-white border border-white/[0.06]',
  danger: 'bg-danger/15 text-danger hover:bg-danger/25 border border-danger/30',
  ember: 'bg-ember text-obsidian hover:brightness-110',
}

export function Button({ variant = 'primary', loading, className = '', children, disabled, ...rest }) {
  return (
    <button
      disabled={disabled || loading}
      className={`inline-flex items-center justify-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold transition
        active:scale-[0.97] disabled:cursor-not-allowed disabled:opacity-45 disabled:active:scale-100 ${varyantlar[variant]} ${className}`}
      {...rest}
    >
      {loading && <Loader2 className="size-4 animate-spin" />}
      {children}
    </button>
  )
}

export function Field({ label, children, className = '' }) {
  return (
    <label className={`block ${className}`}>
      <span className="label">{label}</span>
      {children}
    </label>
  )
}

const rozetler = {
  lime: 'bg-lime/12 text-lime border-lime/25',
  ember: 'bg-ember/12 text-ember border-ember/25',
  danger: 'bg-danger/12 text-danger border-danger/25',
  muted: 'bg-white/[0.04] text-muted border-white/10',
}

export function Badge({ tone = 'muted', children, className = '' }) {
  return (
    <span className={`inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-[11px] font-semibold ${rozetler[tone]} ${className}`}>
      {children}
    </span>
  )
}

export function Spinner({ label = 'Yükleniyor…' }) {
  return (
    <div className="flex items-center justify-center gap-2 py-10 text-sm text-muted">
      <Loader2 className="size-4 animate-spin text-lime" /> {label}
    </div>
  )
}

export function ErrorBox({ mesaj, onRetry }) {
  return (
    <div className="flex flex-col items-center gap-3 rounded-xl border border-danger/30 bg-danger/10 px-4 py-6 text-center text-sm text-danger">
      <p>{mesaj}</p>
      {onRetry && (
        <Button variant="ghost" onClick={onRetry}>
          <RefreshCw className="size-4" /> Tekrar dene
        </Button>
      )}
    </div>
  )
}

export function Empty({ mesaj = 'Kayıt bulunamadı.' }) {
  return (
    <div className="flex flex-col items-center gap-2 py-10 text-sm text-muted">
      <Inbox className="size-6 opacity-60" /> {mesaj}
    </div>
  )
}

/** Yükleme / hata / boş durumlarını tek yerde ele alır */
export function Async({ state, children, bosMesaj }) {
  if (state.yukleniyor && !state.veri) return <Spinner />
  if (state.hata) return <ErrorBox mesaj={state.hata} onRetry={state.yenile} />
  if (Array.isArray(state.veri) && state.veri.length === 0) return <Empty mesaj={bosMesaj} />
  return children(state.veri)
}

/** Doluluk çubuğu: %100 -> ember, >= %75 -> lime, aksi halde soluk lime */
export function ProgressBar({ value, className = '' }) {
  const v = Math.max(0, Math.min(100, Number(value) || 0))
  const renk = v >= 100 ? 'bg-ember' : v >= 75 ? 'bg-lime' : 'bg-lime/55'
  return (
    <div
      className={`h-2 w-full overflow-hidden rounded-full bg-white/[0.06] ${className}`}
      role="progressbar"
      aria-valuenow={v}
      aria-valuemin={0}
      aria-valuemax={100}
    >
      <div className={`h-full rounded-full transition-[width] duration-700 ${renk}`} style={{ width: `${v}%` }} />
    </div>
  )
}

export function Modal({ open, onClose, title, children }) {
  useEffect(() => {
    if (!open) return
    const esc = (e) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', esc)
    return () => window.removeEventListener('keydown', esc)
  }, [open, onClose])

  if (!open) return null
  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/60 p-0 backdrop-blur-sm sm:items-center sm:p-4" onClick={onClose}>
      <div
        className="glass max-h-[90vh] w-full max-w-lg animate-fade-up overflow-y-auto rounded-b-none p-6 sm:rounded-2xl"
        onClick={(e) => e.stopPropagation()}
        role="dialog"
        aria-modal="true"
      >
        <div className="mb-5 flex items-center justify-between">
          <h3 className="font-display text-lg font-semibold text-white">{title}</h3>
          <button onClick={onClose} className="rounded-lg p-1 text-muted hover:bg-white/5 hover:text-white" aria-label="Kapat">
            <X className="size-5" />
          </button>
        </div>
        {children}
      </div>
    </div>
  )
}

export function PageHeader({ eyebrow, title, subtitle, action }) {
  return (
    <div className="mb-6 flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
      <div className="animate-fade-up">
        {eyebrow && <p className="mb-1 text-xs font-semibold uppercase tracking-[0.2em] text-lime">{eyebrow}</p>}
        <h1 className="font-display text-2xl font-bold text-white sm:text-3xl">{title}</h1>
        {subtitle && <p className="mt-1 text-sm text-muted">{subtitle}</p>}
      </div>
      {action}
    </div>
  )
}

/** Gün seçici (filtre) */
export function GunSecici({ gunler, secili, onChange, tumu = true }) {
  return (
    <div className="-mx-1 flex gap-1.5 overflow-x-auto px-1 pb-1">
      {tumu && (
        <button
          onClick={() => onChange('')}
          className={`shrink-0 rounded-full px-3.5 py-1.5 text-xs font-semibold transition ${
            secili === '' ? 'bg-lime text-obsidian' : 'bg-white/[0.04] text-muted hover:text-white'
          }`}
        >
          Tümü
        </button>
      )}
      {gunler.map((g) => (
        <button
          key={g}
          onClick={() => onChange(g)}
          className={`shrink-0 rounded-full px-3.5 py-1.5 text-xs font-semibold transition ${
            secili === g ? 'bg-lime text-obsidian' : 'bg-white/[0.04] text-muted hover:text-white'
          }`}
        >
          {g}
        </button>
      ))}
    </div>
  )
}

import { Clock, MapPin, User } from 'lucide-react'
import { GUNLER, bugununGunu, kisaSaat } from '../utils/format'
import { ProgressBar } from './ui'

const kategoriRenk = {
  Fonksiyonel: 'from-lime/25',
  'Zihin-Beden': 'from-sky-400/20',
  Kardiyo: 'from-ember/25',
  Dövüş: 'from-rose-400/20',
  Dans: 'from-fuchsia-400/20',
}

/** Tek bir seans kartı */
export function SeansKarti({ s, aksiyon, onClick, secili }) {
  const oran = s.kontenjan ? Math.round((100 * s.kayitliUyeSayisi) / s.kontenjan) : 0
  const dolu = s.bosYer <= 0
  return (
    <div
      onClick={onClick}
      className={`group relative overflow-hidden rounded-xl border bg-gradient-to-br ${kategoriRenk[s.kategori] || 'from-white/10'} to-transparent p-3.5 transition
        ${onClick ? 'cursor-pointer hover:-translate-y-0.5' : ''}
        ${secili ? 'border-lime/70 ring-2 ring-lime/20' : s.benimKaydim ? 'border-lime/40' : 'border-white/[0.06] hover:border-white/15'}`}
    >
      <div className="flex items-start justify-between gap-2">
        <p className="font-display text-sm font-semibold leading-tight text-white">{s.dersAdi}</p>
        {s.benimKaydim && <span className="shrink-0 rounded-full bg-lime px-1.5 py-0.5 text-[10px] font-bold text-obsidian">KAYITLI</span>}
        {!s.benimKaydim && dolu && <span className="shrink-0 rounded-full bg-ember/20 px-1.5 py-0.5 text-[10px] font-bold text-ember">DOLU</span>}
      </div>
      <div className="mt-2 space-y-1 text-xs text-muted">
        <p className="flex items-center gap-1.5"><Clock className="size-3" /> {kisaSaat(s.baslangicSaati)} – {kisaSaat(s.bitisSaati)}</p>
        <p className="flex items-center gap-1.5"><User className="size-3" /> {s.antrenorAdi}</p>
        <p className="flex items-center gap-1.5"><MapPin className="size-3" /> {s.salonBolumu}</p>
      </div>
      <div className="mt-3 flex items-center gap-2">
        <ProgressBar value={oran} />
        <span className="shrink-0 text-[11px] tabular-nums text-soft">{s.kayitliUyeSayisi}/{s.kontenjan}</span>
      </div>
      {aksiyon && <div className="mt-3">{aksiyon(s)}</div>}
    </div>
  )
}

/**
 * Haftalık program görünümü.
 * Masaüstü: 7 sütunlu takvim. Mobil: günlere göre gruplanmış liste.
 * gunFiltresi verilirse yalnızca o gün gösterilir.
 */
export default function HaftalikProgram({ seanslar, gunFiltresi, aksiyon, onSeansClick, seciliId, dar = false }) {
  const bugun = bugununGunu()
  // Dar modda boş günler gizlenir, günler 2-3 sütunda listelenir
  const gunler = gunFiltresi ? [gunFiltresi] : dar ? GUNLER.filter((g) => seanslar.some((s) => s.gunAdi === g)) : GUNLER
  const gruplu = Object.fromEntries(gunler.map((g) => [g, seanslar.filter((s) => s.gunAdi === g)]))

  return (
    <div className={`grid gap-3 ${gunFiltresi ? 'grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4' : dar ? 'grid-cols-1 sm:grid-cols-2 2xl:grid-cols-3' : 'grid-cols-1 md:grid-cols-2 xl:grid-cols-7'}`}>
      {gunFiltresi
        ? gruplu[gunFiltresi].map((s) => (
            <SeansKarti key={s.programId} s={s} aksiyon={aksiyon} onClick={onSeansClick && (() => onSeansClick(s))} secili={seciliId === s.programId} />
          ))
        : gunler.map((g) => (
            <div key={g} className={`rounded-2xl border p-2.5 ${g === bugun ? 'border-lime/30 bg-lime/[0.03]' : 'border-white/[0.04] bg-white/[0.01]'}`}>
              <p className={`mb-2.5 flex items-center justify-between px-1 text-xs font-semibold uppercase tracking-wider ${g === bugun ? 'text-lime' : 'text-muted'}`}>
                {g}
                {g === bugun && <span className="rounded-full bg-lime/15 px-1.5 py-0.5 text-[9px]">BUGÜN</span>}
              </p>
              <div className="space-y-2.5">
                {gruplu[g].length === 0 ? (
                  <p className="px-1 py-4 text-center text-xs text-white/20">Ders yok</p>
                ) : (
                  gruplu[g].map((s) => (
                    <SeansKarti key={s.programId} s={s} aksiyon={aksiyon} onClick={onSeansClick && (() => onSeansClick(s))} secili={seciliId === s.programId} />
                  ))
                )}
              </div>
            </div>
          ))}
      {gunFiltresi && gruplu[gunFiltresi].length === 0 && <p className="col-span-full py-10 text-center text-sm text-muted">{gunFiltresi} günü ders yok.</p>}
    </div>
  )
}

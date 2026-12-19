import { Link } from 'react-router-dom'
import { CalendarCheck, CalendarDays, CreditCard, DoorOpen, Clock, MapPin, ArrowRight, AlertTriangle } from 'lucide-react'
import { uyeApi } from '../../api/endpoints'
import { Async, Button, Card, CardHeader, PageHeader, Spinner, ErrorBox, useApi } from '../../components/ui'
import { useAuth } from '../../context/AuthContext'
import { bugununGunu, kisaSaat, tarih, tarihSaat } from '../../utils/format'

/** Kalan gün halkası (SVG) */
function KalanGunHalkasi({ kalan, toplam }) {
  const r = 54
  const cevre = 2 * Math.PI * r
  const oran = toplam > 0 ? Math.max(0, Math.min(1, kalan / toplam)) : 0
  const renk = kalan <= 7 ? '#FB923C' : '#A3E635'
  return (
    <div className="relative grid size-40 shrink-0 place-items-center">
      <svg viewBox="0 0 128 128" className="absolute inset-0 -rotate-90">
        <circle cx="64" cy="64" r={r} fill="none" stroke="rgb(255 255 255 / 0.06)" strokeWidth="10" />
        <circle
          cx="64" cy="64" r={r} fill="none" stroke={renk} strokeWidth="10" strokeLinecap="round"
          strokeDasharray={cevre} strokeDashoffset={cevre * (1 - oran)}
          style={{ transition: 'stroke-dashoffset 1s ease-out', filter: `drop-shadow(0 0 8px ${renk}66)` }}
        />
      </svg>
      <div className="text-center">
        <p className="font-display text-4xl font-bold text-white">{kalan}</p>
        <p className="text-xs uppercase tracking-wider text-muted">gün kaldı</p>
      </div>
    </div>
  )
}

export default function UyePanel() {
  const { kullanici } = useAuth()
  const durum = useApi(() => uyeApi.durum(kullanici.id), [kullanici.id])
  const kayitlar = useApi(() => uyeApi.dersKayitlari(kullanici.id), [kullanici.id])
  const girisler = useApi(() => uyeApi.girisler(kullanici.id), [kullanici.id])

  const d = durum.veri
  const toplamGun = d?.baslangicTarihi && d?.sonBitisTarihi
    ? Math.round((new Date(d.sonBitisTarihi) - new Date(d.baslangicTarihi)) / 86400000)
    : 0
  const bugun = bugununGunu()

  return (
    <>
      <PageHeader eyebrow="Üye Paneli" title={`Merhaba, ${kullanici.adSoyad.split(' ')[0]} 👋`} subtitle="Bugün de hedeflerine bir adım daha yaklaş." />

      {/* Üyelik kartı */}
      {durum.hata ? (
        <ErrorBox mesaj={durum.hata} onRetry={durum.yenile} />
      ) : !d ? (
        <Spinner />
      ) : d.uyelikGecerli ? (
        <div className="glass relative animate-fade-up overflow-hidden p-6 sm:p-8">
          <div className="pointer-events-none absolute -right-20 -top-20 size-72 rounded-full bg-lime/10 blur-3xl" />
          <div className="relative flex flex-col items-center gap-8 sm:flex-row">
            <KalanGunHalkasi kalan={d.kalanGun} toplam={toplamGun} />
            <div className="flex-1 text-center sm:text-left">
              <p className="text-xs font-semibold uppercase tracking-[0.25em] text-lime">Aktif Üyelik</p>
              <h2 className="mt-1 font-display text-3xl font-bold text-white">{d.paketAdi}</h2>
              <div className="mt-4 flex flex-wrap justify-center gap-6 text-sm sm:justify-start">
                <div><p className="text-xs text-muted">Başlangıç</p><p className="font-semibold text-white">{tarih(d.baslangicTarihi)}</p></div>
                <div><p className="text-xs text-muted">Mevcut paket bitişi</p><p className="font-semibold text-white">{tarih(d.bitisTarihi)}</p></div>
                {d.sonBitisTarihi !== d.bitisTarihi && (
                  <div><p className="text-xs text-muted">Yenilemelerle bitiş</p><p className="font-semibold text-lime">{tarih(d.sonBitisTarihi)}</p></div>
                )}
              </div>
              {d.kalanGun <= 7 && (
                <p className="mt-4 inline-flex items-center gap-2 rounded-xl bg-ember/10 px-3 py-2 text-sm text-ember">
                  <AlertTriangle className="size-4" /> Üyeliğin yakında bitiyor — kesintisiz devam için yenile.
                </p>
              )}
            </div>
            <Link to="/uye/paketler"><Button variant={d.kalanGun <= 7 ? 'ember' : 'ghost'}><CreditCard className="size-4" /> Yenile</Button></Link>
          </div>
        </div>
      ) : (
        <div className="relative animate-fade-up overflow-hidden rounded-2xl border border-danger/40 bg-gradient-to-br from-danger/15 to-panel p-6 sm:p-8">
          <div className="flex flex-col items-start gap-4 sm:flex-row sm:items-center sm:justify-between">
            <div>
              <p className="text-xs font-semibold uppercase tracking-[0.25em] text-danger">Aktif üyelik yok</p>
              <h2 className="mt-1 font-display text-2xl font-bold text-white">Salona giriş ve ders kaydı için paket seç</h2>
              <p className="mt-1 text-sm text-muted">
                {d.uyeDurum !== 'Aktif' ? `Hesap durumu: ${d.uyeDurum}. ` : ''}Turnike, süresi dolmuş üyeliklerde girişi otomatik engeller.
              </p>
            </div>
            <Link to="/uye/paketler"><Button>Paketleri Gör <ArrowRight className="size-4" /></Button></Link>
          </div>
        </div>
      )}

      <div className="mt-6 grid gap-6 lg:grid-cols-5">
        <Card className="lg:col-span-3">
          <CardHeader
            icon={CalendarCheck}
            title="Kayıtlı Derslerim"
            action={<Link to="/uye/program" className="text-xs font-semibold text-lime hover:underline">Programa git →</Link>}
          />
          <Async state={{ ...kayitlar, veri: kayitlar.veri?.filter((k) => k.durum === 'Aktif') }} bosMesaj="Henüz bir derse kayıtlı değilsin.">
            {(liste) => (
              <ul className="space-y-2">
                {liste.map((k) => (
                  <li key={k.kayitId} className={`flex items-center gap-4 rounded-xl border px-4 py-3 ${k.gunAdi === bugun ? 'border-lime/30 bg-lime/[0.04]' : 'border-white/[0.04] bg-white/[0.02]'}`}>
                    <div className="w-20 shrink-0">
                      <p className={`text-xs font-semibold uppercase ${k.gunAdi === bugun ? 'text-lime' : 'text-muted'}`}>{k.gunAdi === bugun ? 'Bugün' : k.gunAdi}</p>
                      <p className="font-display text-lg font-bold text-white">{kisaSaat(k.baslangicSaati)}</p>
                    </div>
                    <div className="min-w-0 flex-1">
                      <p className="truncate font-semibold text-white">{k.dersAdi}</p>
                      <p className="flex flex-wrap gap-x-3 text-xs text-muted">
                        <span>{k.antrenorAdi}</span>
                        <span className="inline-flex items-center gap-1"><MapPin className="size-3" />{k.salonBolumu}</span>
                        <span className="inline-flex items-center gap-1"><Clock className="size-3" />{kisaSaat(k.baslangicSaati)}–{kisaSaat(k.bitisSaati)}</span>
                      </p>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </Async>
        </Card>

        <Card className="lg:col-span-2">
          <CardHeader icon={DoorOpen} title="Son Salon Girişlerim" />
          <Async state={girisler} bosMesaj="Henüz giriş kaydın yok.">
            {(liste) => (
              <ul className="divide-y divide-white/[0.04]">
                {liste.slice(0, 8).map((g) => (
                  <li key={g.girisId} className="flex items-center justify-between py-2.5 text-sm">
                    <span className="text-soft">{tarihSaat(g.girisZamani)}</span>
                    <span className="text-xs text-muted">
                      {g.cikisZamani ? `${Math.round((new Date(g.cikisZamani) - new Date(g.girisZamani)) / 60000)} dk` : 'Salonda'} · T{g.turnikeNo}
                    </span>
                  </li>
                ))}
              </ul>
            )}
          </Async>
        </Card>
      </div>

      <div className="mt-6 lg:hidden">
        <Link to="/uye/program"><Button variant="ghost" className="w-full"><CalendarDays className="size-4" /> Haftalık Programı Gör</Button></Link>
      </div>
    </>
  )
}

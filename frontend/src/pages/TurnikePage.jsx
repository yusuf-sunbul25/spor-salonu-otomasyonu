import { useEffect, useRef, useState } from 'react'
import { ScanLine, ShieldCheck, ShieldX, LogOut, History, Fingerprint, Loader2, CalendarClock, Database } from 'lucide-react'
import { girisApi } from '../api/endpoints'
import { hataMesaji } from '../api/client'
import { Async, Badge, Button, Card, CardHeader, PageHeader, useApi } from '../components/ui'
import { useToast } from '../context/ToastContext'
import { saat, tarih, tarihSaat } from '../utils/format'

export default function TurnikePage() {
  const toast = useToast()
  const [anahtar, setAnahtar] = useState('')
  const [turnike, setTurnike] = useState(1)
  const [sonuc, setSonuc] = useState(null) // { tur: 'ok' | 'red', ... }
  const [bekliyor, setBekliyor] = useState(false)
  const inputRef = useRef(null)
  const sonGirisler = useApi(() => girisApi.sonGirisler(15), [])

  // Son hareketleri 15 sn'de bir yenile
  useEffect(() => {
    const t = setInterval(() => sonGirisler.yenile(), 15000)
    return () => clearInterval(t)
  }, [sonGirisler.yenile])

  const dene = async (e) => {
    e.preventDefault()
    if (!anahtar.trim()) return
    setBekliyor(true)
    setSonuc(null)
    try {
      const r = await girisApi.girisYap(anahtar.trim(), turnike)
      setSonuc({ tur: 'ok', ...r })
      sonGirisler.yenile()
    } catch (err) {
      const d = err.response?.data
      setSonuc({ tur: 'red', mesaj: hataMesaji(err), kod: d?.kod, durum: d?.durum, detay: d?.detay })
    } finally {
      setBekliyor(false)
      setAnahtar('')
      inputRef.current?.focus()
    }
  }

  const cikis = async (girisId) => {
    try {
      await girisApi.cikisYap(girisId)
      toast.basari('Çıkış kaydedildi.')
      sonGirisler.yenile()
    } catch (err) {
      toast.hata(hataMesaji(err))
    }
  }

  return (
    <>
      <PageHeader eyebrow="Resepsiyon" title="Canlı Turnike" subtitle="Üye ID, TC kimlik no veya e-posta ile giriş denemesi yapın. Kontrolü SQL trigger'ı yapar." />

      <div className="grid gap-6 lg:grid-cols-5">
        {/* Okutma alanı */}
        <Card className="lg:col-span-2">
          <form onSubmit={dene} className="space-y-5">
            <div className="relative mx-auto grid size-32 place-items-center">
              <div className={`absolute inset-0 rounded-full border-2 border-dashed ${bekliyor ? 'animate-spin border-lime/60' : 'border-white/10'}`} style={{ animationDuration: '3s' }} />
              <div className="absolute inset-3 rounded-full bg-lime/5" />
              <Fingerprint className={`relative size-14 ${bekliyor ? 'text-lime' : 'text-muted'}`} strokeWidth={1.5} />
            </div>

            <div>
              <label className="label" htmlFor="anahtar">Üye ID / TC / E-posta</label>
              <input
                id="anahtar"
                ref={inputRef}
                autoFocus
                className="input py-3.5 text-center font-display text-lg tracking-wider"
                placeholder="örn. 11 · 22334455667 · ad@mail.com"
                value={anahtar}
                onChange={(e) => setAnahtar(e.target.value)}
              />
            </div>

            <div>
              <span className="label">Turnike</span>
              <div className="grid grid-cols-4 gap-2">
                {[1, 2, 3, 4].map((n) => (
                  <button
                    type="button"
                    key={n}
                    onClick={() => setTurnike(n)}
                    className={`rounded-xl border py-2 text-sm font-semibold transition ${
                      turnike === n ? 'border-lime/60 bg-lime/10 text-lime' : 'border-white/[0.06] text-muted hover:text-white'
                    }`}
                  >
                    T{n}
                  </button>
                ))}
              </div>
            </div>

            <Button type="submit" loading={bekliyor} disabled={!anahtar.trim()} className="w-full py-3.5 text-base">
              <ScanLine className="size-5" /> Girişi Dene
            </Button>
          </form>
        </Card>

        {/* Sonuç ekranı */}
        <div className="lg:col-span-3">
          <SonucPaneli sonuc={sonuc} bekliyor={bekliyor} />
        </div>
      </div>

      <Card className="mt-6">
        <CardHeader
          icon={History}
          title="Son Giriş Hareketleri"
          subtitle="SALON_GIRIS tablosu · 15 sn'de bir otomatik yenilenir"
          action={sonGirisler.yukleniyor && <Loader2 className="size-4 animate-spin text-muted" />}
        />
        <Async state={sonGirisler} bosMesaj="Henüz giriş yok.">
          {(liste) => (
            <div className="-mx-5 overflow-x-auto px-5">
              <table className="w-full min-w-[520px] text-sm">
                <thead className="text-left text-xs uppercase tracking-wider text-muted">
                  <tr>
                    <th className="pb-3 font-medium">Üye</th>
                    <th className="pb-3 font-medium">Giriş</th>
                    <th className="pb-3 font-medium">Çıkış</th>
                    <th className="pb-3 font-medium">Turnike</th>
                    <th className="pb-3" />
                  </tr>
                </thead>
                <tbody className="divide-y divide-white/[0.04]">
                  {liste.map((g) => (
                    <tr key={g.girisId} className="hover:bg-white/[0.02]">
                      <td className="py-2.5">
                        <span className="font-semibold text-white">{g.adSoyad}</span>
                        <span className="ml-2 text-xs text-muted">#{g.uyeId}</span>
                      </td>
                      <td className="py-2.5 tabular-nums text-soft">{tarihSaat(g.girisZamani)}</td>
                      <td className="py-2.5 tabular-nums">
                        {g.cikisZamani ? <span className="text-muted">{saat(g.cikisZamani)}</span> : <Badge tone="lime">● Salonda</Badge>}
                      </td>
                      <td className="py-2.5 text-muted">T{g.turnikeNo}</td>
                      <td className="py-2.5 text-right">
                        {!g.cikisZamani && (
                          <button onClick={() => cikis(g.girisId)} className="inline-flex items-center gap-1 rounded-lg px-2 py-1 text-xs text-muted hover:bg-white/5 hover:text-white">
                            <LogOut className="size-3.5" /> Çıkış
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </Async>
      </Card>
    </>
  )
}

function SonucPaneli({ sonuc, bekliyor }) {
  if (!sonuc) {
    return (
      <div className="glass flex h-full min-h-[22rem] flex-col items-center justify-center gap-3 p-8 text-center">
        <ScanLine className={`size-12 ${bekliyor ? 'animate-pulse text-lime' : 'text-white/15'}`} />
        <p className="font-display text-xl font-semibold text-white">{bekliyor ? 'Kontrol ediliyor…' : 'Turnike hazır'}</p>
        <p className="max-w-xs text-sm text-muted">Giriş denemesi SALON_GIRIS tablosuna INSERT edilir; üyelik geçersizse trigger işlemi geri alır.</p>
      </div>
    )
  }

  if (sonuc.tur === 'ok') {
    const u = sonuc.uye
    return (
      <div className="relative flex h-full min-h-[22rem] animate-pop flex-col items-center justify-center overflow-hidden rounded-2xl border border-ok/40 bg-gradient-to-br from-ok/15 via-panel to-panel p-8 text-center">
        <div className="pointer-events-none absolute -top-20 size-72 rounded-full bg-ok/20 blur-3xl" />
        <span className="relative grid size-20 place-items-center rounded-full bg-ok text-obsidian shadow-[0_0_60px_-10px_rgb(74_222_128/0.9)]">
          <ShieldCheck className="size-10" strokeWidth={2.2} />
        </span>
        <p className="relative mt-5 text-xs font-semibold uppercase tracking-[0.3em] text-ok">Erişim Onaylandı</p>
        <h2 className="relative mt-2 font-display text-3xl font-bold text-white">{u.ad} {u.soyad}</h2>
        <p className="relative mt-1 text-sm text-soft">{sonuc.mesaj}</p>

        <div className="relative mt-6 grid w-full max-w-md grid-cols-3 gap-3">
          <Bilgi etiket="Kalan Gün" deger={u.kalanGun} vurgu />
          <Bilgi etiket="Paket" deger={u.paketAdi} />
          <Bilgi etiket="Bitiş" deger={tarih(u.sonBitisTarihi)} />
        </div>
        <p className="relative mt-4 text-xs text-muted">Giriş #{sonuc.girisId} · {saat(sonuc.girisZamani)}</p>
      </div>
    )
  }

  const d = sonuc.detay
  return (
    <div className="relative flex h-full min-h-[22rem] animate-shake flex-col items-center justify-center overflow-hidden rounded-2xl border border-danger/50 bg-gradient-to-br from-danger/20 via-panel to-panel p-8 text-center">
      <div className="pointer-events-none absolute -top-20 size-72 rounded-full bg-danger/25 blur-3xl" />
      <span className="relative grid size-20 place-items-center rounded-full bg-danger text-obsidian shadow-[0_0_60px_-10px_rgb(248_113_113/0.9)]">
        <ShieldX className="size-10" strokeWidth={2.2} />
      </span>
      <p className="relative mt-5 text-xs font-semibold uppercase tracking-[0.3em] text-danger">Erişim Engellendi</p>
      {d?.adSoyad && <h2 className="relative mt-2 font-display text-3xl font-bold text-white">{d.adSoyad}</h2>}
      <p className="relative mt-3 max-w-md text-base text-white/90">{sonuc.mesaj}</p>

      {d && (
        <div className="relative mt-5 flex flex-wrap justify-center gap-2 text-xs">
          <Badge tone="danger">
            <CalendarClock className="size-3" /> Son üyelik bitişi: {d.sonUyelikBitis ? tarih(d.sonUyelikBitis) : 'hiç üyelik yok'}
          </Badge>
          <Badge tone="muted">Hesap: {d.uyeDurum}</Badge>
        </div>
      )}
      {sonuc.kod && (
        <p className="relative mt-4 inline-flex items-center gap-1.5 font-mono text-[11px] text-muted">
          <Database className="size-3" /> MSSQL hata {sonuc.kod} · HTTP {sonuc.durum}
        </p>
      )}
    </div>
  )
}

function Bilgi({ etiket, deger, vurgu }) {
  return (
    <div className="rounded-xl border border-white/[0.06] bg-obsidian/50 px-3 py-3">
      <p className="text-[10px] uppercase tracking-wider text-muted">{etiket}</p>
      <p className={`mt-1 truncate font-display font-bold ${vurgu ? 'text-3xl text-ok' : 'text-sm text-white'}`}>{deger ?? '—'}</p>
    </div>
  )
}

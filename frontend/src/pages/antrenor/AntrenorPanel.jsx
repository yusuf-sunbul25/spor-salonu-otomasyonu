import { useMemo, useState } from 'react'
import { ClipboardList, Users, Gauge, CalendarDays, Phone, Mail, CheckSquare, Square, AlertTriangle } from 'lucide-react'
import { antrenorApi } from '../../api/endpoints'
import { Async, Badge, Card, CardHeader, PageHeader, ProgressBar, useApi } from '../../components/ui'
import HaftalikProgram from '../../components/HaftalikProgram'
import { useAuth } from '../../context/AuthContext'
import { kisaSaat } from '../../utils/format'

export default function AntrenorPanel() {
  const { kullanici } = useAuth()
  const dersler = useApi(() => antrenorApi.derslerim(kullanici.id), [kullanici.id])
  const [seciliId, setSeciliId] = useState(null)
  // Yoklama işaretleri yalnızca ekranda tutulur (oturum içi takip)
  const [yoklama, setYoklama] = useState({})

  const liste = dersler.veri || []
  const secili = liste.find((d) => d.programId === seciliId) || liste[0]

  const istatistik = useMemo(() => {
    const kontenjan = liste.reduce((t, d) => t + d.kontenjan, 0)
    const kayit = liste.reduce((t, d) => t + d.kayitliUyeSayisi, 0)
    return { seans: liste.length, kayit, oran: kontenjan ? Math.round((100 * kayit) / kontenjan) : 0 }
  }, [liste])

  const isaretle = (programId, uyeId) =>
    setYoklama((y) => ({ ...y, [`${programId}-${uyeId}`]: !y[`${programId}-${uyeId}`] }))

  return (
    <>
      <PageHeader eyebrow="Antrenör Paneli" title="Derslerim" subtitle="Haftalık seansların, doluluk oranları ve kayıtlı üye listeleri." />

      <div className="mb-6 grid grid-cols-3 gap-3 sm:gap-4">
        {[
          { icon: CalendarDays, etiket: 'Haftalık Seans', deger: istatistik.seans },
          { icon: Users, etiket: 'Toplam Kayıt', deger: istatistik.kayit },
          { icon: Gauge, etiket: 'Ort. Doluluk', deger: `%${istatistik.oran}` },
        ].map(({ icon: Icon, etiket, deger }) => (
          <div key={etiket} className="glass p-4 sm:p-5">
            <Icon className="size-5 text-lime" />
            <p className="mt-3 font-display text-2xl font-bold text-white sm:text-3xl">{deger}</p>
            <p className="text-xs text-muted">{etiket}</p>
          </div>
        ))}
      </div>

      <Async state={dersler} bosMesaj="Henüz programda dersiniz yok. 'Program Ekle' sayfasından seans oluşturabilirsiniz.">
        {() => (
          <div className="grid gap-6 xl:grid-cols-5">
            <Card className="xl:col-span-3">
              <CardHeader icon={ClipboardList} title="Haftalık Program" subtitle="Yoklama listesini görmek için bir derse tıklayın" />
              <HaftalikProgram dar seanslar={liste} onSeansClick={(s) => setSeciliId(s.programId)} seciliId={secili?.programId} />
            </Card>

            <Card className="h-fit xl:sticky xl:top-6 xl:col-span-2">
              {secili && (
                <>
                  <div className="mb-4">
                    <p className="text-xs font-semibold uppercase tracking-wider text-lime">{secili.gunAdi} · {kisaSaat(secili.baslangicSaati)}–{kisaSaat(secili.bitisSaati)}</p>
                    <h3 className="mt-1 font-display text-xl font-semibold text-white">{secili.dersAdi}</h3>
                    <p className="text-sm text-muted">{secili.salonBolumu}</p>
                    <div className="mt-3 flex items-center gap-3">
                      <ProgressBar value={(100 * secili.kayitliUyeSayisi) / secili.kontenjan} />
                      <span className="shrink-0 text-xs tabular-nums text-soft">{secili.kayitliUyeSayisi}/{secili.kontenjan}</span>
                    </div>
                  </div>

                  <div className="mb-2 flex items-center justify-between text-xs text-muted">
                    <span>Yoklama listesi</span>
                    <span>{secili.uyeler.filter((u) => yoklama[`${secili.programId}-${u.uyeId}`]).length}/{secili.uyeler.length} geldi</span>
                  </div>

                  {secili.uyeler.length === 0 ? (
                    <p className="py-8 text-center text-sm text-muted">Bu derse henüz kayıtlı üye yok.</p>
                  ) : (
                    <ul className="space-y-2">
                      {secili.uyeler.map((u) => {
                        const geldi = !!yoklama[`${secili.programId}-${u.uyeId}`]
                        return (
                          <li key={u.kayitId}>
                            <button
                              onClick={() => isaretle(secili.programId, u.uyeId)}
                              className={`flex w-full items-center gap-3 rounded-xl border px-3 py-2.5 text-left transition ${geldi ? 'border-lime/40 bg-lime/[0.06]' : 'border-white/[0.04] bg-white/[0.02] hover:border-white/10'}`}
                            >
                              {geldi ? <CheckSquare className="size-5 shrink-0 text-lime" /> : <Square className="size-5 shrink-0 text-muted" />}
                              <div className="min-w-0 flex-1">
                                <p className="truncate text-sm font-semibold text-white">{u.ad} {u.soyad}</p>
                                <p className="flex flex-wrap gap-x-3 text-[11px] text-muted">
                                  <span className="inline-flex items-center gap-1"><Phone className="size-3" />{u.telefon || '—'}</span>
                                  <span className="inline-flex items-center gap-1"><Mail className="size-3" />{u.email}</span>
                                </p>
                              </div>
                              {u.uyelikGecerli ? (
                                u.kalanGun <= 7 && <Badge tone="ember">{u.kalanGun} gün</Badge>
                              ) : (
                                <Badge tone="danger"><AlertTriangle className="size-3" /> Üyelik bitti</Badge>
                              )}
                            </button>
                          </li>
                        )
                      })}
                    </ul>
                  )}
                </>
              )}
            </Card>
          </div>
        )}
      </Async>
    </>
  )
}

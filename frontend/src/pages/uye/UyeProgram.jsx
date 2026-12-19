import { useState } from 'react'
import { Check, X, Lock, Search } from 'lucide-react'
import { dersApi, antrenorApi } from '../../api/endpoints'
import { hataMesaji } from '../../api/client'
import { Async, Card, GunSecici, PageHeader, useApi } from '../../components/ui'
import HaftalikProgram from '../../components/HaftalikProgram'
import { useToast } from '../../context/ToastContext'
import { GUNLER, bugununGunu } from '../../utils/format'

export default function UyeProgram() {
  const toast = useToast()
  const [gun, setGun] = useState(bugununGunu())
  const [antrenorId, setAntrenorId] = useState('')
  const [islemde, setIslemde] = useState(null)

  // Gün ve antrenör filtresi backend'e gönderilir (GET /api/program?gun=&antrenorId=)
  const program = useApi(() => dersApi.program(gun, antrenorId), [gun, antrenorId])
  const antrenorler = useApi(() => antrenorApi.listele(), [])

  const kayit = async (s) => {
    setIslemde(s.programId)
    try {
      if (s.benimKaydim) {
        await dersApi.kayitIptal(s.programId)
        toast.basari(`${s.dersAdi} kaydın iptal edildi.`)
      } else {
        await dersApi.kayitOl(s.programId)
        toast.basari(`${s.dersAdi} (${s.gunAdi} ${s.baslangicSaati.slice(0, 5)}) dersine kaydoldun!`)
      }
      await program.yenile()
    } catch (err) {
      // Kontenjan doluysa / üyelik bitmişse SQL trigger mesajı burada gösterilir
      toast.hata(hataMesaji(err))
      program.yenile()
    } finally {
      setIslemde(null)
    }
  }

  return (
    <>
      <PageHeader eyebrow="Ders Programı" title="Haftalık Takvim" subtitle="Tek tıkla derse kaydol veya kaydını iptal et. Kontenjan kontrolü veritabanı trigger'ı ile yapılır." />

      <Card className="mb-5">
        <div className="flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between">
          <GunSecici gunler={GUNLER} secili={gun} onChange={setGun} />
          <div className="relative lg:w-60">
            <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted" />
            <select className="input pl-9" value={antrenorId} onChange={(e) => setAntrenorId(e.target.value)}>
              <option value="">Tüm antrenörler</option>
              {(antrenorler.veri || []).map((a) => <option key={a.antrenorId} value={a.antrenorId}>{a.ad} {a.soyad}</option>)}
            </select>
          </div>
        </div>
      </Card>

      <Async state={program} bosMesaj="Seçilen filtrelere uygun ders yok.">
        {(liste) => (
          <HaftalikProgram
            seanslar={liste}
            gunFiltresi={gun}
            aksiyon={(s) => {
              const dolu = s.bosYer <= 0 && !s.benimKaydim
              return (
                <button
                  onClick={() => kayit(s)}
                  disabled={dolu || islemde === s.programId}
                  title={dolu ? 'Kontenjan dolu' : undefined}
                  className={`flex w-full items-center justify-center gap-1.5 rounded-lg py-2 text-xs font-bold transition active:scale-[0.97] disabled:cursor-not-allowed
                    ${s.benimKaydim
                      ? 'border border-white/10 bg-white/[0.04] text-soft hover:border-danger/40 hover:bg-danger/10 hover:text-danger'
                      : dolu
                        ? 'bg-white/[0.04] text-muted'
                        : 'bg-lime text-obsidian hover:bg-lime-deep'}`}
                >
                  {s.benimKaydim ? <><X className="size-3.5" /> İptal Et</> : dolu ? <><Lock className="size-3.5" /> Kontenjan Dolu</> : <><Check className="size-3.5" /> Derse Kayıt Ol</>}
                </button>
              )
            }}
          />
        )}
      </Async>
    </>
  )
}

import { useState } from 'react'
import { Check, CreditCard, Banknote, Landmark, Receipt, Sparkles } from 'lucide-react'
import { paketApi, uyeApi } from '../../api/endpoints'
import { hataMesaji } from '../../api/client'
import { Async, Badge, Button, Card, CardHeader, Modal, PageHeader, useApi } from '../../components/ui'
import { useAuth } from '../../context/AuthContext'
import { useToast } from '../../context/ToastContext'
import { odemeDurumEtiketi, para, tarih, tarihSaat, yontemEtiketi } from '../../utils/format'

const YONTEMLER = [
  { id: 'Kredi Karti', icon: CreditCard },
  { id: 'Havale', icon: Landmark },
  { id: 'Nakit', icon: Banknote },
]

export default function UyePaketler() {
  const { kullanici } = useAuth()
  const toast = useToast()
  const paketler = useApi(() => paketApi.listele(), [])
  const odemeler = useApi(() => uyeApi.odemeler(kullanici.id), [kullanici.id])
  const [secili, setSecili] = useState(null)
  const [yontem, setYontem] = useState('Kredi Karti')
  const [yukleniyor, setYukleniyor] = useState(false)

  const satinAl = async () => {
    setYukleniyor(true)
    try {
      const r = await paketApi.satinAl({ paketId: secili.paketId, odemeYontemi: yontem })
      toast.basari(`${secili.paketAdi} satın alındı! Geçerlilik: ${tarih(r.baslangicTarihi)} – ${tarih(r.bitisTarihi)}`)
      setSecili(null)
      odemeler.yenile()
    } catch (err) {
      toast.hata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  // En iyi gün başı fiyatlı paketi "avantajlı" işaretle
  const enAvantajli = (paketler.veri || []).reduce(
    (en, p) => (p.sureGun >= 30 && (!en || p.ucret / p.sureGun < en.ucret / en.sureGun) ? p : en),
    null,
  )

  return (
    <>
      <PageHeader eyebrow="Üyelik" title="Paket & Ödemeler" subtitle="Yeni paket satın al veya mevcut üyeliğini uzat. Süren üyeliğin varsa yeni paket onun bitişinden sonra başlar." />

      <Async state={paketler} bosMesaj="Satışta paket yok.">
        {(liste) => (
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
            {liste.map((p, i) => {
              const avantajli = enAvantajli?.paketId === p.paketId
              return (
                <div
                  key={p.paketId}
                  className={`glass relative flex animate-fade-up flex-col overflow-hidden p-6 transition hover:-translate-y-1 ${avantajli ? 'border-lime/40' : ''}`}
                  style={{ animationDelay: `${i * 50}ms` }}
                >
                  {avantajli && (
                    <>
                      <div className="pointer-events-none absolute -right-12 -top-12 size-40 rounded-full bg-lime/15 blur-2xl" />
                      <Badge tone="lime" className="absolute right-4 top-4"><Sparkles className="size-3" /> En avantajlı</Badge>
                    </>
                  )}
                  <p className="text-xs font-semibold uppercase tracking-wider text-muted">{p.sureGun} gün</p>
                  <h3 className="mt-1 font-display text-xl font-semibold text-white">{p.paketAdi}</h3>
                  <p className="mt-4 font-display text-4xl font-bold text-white">{para(p.ucret)}</p>
                  <p className="text-xs text-muted">günlük {para(p.ucret / p.sureGun)}</p>
                  <p className="mt-4 flex-1 text-sm text-soft">{p.aciklama}</p>
                  <Button className="mt-6 w-full" variant={avantajli ? 'primary' : 'ghost'} onClick={() => setSecili(p)}>
                    Satın Al
                  </Button>
                </div>
              )
            })}
          </div>
        )}
      </Async>

      <Card className="mt-6">
        <CardHeader icon={Receipt} title="Ödeme Geçmişim" subtitle="ODEME tablosu" />
        <Async state={odemeler} bosMesaj="Henüz ödeme kaydın yok.">
          {(liste) => (
            <div className="-mx-5 overflow-x-auto px-5">
              <table className="w-full min-w-[600px] text-sm">
                <thead className="text-left text-xs uppercase tracking-wider text-muted">
                  <tr>
                    <th className="pb-3 font-medium">Tarih</th>
                    <th className="pb-3 font-medium">Paket</th>
                    <th className="pb-3 font-medium">Geçerlilik</th>
                    <th className="pb-3 font-medium">Yöntem</th>
                    <th className="pb-3 font-medium">Durum</th>
                    <th className="pb-3 text-right font-medium">Tutar</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-white/[0.04]">
                  {liste.map((o) => (
                    <tr key={o.odemeId}>
                      <td className="py-3 tabular-nums text-soft">{tarihSaat(o.odemeTarihi)}</td>
                      <td className="py-3 font-semibold text-white">{o.paketAdi}</td>
                      <td className="py-3 text-xs text-muted">{tarih(o.baslangicTarihi)} – {tarih(o.bitisTarihi)}</td>
                      <td className="py-3 text-soft">{yontemEtiketi[o.odemeYontemi]}</td>
                      <td className="py-3"><Badge tone={o.durum === 'Tamamlandi' ? 'lime' : o.durum === 'Iade' ? 'danger' : 'ember'}>{odemeDurumEtiketi[o.durum]}</Badge></td>
                      <td className="py-3 text-right font-semibold tabular-nums text-white">{para(o.tutar)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </Async>
      </Card>

      <Modal open={!!secili} onClose={() => setSecili(null)} title="Ödeme">
        {secili && (
          <div className="space-y-5">
            <div className="rounded-xl border border-lime/25 bg-lime/[0.05] p-4">
              <p className="text-xs uppercase tracking-wider text-muted">Seçilen paket</p>
              <div className="mt-1 flex items-end justify-between">
                <p className="font-display text-lg font-semibold text-white">{secili.paketAdi}</p>
                <p className="font-display text-2xl font-bold text-lime">{para(secili.ucret)}</p>
              </div>
              <p className="text-xs text-muted">{secili.sureGun} gün</p>
            </div>
            <div>
              <span className="label">Ödeme yöntemi</span>
              <div className="grid grid-cols-3 gap-2">
                {YONTEMLER.map(({ id, icon: Icon }) => (
                  <button key={id} onClick={() => setYontem(id)}
                    className={`flex flex-col items-center gap-1.5 rounded-xl border py-3 text-xs font-semibold transition ${yontem === id ? 'border-lime/60 bg-lime/10 text-lime' : 'border-white/[0.06] text-muted hover:text-white'}`}>
                    <Icon className="size-5" /> {yontemEtiketi[id]}
                  </button>
                ))}
              </div>
            </div>
            <p className="text-xs text-muted">Bu bir ders projesidir; gerçek ödeme alınmaz. İşlem sp_UyelikSatinAl ile UYELIK + ODEME kaydını atomik olarak oluşturur.</p>
            <Button onClick={satinAl} loading={yukleniyor} className="w-full py-3"><Check className="size-4" /> {para(secili.ucret)} Öde</Button>
          </div>
        )}
      </Modal>
    </>
  )
}

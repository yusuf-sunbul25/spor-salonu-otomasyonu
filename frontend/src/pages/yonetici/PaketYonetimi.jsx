import { useState } from 'react'
import { Plus, Pencil, Package, CalendarRange } from 'lucide-react'
import { paketApi } from '../../api/endpoints'
import { hataMesaji } from '../../api/client'
import { Async, Badge, Button, Field, Modal, PageHeader, useApi } from '../../components/ui'
import { useToast } from '../../context/ToastContext'
import { para } from '../../utils/format'

const BOS = { paketAdi: '', sureGun: 30, ucret: '', aciklama: '', aktifMi: true }

export default function PaketYonetimi() {
  const toast = useToast()
  const paketler = useApi(() => paketApi.listele(true), [])
  const [duzenlenen, setDuzenlenen] = useState(null) // null | { ...form, paketId? }
  const [yukleniyor, setYukleniyor] = useState(false)

  const kaydet = async (e) => {
    e.preventDefault()
    setYukleniyor(true)
    const govde = { ...duzenlenen, sureGun: Number(duzenlenen.sureGun), ucret: Number(duzenlenen.ucret) }
    try {
      if (duzenlenen.paketId) await paketApi.guncelle(duzenlenen.paketId, govde)
      else await paketApi.ekle(govde)
      toast.basari(`"${govde.paketAdi}" kaydedildi.`)
      setDuzenlenen(null)
      paketler.yenile()
    } catch (err) {
      toast.hata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  const set = (k) => (e) => setDuzenlenen((f) => ({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value }))

  return (
    <>
      <PageHeader
        eyebrow="Yönetim"
        title="Paketler & Fiyatlandırma"
        subtitle="UYELIK_PAKETI tablosu: süre ve ücret tanımları."
        action={<Button onClick={() => setDuzenlenen(BOS)}><Plus className="size-4" /> Yeni Paket</Button>}
      />

      <Async state={paketler} bosMesaj="Henüz paket tanımlanmamış.">
        {(liste) => (
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
            {liste.map((p, i) => (
              <div key={p.paketId} className={`glass animate-fade-up p-5 transition hover:-translate-y-0.5 ${!p.aktifMi ? 'opacity-55' : ''}`} style={{ animationDelay: `${i * 40}ms` }}>
                <div className="flex items-start justify-between">
                  <span className="grid size-10 place-items-center rounded-xl bg-lime/10 text-lime"><Package className="size-5" /></span>
                  {p.aktifMi ? <Badge tone="lime">Satışta</Badge> : <Badge>Pasif</Badge>}
                </div>
                <h3 className="mt-4 font-display text-lg font-semibold text-white">{p.paketAdi}</h3>
                <p className="mt-1 min-h-[2.5rem] text-sm text-muted">{p.aciklama || '—'}</p>
                <div className="mt-4 flex items-end justify-between">
                  <div>
                    <p className="font-display text-3xl font-bold text-white">{para(p.ucret)}</p>
                    <p className="mt-1 flex items-center gap-1 text-xs text-muted"><CalendarRange className="size-3.5" /> {p.sureGun} gün · {p.satisAdedi} satış</p>
                  </div>
                  <Button variant="ghost" className="px-3 py-1.5 text-xs" onClick={() => setDuzenlenen({ ...p, aciklama: p.aciklama || '' })}>
                    <Pencil className="size-3.5" /> Düzenle
                  </Button>
                </div>
              </div>
            ))}
          </div>
        )}
      </Async>

      <Modal open={!!duzenlenen} onClose={() => setDuzenlenen(null)} title={duzenlenen?.paketId ? 'Paketi Düzenle' : 'Yeni Paket'}>
        {duzenlenen && (
          <form onSubmit={kaydet} className="space-y-4">
            <Field label="Paket Adı"><input className="input" required value={duzenlenen.paketAdi} onChange={set('paketAdi')} /></Field>
            <div className="grid grid-cols-2 gap-3">
              <Field label="Süre (gün)"><input className="input" type="number" min={1} required value={duzenlenen.sureGun} onChange={set('sureGun')} /></Field>
              <Field label="Ücret (₺)"><input className="input" type="number" min={1} step="0.01" required value={duzenlenen.ucret} onChange={set('ucret')} /></Field>
            </div>
            <Field label="Açıklama"><textarea className="input min-h-20" value={duzenlenen.aciklama} onChange={set('aciklama')} /></Field>
            <label className="flex items-center gap-2 text-sm text-soft">
              <input type="checkbox" className="size-4 accent-[#A3E635]" checked={duzenlenen.aktifMi} onChange={set('aktifMi')} /> Satışta (aktif)
            </label>
            <Button type="submit" loading={yukleniyor} className="w-full">Kaydet</Button>
          </form>
        )}
      </Modal>
    </>
  )
}

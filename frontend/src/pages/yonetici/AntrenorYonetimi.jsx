import { useState } from 'react'
import { Dumbbell, Mail, Phone, UserPlus, CalendarDays } from 'lucide-react'
import { antrenorApi } from '../../api/endpoints'
import { hataMesaji } from '../../api/client'
import { Async, Badge, Button, Card, CardHeader, Field, PageHeader, useApi } from '../../components/ui'
import { useToast } from '../../context/ToastContext'
import SifreKurallari from '../../components/SifreKurallari'
import { sifreGecerli } from '../../utils/sifrePolitikasi'
import { tarih } from '../../utils/format'

const BOS = { ad: '', soyad: '', uzmanlikAlani: '', telefon: '', email: '', sifre: '' }

export default function AntrenorYonetimi() {
  const toast = useToast()
  const antrenorler = useApi(() => antrenorApi.listele(), [])
  const [form, setForm] = useState(BOS)
  const [yukleniyor, setYukleniyor] = useState(false)
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const gonder = async (e) => {
    e.preventDefault()
    setYukleniyor(true)
    try {
      await antrenorApi.ekle({ ...form, telefon: form.telefon || null, uzmanlikAlani: form.uzmanlikAlani || null })
      toast.basari(`${form.ad} ${form.soyad} antrenör olarak eklendi.`)
      setForm(BOS)
      antrenorler.yenile()
    } catch (err) {
      toast.hata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  return (
    <>
      <PageHeader eyebrow="Yönetim" title="Antrenörler" subtitle="Antrenör kadrosu ve haftalık ders yükü." />
      <div className="grid gap-6 xl:grid-cols-3">
        <div className="xl:col-span-2">
          <Async state={antrenorler} bosMesaj="Antrenör yok.">
            {(liste) => (
              <div className="grid gap-4 sm:grid-cols-2">
                {liste.map((a) => (
                  <div key={a.antrenorId} className="glass p-5">
                    <div className="flex items-start gap-3">
                      <span className="grid size-12 shrink-0 place-items-center rounded-2xl bg-gradient-to-br from-lime/30 to-ember/20 font-display text-lg font-bold text-white">
                        {a.ad[0]}{a.soyad[0]}
                      </span>
                      <div className="min-w-0 flex-1">
                        <div className="flex items-center justify-between gap-2">
                          <p className="truncate font-display font-semibold text-white">{a.ad} {a.soyad}</p>
                          {a.aktifMi ? <Badge tone="lime">Aktif</Badge> : <Badge>Pasif</Badge>}
                        </div>
                        <p className="text-sm text-lime/90">{a.uzmanlikAlani || 'Genel'}</p>
                      </div>
                    </div>
                    <div className="mt-4 space-y-1.5 text-xs text-muted">
                      <p className="flex items-center gap-2"><Mail className="size-3.5" /> {a.email}</p>
                      <p className="flex items-center gap-2"><Phone className="size-3.5" /> {a.telefon || '—'}</p>
                      <p className="flex items-center gap-2"><CalendarDays className="size-3.5" /> {a.haftalikSeans} seans / hafta · {tarih(a.iseGirisTarihi)}'den beri</p>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </Async>
        </div>

        <Card className="h-fit">
          <CardHeader icon={UserPlus} title="Antrenör Ekle" subtitle="Şifre BCrypt (cost 12) ile hash'lenerek saklanır" />
          <form onSubmit={gonder} className="space-y-3.5">
            <div className="grid grid-cols-2 gap-3">
              <Field label="Ad"><input className="input" required value={form.ad} onChange={set('ad')} /></Field>
              <Field label="Soyad"><input className="input" required value={form.soyad} onChange={set('soyad')} /></Field>
            </div>
            <Field label="Uzmanlık Alanı"><input className="input" value={form.uzmanlikAlani} onChange={set('uzmanlikAlani')} placeholder="örn. Pilates" /></Field>
            <Field label="Telefon"><input className="input" value={form.telefon} onChange={set('telefon')} /></Field>
            <Field label="E-posta"><input className="input" type="email" required value={form.email} onChange={set('email')} /></Field>
            <Field label="Şifre"><input className="input" required minLength={10} value={form.sifre} onChange={set('sifre')} /></Field>
            <SifreKurallari sifre={form.sifre} baglam={form} />
            <Button type="submit" loading={yukleniyor} disabled={!sifreGecerli(form.sifre, form)} className="w-full"><Dumbbell className="size-4" /> Kaydet</Button>
          </form>
        </Card>
      </div>
    </>
  )
}

import { useState } from 'react'
import { CalendarPlus, Trash2, BookPlus, CalendarDays } from 'lucide-react'
import { antrenorApi, dersApi } from '../../api/endpoints'
import { hataMesaji } from '../../api/client'
import { Async, Button, Card, CardHeader, Field, GunSecici, Modal, PageHeader, useApi } from '../../components/ui'
import HaftalikProgram from '../../components/HaftalikProgram'
import { useAuth } from '../../context/AuthContext'
import { useToast } from '../../context/ToastContext'
import { GUNLER } from '../../utils/format'

/**
 * Ders programı oluşturma ekranı.
 * Yönetici: tüm program + antrenör seçimi + yeni ders tanımı.
 * Antrenör (antrenorModu): yalnızca kendi seansları; antrenör ID'si backend'de token'dan alınır.
 */
export default function ProgramYonetimi({ antrenorModu = false }) {
  const { kullanici } = useAuth()
  const toast = useToast()
  const [gun, setGun] = useState('')
  const program = useApi(() => dersApi.program('', antrenorModu ? kullanici.id : undefined), [antrenorModu])
  const dersler = useApi(() => dersApi.dersler(), [])
  const antrenorler = useApi(() => (antrenorModu ? Promise.resolve([]) : antrenorApi.listele()), [antrenorModu])

  const bos = { dersId: '', antrenorId: '', salonBolumu: '', gunAdi: 'Pazartesi', baslangicSaati: '18:00', bitisSaati: '19:00', kontenjan: '' }
  const [form, setForm] = useState(bos)
  const [yukleniyor, setYukleniyor] = useState(false)
  const [dersModal, setDersModal] = useState(false)
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  // Ders seçilince bitiş saatini dersin süresine göre öner
  const dersSec = (e) => {
    const id = e.target.value
    const d = (dersler.veri || []).find((x) => String(x.dersId) === id)
    setForm((f) => {
      const yeni = { ...f, dersId: id }
      if (d && f.baslangicSaati) {
        const [h, m] = f.baslangicSaati.split(':').map(Number)
        const t = h * 60 + m + d.sureDakika
        yeni.bitisSaati = `${String(Math.floor(t / 60) % 24).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}`
      }
      return yeni
    })
  }

  const gonder = async (e) => {
    e.preventDefault()
    setYukleniyor(true)
    try {
      const s = await dersApi.programEkle({
        ...form,
        dersId: Number(form.dersId),
        antrenorId: form.antrenorId ? Number(form.antrenorId) : null,
        kontenjan: form.kontenjan ? Number(form.kontenjan) : null,
      })
      toast.basari(`${s.dersAdi} · ${s.gunAdi} ${s.baslangicSaati.slice(0, 5)} programa eklendi.`)
      program.yenile()
    } catch (err) {
      toast.hata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  const sil = async (s) => {
    if (!confirm(`${s.dersAdi} (${s.gunAdi} ${s.baslangicSaati.slice(0, 5)}) silinsin mi? Kayıtlı üyelerin kayıtları da silinir.`)) return
    try {
      await dersApi.programSil(s.programId)
      toast.basari('Seans silindi.')
      program.yenile()
    } catch (err) {
      toast.hata(hataMesaji(err))
    }
  }

  return (
    <>
      <PageHeader
        eyebrow={antrenorModu ? 'Antrenör' : 'Yönetim'}
        title={antrenorModu ? 'Program Ekle' : 'Ders Programı'}
        subtitle="DERS_PROGRAMI tablosu · çakışan antrenör / salon saatleri UNIQUE kısıtıyla engellenir."
        action={!antrenorModu && <Button variant="ghost" onClick={() => setDersModal(true)}><BookPlus className="size-4" /> Yeni Ders Tanımı</Button>}
      />

      <div className="grid gap-6 xl:grid-cols-4">
        <Card className="h-fit xl:col-span-1">
          <CardHeader icon={CalendarPlus} title="Seans Ekle" />
          <form onSubmit={gonder} className="space-y-3.5">
            <Field label="Ders">
              <select className="input" required value={form.dersId} onChange={dersSec}>
                <option value="">Seçiniz…</option>
                {(dersler.veri || []).map((d) => <option key={d.dersId} value={d.dersId}>{d.dersAdi} ({d.sureDakika} dk)</option>)}
              </select>
            </Field>
            {!antrenorModu && (
              <Field label="Antrenör">
                <select className="input" required value={form.antrenorId} onChange={set('antrenorId')}>
                  <option value="">Seçiniz…</option>
                  {(antrenorler.veri || []).filter((a) => a.aktifMi).map((a) => <option key={a.antrenorId} value={a.antrenorId}>{a.ad} {a.soyad}</option>)}
                </select>
              </Field>
            )}
            <Field label="Gün">
              <select className="input" value={form.gunAdi} onChange={set('gunAdi')}>
                {GUNLER.map((g) => <option key={g}>{g}</option>)}
              </select>
            </Field>
            <div className="grid grid-cols-2 gap-3">
              <Field label="Başlangıç"><input className="input" type="time" required value={form.baslangicSaati} onChange={set('baslangicSaati')} /></Field>
              <Field label="Bitiş"><input className="input" type="time" required value={form.bitisSaati} onChange={set('bitisSaati')} /></Field>
            </div>
            <Field label="Salon Bölümü"><input className="input" required value={form.salonBolumu} onChange={set('salonBolumu')} placeholder="örn. Stüdyo A" /></Field>
            <Field label="Kontenjan (boş = varsayılan)"><input className="input" type="number" min={1} value={form.kontenjan} onChange={set('kontenjan')} /></Field>
            <Button type="submit" loading={yukleniyor} className="w-full">Programa Ekle</Button>
          </form>
        </Card>

        <Card className="xl:col-span-3">
          <CardHeader icon={CalendarDays} title="Haftalık Program" subtitle={antrenorModu ? 'Yalnızca sizin seanslarınız' : 'Tüm seanslar'} />
          <div className="mb-4"><GunSecici gunler={GUNLER} secili={gun} onChange={setGun} /></div>
          <Async state={program} bosMesaj="Henüz seans yok.">
            {(liste) => (
              <HaftalikProgram
                dar
                seanslar={liste}
                gunFiltresi={gun}
                aksiyon={(s) => (
                  <button onClick={() => sil(s)} className="inline-flex items-center gap-1 rounded-lg px-2 py-1 text-[11px] text-muted transition hover:bg-danger/10 hover:text-danger">
                    <Trash2 className="size-3" /> Sil
                  </button>
                )}
              />
            )}
          </Async>
        </Card>
      </div>

      {!antrenorModu && <DersModal open={dersModal} onClose={() => setDersModal(false)} onKaydedildi={dersler.yenile} />}
    </>
  )
}

function DersModal({ open, onClose, onKaydedildi }) {
  const toast = useToast()
  const [form, setForm] = useState({ dersAdi: '', kategori: '', aciklama: '', varsayilanKontenjan: 20, sureDakika: 60 })
  const [yukleniyor, setYukleniyor] = useState(false)
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const gonder = async (e) => {
    e.preventDefault()
    setYukleniyor(true)
    try {
      await dersApi.dersEkle({ ...form, varsayilanKontenjan: Number(form.varsayilanKontenjan), sureDakika: Number(form.sureDakika) })
      toast.basari(`"${form.dersAdi}" dersi tanımlandı.`)
      onClose()
      onKaydedildi()
    } catch (err) {
      toast.hata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  return (
    <Modal open={open} onClose={onClose} title="Yeni Ders Tanımı">
      <form onSubmit={gonder} className="space-y-4">
        <Field label="Ders Adı"><input className="input" required value={form.dersAdi} onChange={set('dersAdi')} /></Field>
        <Field label="Kategori"><input className="input" required value={form.kategori} onChange={set('kategori')} placeholder="Kardiyo, Dans, Dövüş…" /></Field>
        <Field label="Açıklama"><textarea className="input min-h-20" value={form.aciklama} onChange={set('aciklama')} /></Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label="Varsayılan Kontenjan"><input className="input" type="number" min={1} required value={form.varsayilanKontenjan} onChange={set('varsayilanKontenjan')} /></Field>
          <Field label="Süre (dk)"><input className="input" type="number" min={10} max={240} required value={form.sureDakika} onChange={set('sureDakika')} /></Field>
        </div>
        <Button type="submit" loading={yukleniyor} className="w-full">Kaydet</Button>
      </form>
    </Modal>
  )
}

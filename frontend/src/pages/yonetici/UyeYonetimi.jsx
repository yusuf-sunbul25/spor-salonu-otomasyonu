import { useEffect, useState } from 'react'
import { Search, UserPlus, CreditCard, Users } from 'lucide-react'
import { authApi, paketApi, uyeApi } from '../../api/endpoints'
import { hataMesaji } from '../../api/client'
import { Async, Badge, Button, Card, Field, Modal, PageHeader, useApi } from '../../components/ui'
import { useToast } from '../../context/ToastContext'
import SifreKurallari from '../../components/SifreKurallari'
import { sifreGecerli } from '../../utils/sifrePolitikasi'
import { para, tarih, uyeDurumEtiketi, yontemEtiketi } from '../../utils/format'

export default function UyeYonetimi() {
  const toast = useToast()
  const [arama, setArama] = useState('')
  const [gecikmeliArama, setGecikmeliArama] = useState('')
  const [durum, setDurum] = useState('')
  const [yeniAcik, setYeniAcik] = useState(false)
  const [satisUye, setSatisUye] = useState(null)

  // Yazmayı bitirince (300 ms) sorgula
  useEffect(() => {
    const t = setTimeout(() => setGecikmeliArama(arama), 300)
    return () => clearTimeout(t)
  }, [arama])

  const uyeler = useApi(() => uyeApi.listele(gecikmeliArama, durum), [gecikmeliArama, durum])

  const durumDegistir = async (uye, yeni) => {
    try {
      await uyeApi.durumGuncelle(uye.uyeId, yeni)
      toast.basari(`${uye.ad} ${uye.soyad}: durum "${uyeDurumEtiketi[yeni]}" yapıldı.`)
      uyeler.yenile()
    } catch (err) {
      toast.hata(hataMesaji(err))
    }
  }

  return (
    <>
      <PageHeader
        eyebrow="Yönetim"
        title="Üye Yönetimi"
        subtitle="Üyeleri arayın, durumlarını güncelleyin ve paket satışı yapın."
        action={<Button onClick={() => setYeniAcik(true)}><UserPlus className="size-4" /> Yeni Üye</Button>}
      />

      <Card>
        <div className="mb-5 flex flex-col gap-3 sm:flex-row">
          <div className="relative flex-1">
            <Search className="pointer-events-none absolute left-3.5 top-1/2 size-4 -translate-y-1/2 text-muted" />
            <input className="input pl-10" placeholder="Ad, soyad, TC, e-posta veya telefon ara…" value={arama} onChange={(e) => setArama(e.target.value)} />
          </div>
          <select className="input sm:w-48" value={durum} onChange={(e) => setDurum(e.target.value)}>
            <option value="">Tüm durumlar</option>
            <option value="Aktif">Aktif</option>
            <option value="Dondurulmus">Dondurulmuş</option>
            <option value="Pasif">Pasif</option>
          </select>
        </div>

        <Async state={uyeler} bosMesaj="Aramaya uygun üye bulunamadı.">
          {(liste) => (
            <div className="-mx-5 overflow-x-auto px-5">
              <table className="w-full min-w-[820px] text-sm">
                <thead className="text-left text-xs uppercase tracking-wider text-muted">
                  <tr>
                    <th className="pb-3 font-medium">Üye</th>
                    <th className="pb-3 font-medium">İletişim</th>
                    <th className="pb-3 font-medium">Üyelik</th>
                    <th className="pb-3 font-medium">Hesap</th>
                    <th className="pb-3 text-right font-medium">İşlem</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-white/[0.04]">
                  {liste.map((u) => (
                    <tr key={u.uyeId} className="hover:bg-white/[0.02]">
                      <td className="py-3">
                        <p className="font-semibold text-white">{u.ad} {u.soyad} <span className="ml-1 text-xs font-normal text-muted">#{u.uyeId}</span></p>
                        <p className="text-xs text-muted">TC {u.tcNo} · Kayıt {tarih(u.kayitTarihi)}</p>
                      </td>
                      <td className="py-3 text-xs text-soft">
                        {u.email}
                        <span className="block text-muted">{u.telefon || '—'}</span>
                      </td>
                      <td className="py-3">
                        {u.uyelikGecerli ? (
                          <>
                            <Badge tone={u.kalanGun <= 7 ? 'ember' : 'lime'}>{u.kalanGun} gün kaldı</Badge>
                            <p className="mt-1 text-xs text-muted">{u.paketAdi} · {tarih(u.sonBitisTarihi)}</p>
                          </>
                        ) : (
                          <Badge tone="danger">Geçerli üyelik yok</Badge>
                        )}
                      </td>
                      <td className="py-3">
                        <select
                          value={u.durum}
                          onChange={(e) => durumDegistir(u, e.target.value)}
                          className="rounded-lg border border-line bg-obsidian/70 px-2 py-1.5 text-xs text-white outline-none focus:border-lime/60"
                        >
                          <option value="Aktif">Aktif</option>
                          <option value="Dondurulmus">Dondurulmuş</option>
                          <option value="Pasif">Pasif</option>
                        </select>
                      </td>
                      <td className="py-3 text-right">
                        <Button variant="ghost" className="px-3 py-1.5 text-xs" onClick={() => setSatisUye(u)}>
                          <CreditCard className="size-3.5" /> Paket Sat
                        </Button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
              <p className="mt-4 flex items-center gap-1.5 text-xs text-muted"><Users className="size-3.5" /> {liste.length} üye listelendi</p>
            </div>
          )}
        </Async>
      </Card>

      <YeniUyeModal open={yeniAcik} onClose={() => setYeniAcik(false)} onKaydedildi={uyeler.yenile} />
      <PaketSatModal uye={satisUye} onClose={() => setSatisUye(null)} onSatildi={uyeler.yenile} />
    </>
  )
}

function YeniUyeModal({ open, onClose, onKaydedildi }) {
  const toast = useToast()
  const bos = { ad: '', soyad: '', tcNo: '', telefon: '', email: '', dogumTarihi: '', sifre: '' }
  const [form, setForm] = useState(bos)
  const [yukleniyor, setYukleniyor] = useState(false)
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const gonder = async (e) => {
    e.preventDefault()
    setYukleniyor(true)
    try {
      // Yönetici adına kayıt: dönen token kullanılmaz, oturum değişmez
      await authApi.registerUye({ ...form, dogumTarihi: form.dogumTarihi || null, telefon: form.telefon || null })
      toast.basari(`${form.ad} ${form.soyad} kaydedildi.`)
      setForm(bos)
      onClose()
      onKaydedildi()
    } catch (err) {
      toast.hata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  return (
    <Modal open={open} onClose={onClose} title="Yeni Üye Kaydı">
      <form onSubmit={gonder} className="space-y-4">
        <div className="grid grid-cols-2 gap-3">
          <Field label="Ad"><input className="input" required value={form.ad} onChange={set('ad')} /></Field>
          <Field label="Soyad"><input className="input" required value={form.soyad} onChange={set('soyad')} /></Field>
        </div>
        <Field label="TC Kimlik No">
          <input className="input" required maxLength={11} pattern="[1-9][0-9]{10}" value={form.tcNo} onChange={(e) => setForm((f) => ({ ...f, tcNo: e.target.value.replace(/\D/g, '') }))} />
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label="Telefon"><input className="input" value={form.telefon} onChange={set('telefon')} /></Field>
          <Field label="Doğum Tarihi"><input className="input" type="date" value={form.dogumTarihi} onChange={set('dogumTarihi')} /></Field>
        </div>
        <Field label="E-posta"><input className="input" type="email" required value={form.email} onChange={set('email')} /></Field>
        <Field label="Geçici Şifre"><input className="input" required minLength={10} value={form.sifre} onChange={set('sifre')} /></Field>
        <SifreKurallari sifre={form.sifre} baglam={form} />
        <Button type="submit" loading={yukleniyor} disabled={!sifreGecerli(form.sifre, form)} className="w-full">Üyeyi Kaydet</Button>
      </form>
    </Modal>
  )
}

export function PaketSatModal({ uye, onClose, onSatildi }) {
  const toast = useToast()
  const paketler = useApi(() => paketApi.listele(), [])
  const [paketId, setPaketId] = useState('')
  const [yontem, setYontem] = useState('Kredi Karti')
  const [yukleniyor, setYukleniyor] = useState(false)

  const gonder = async (e) => {
    e.preventDefault()
    setYukleniyor(true)
    try {
      const r = await paketApi.satinAl({ uyeId: uye.uyeId, paketId: Number(paketId), odemeYontemi: yontem })
      toast.basari(`Satış tamamlandı: ${para(r.tutar)} · ${tarih(r.baslangicTarihi)} – ${tarih(r.bitisTarihi)}`)
      setPaketId('')
      onClose()
      onSatildi?.()
    } catch (err) {
      toast.hata(hataMesaji(err))
    } finally {
      setYukleniyor(false)
    }
  }

  return (
    <Modal open={!!uye} onClose={onClose} title={`Paket Sat · ${uye?.ad ?? ''} ${uye?.soyad ?? ''}`}>
      <form onSubmit={gonder} className="space-y-4">
        <Field label="Paket">
          <select className="input" required value={paketId} onChange={(e) => setPaketId(e.target.value)}>
            <option value="">Seçiniz…</option>
            {(paketler.veri || []).map((p) => (
              <option key={p.paketId} value={p.paketId}>{p.paketAdi} — {p.sureGun} gün — {para(p.ucret)}</option>
            ))}
          </select>
        </Field>
        <Field label="Ödeme Yöntemi">
          <div className="grid grid-cols-3 gap-2">
            {Object.entries(yontemEtiketi).map(([id, ad]) => (
              <button type="button" key={id} onClick={() => setYontem(id)}
                className={`rounded-xl border py-2 text-sm font-semibold transition ${yontem === id ? 'border-lime/60 bg-lime/10 text-lime' : 'border-white/[0.06] text-muted hover:text-white'}`}>
                {ad}
              </button>
            ))}
          </div>
        </Field>
        <p className="rounded-xl bg-white/[0.03] px-3 py-2.5 text-xs text-muted">
          sp_UyelikSatinAl çağrılır: UYELIK ve ODEME kayıtları tek transaction içinde oluşturulur. Süren üyelik varsa yeni paket onun bitişinden sonra başlar.
        </p>
        <Button type="submit" loading={yukleniyor} disabled={!paketId} className="w-full">Satışı Tamamla</Button>
      </form>
    </Modal>
  )
}

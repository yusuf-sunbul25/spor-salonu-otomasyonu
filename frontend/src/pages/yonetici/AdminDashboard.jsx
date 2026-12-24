import { useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  Users, Wallet, DoorOpen, Flame, TrendingUp, TrendingDown, AlarmClock, ScanLine, Trophy, RefreshCw, PieChart,
} from 'lucide-react'
import { raporApi } from '../../api/endpoints'
import { Async, Badge, Button, Card, CardHeader, PageHeader, ProgressBar, Spinner, ErrorBox, useApi } from '../../components/ui'
import GelirGrafigi from '../../components/GelirGrafigi'
import { AYLAR_UZUN, kisaSaat, para, tarih } from '../../utils/format'

function KpiKart({ icon: Icon, etiket, deger, alt, vurgu = false, gecikme = 0 }) {
  return (
    <div
      className={`glass group relative animate-fade-up overflow-hidden p-5 transition hover:-translate-y-0.5 ${vurgu ? 'border-lime/25' : ''}`}
      style={{ animationDelay: `${gecikme}ms` }}
    >
      {vurgu && <div className="pointer-events-none absolute -right-10 -top-10 size-32 rounded-full bg-lime/15 blur-2xl" />}
      <div className="relative flex items-start justify-between">
        <p className="text-xs font-medium uppercase tracking-wider text-muted">{etiket}</p>
        <span className={`grid size-9 place-items-center rounded-xl ${vurgu ? 'bg-lime text-obsidian' : 'bg-white/[0.05] text-lime'}`}>
          <Icon className="size-[18px]" />
        </span>
      </div>
      <p className="relative mt-3 truncate font-display text-3xl font-bold text-white">{deger}</p>
      <div className="relative mt-1.5 text-xs text-muted">{alt}</div>
    </div>
  )
}

export default function AdminDashboard() {
  const ozet = useApi(() => raporApi.ozet(), [])
  const gelir = useApi(() => raporApi.aylikGelir(), [])
  const doluluk = useApi(() => raporApi.enDoluDersler(), [])

  const bugun = new Date()
  const [seciliAy, setSeciliAy] = useState({ yil: bugun.getFullYear(), ay: bugun.getMonth() + 1 })

  const paketDagilimi = useMemo(
    () => (gelir.veri?.paketDagilimi || []).filter((p) => p.yil === seciliAy.yil && p.ay === seciliAy.ay),
    [gelir.veri, seciliAy],
  )

  const yenile = () => {
    ozet.yenile()
    gelir.yenile()
    doluluk.yenile()
  }

  const o = ozet.veri
  const degisim = o && o.gecenAyGelir > 0 ? ((o.buAyGelir - o.gecenAyGelir) / o.gecenAyGelir) * 100 : null

  return (
    <>
      <PageHeader
        eyebrow="Yönetici Paneli"
        title="Genel Bakış"
        subtitle={bugun.toLocaleDateString('tr-TR', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })}
        action={
          <div className="flex gap-2">
            <Button variant="ghost" onClick={yenile}>
              <RefreshCw className="size-4" /> Yenile
            </Button>
            <Link to="/turnike">
              <Button>
                <ScanLine className="size-4" /> Turnike
              </Button>
            </Link>
          </div>
        }
      />

      {/* KPI kartları */}
      {ozet.hata ? (
        <ErrorBox mesaj={ozet.hata} onRetry={ozet.yenile} />
      ) : !o ? (
        <Spinner />
      ) : (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
          <KpiKart icon={Users} etiket="Aktif Üye" deger={o.aktifUyeSayisi} alt={`Toplam ${o.toplamUyeSayisi} kayıtlı üye`} vurgu />
          <KpiKart
            icon={Wallet}
            etiket="Bu Ayki Gelir"
            deger={para(o.buAyGelir)}
            gecikme={60}
            alt={
              degisim === null ? (
                'Geçen ay veri yok'
              ) : (
                <span className={`inline-flex items-center gap-1 ${degisim >= 0 ? 'text-ok' : 'text-danger'}`}>
                  {degisim >= 0 ? <TrendingUp className="size-3.5" /> : <TrendingDown className="size-3.5" />}
                  %{Math.abs(degisim).toFixed(1)} <span className="text-muted">geçen aya göre</span>
                </span>
              )
            }
          />
          <KpiKart icon={DoorOpen} etiket="Bugünkü Giriş" deger={o.bugunkuGirisSayisi} gecikme={120} alt={`${o.suAnSalondaki} kişi şu an salonda`} />
          <KpiKart
            icon={Flame}
            etiket="En Popüler Ders"
            deger={o.enPopulerDers?.dersAdi || '—'}
            gecikme={180}
            alt={o.enPopulerDers ? `${o.enPopulerDers.toplamKayit} kayıt · %${o.enPopulerDers.dolulukOrani} doluluk` : ''}
          />
        </div>
      )}

      {/* Gelir grafiği + paket dağılımı */}
      <div className="mt-6 grid gap-6 xl:grid-cols-3">
        <Card className="xl:col-span-2">
          <CardHeader icon={TrendingUp} title="Aylık Gelir" subtitle="sp_AylikGelirRaporu · son 12 ay · bir aya tıklayıp paket dağılımını görün" />
          <Async state={gelir}>{(v) => <GelirGrafigi ozet={v.ozet} seciliAy={seciliAy} onAySec={setSeciliAy} />}</Async>
        </Card>

        <Card>
          <CardHeader icon={PieChart} title="Paket Dağılımı" subtitle={`${AYLAR_UZUN[seciliAy.ay - 1]} ${seciliAy.yil}`} />
          {gelir.yukleniyor && !gelir.veri ? (
            <Spinner />
          ) : paketDagilimi.length === 0 ? (
            <p className="py-10 text-center text-sm text-muted">Bu ay için tamamlanmış ödeme yok.</p>
          ) : (
            <ul className="space-y-4">
              {paketDagilimi.map((p) => (
                <li key={p.paketId}>
                  <div className="mb-1.5 flex items-baseline justify-between gap-2 text-sm">
                    <span className="truncate text-white">{p.paketAdi}</span>
                    <span className="shrink-0 tabular-nums text-soft">
                      {para(p.toplamTutar)} <span className="text-xs text-muted">· %{p.gelirPayi}</span>
                    </span>
                  </div>
                  <ProgressBar value={p.gelirPayi} />
                  <p className="mt-1 text-xs text-muted">{p.odemeAdedi} satış × {para(p.toplamTutar / p.odemeAdedi)} = bu ayki toplam gelir</p>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>

      {/* En dolu dersler + süresi yaklaşanlar */}
      <div className="mt-6 grid gap-6 xl:grid-cols-3">
        <Card className="xl:col-span-2">
          <CardHeader icon={Trophy} title="En Dolu Dersler" subtitle="vw_EnDoluDersler · seans bazında doluluk oranı" />
          <Async state={doluluk} bosMesaj="Programda ders yok.">
            {(liste) => (
              <div className="-mx-5 overflow-x-auto px-5">
                <table className="w-full min-w-[560px] text-sm">
                  <thead className="text-left text-xs uppercase tracking-wider text-muted">
                    <tr>
                      <th className="pb-3 font-medium">#</th>
                      <th className="pb-3 font-medium">Ders</th>
                      <th className="pb-3 font-medium">Zaman</th>
                      <th className="w-[34%] pb-3 font-medium">Doluluk</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-white/[0.04]">
                    {liste.map((d) => (
                      <tr key={d.programId} className="transition hover:bg-white/[0.02]">
                        <td className="py-3 pr-3 font-display font-bold text-muted">{d.dolulukSirasi}</td>
                        <td className="py-3 pr-3">
                          <p className="font-semibold text-white">{d.dersAdi}</p>
                          <p className="text-xs text-muted">{d.antrenorAdi} · {d.salonBolumu}</p>
                        </td>
                        <td className="py-3 pr-3 text-soft">
                          {d.gunAdi}
                          <span className="block text-xs text-muted">{kisaSaat(d.baslangicSaati)}–{kisaSaat(d.bitisSaati)}</span>
                        </td>
                        <td className="py-3">
                          <div className="flex items-center gap-3">
                            <ProgressBar value={d.dolulukOrani} />
                            <span className="w-24 shrink-0 text-right text-xs tabular-nums text-soft">
                              {d.kayitliUyeSayisi}/{d.kontenjan} · %{Math.round(d.dolulukOrani)}
                            </span>
                          </div>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </Async>
        </Card>

        <Card>
          <CardHeader icon={AlarmClock} title="Süresi Yaklaşanlar" subtitle="7 gün içinde bitecek üyelikler" />
          {!o ? (
            <Spinner />
          ) : o.suresiYaklasanlar.length === 0 ? (
            <p className="py-10 text-center text-sm text-muted">Yakında bitecek üyelik yok.</p>
          ) : (
            <ul className="space-y-2">
              {o.suresiYaklasanlar.map((u) => (
                <li key={u.uyeId} className="flex items-center justify-between gap-3 rounded-xl bg-white/[0.03] px-3 py-2.5">
                  <div className="min-w-0">
                    <p className="truncate text-sm font-semibold text-white">{u.ad} {u.soyad}</p>
                    <p className="truncate text-xs text-muted">{u.paketAdi} · {tarih(u.bitisTarihi)}</p>
                  </div>
                  <Badge tone={u.kalanGun <= 3 ? 'ember' : 'lime'}>
                    <AlarmClock className="size-3" /> {u.kalanGun} gün
                  </Badge>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>
    </>
  )
}

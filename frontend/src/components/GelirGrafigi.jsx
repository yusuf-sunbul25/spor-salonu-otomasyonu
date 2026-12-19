import { useMemo, useState } from 'react'
import { Bar, BarChart, CartesianGrid, Cell, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts'
import { BarChart3, Table2 } from 'lucide-react'
import { AYLAR, AYLAR_UZUN, para, paraKisa } from '../utils/format'

/** Son 12 ayı (veri olmayan aylar 0) sp_AylikGelirRaporu özetinden üretir. */
function son12Ay(ozet) {
  const harita = new Map(ozet.map((o) => [`${o.yil}-${o.ay}`, o]))
  const bugun = new Date()
  return Array.from({ length: 12 }, (_, i) => {
    const d = new Date(bugun.getFullYear(), bugun.getMonth() - 11 + i, 1)
    const yil = d.getFullYear()
    const ay = d.getMonth() + 1
    const o = harita.get(`${yil}-${ay}`)
    return {
      anahtar: `${yil}-${ay}`,
      yil,
      ay,
      etiket: AYLAR[ay - 1],
      gelir: Number(o?.toplamGelir || 0),
      adet: o?.odemeAdedi || 0,
      iade: Number(o?.iadeTutari || 0),
    }
  })
}

function IpucuKutusu({ active, payload }) {
  if (!active || !payload?.length) return null
  const d = payload[0].payload
  return (
    <div className="rounded-xl border border-white/10 bg-obsidian/95 px-3.5 py-2.5 text-xs shadow-xl backdrop-blur">
      <p className="mb-1 font-semibold text-white">
        {AYLAR_UZUN[d.ay - 1]} {d.yil}
      </p>
      <p className="text-soft">
        Gelir: <span className="font-semibold text-white">{para(d.gelir)}</span>
      </p>
      <p className="text-muted">{d.adet} ödeme{d.iade > 0 ? ` · ${para(d.iade)} iade` : ''}</p>
    </div>
  )
}

export default function GelirGrafigi({ ozet, seciliAy, onAySec }) {
  const [gorunum, setGorunum] = useState('grafik')
  const veri = useMemo(() => son12Ay(ozet), [ozet])

  return (
    <div>
      <div className="mb-3 flex justify-end">
        <div className="flex rounded-lg border border-white/[0.06] bg-obsidian/50 p-0.5 text-xs">
          {[
            ['grafik', BarChart3, 'Grafik'],
            ['tablo', Table2, 'Tablo'],
          ].map(([id, Icon, ad]) => (
            <button
              key={id}
              onClick={() => setGorunum(id)}
              className={`flex items-center gap-1.5 rounded-md px-2.5 py-1 font-medium transition ${
                gorunum === id ? 'bg-white/10 text-white' : 'text-muted hover:text-white'
              }`}
            >
              <Icon className="size-3.5" /> {ad}
            </button>
          ))}
        </div>
      </div>

      {gorunum === 'grafik' ? (
        <div className="h-72">
          <ResponsiveContainer width="100%" height="100%">
            <BarChart data={veri} margin={{ top: 8, right: 4, left: -8, bottom: 0 }}>
              <CartesianGrid vertical={false} stroke="#232D3A" strokeDasharray="0" />
              <XAxis dataKey="etiket" tickLine={false} axisLine={false} tick={{ fill: '#8B98A9', fontSize: 12 }} />
              <YAxis tickLine={false} axisLine={false} tick={{ fill: '#8B98A9', fontSize: 12 }} tickFormatter={paraKisa} width={56} />
              <Tooltip content={<IpucuKutusu />} cursor={{ fill: 'rgb(255 255 255 / 0.04)' }} />
              <Bar
                dataKey="gelir"
                maxBarSize={24}
                radius={[4, 4, 0, 0]}
                onClick={(d) => onAySec?.({ yil: d.yil, ay: d.ay })}
                className="cursor-pointer"
              >
                {veri.map((d) => (
                  <Cell
                    key={d.anahtar}
                    fill={seciliAy && seciliAy.yil === d.yil && seciliAy.ay === d.ay ? '#A3E635' : '#84CC16'}
                    fillOpacity={seciliAy && !(seciliAy.yil === d.yil && seciliAy.ay === d.ay) ? 0.45 : 1}
                  />
                ))}
              </Bar>
            </BarChart>
          </ResponsiveContainer>
        </div>
      ) : (
        <div className="max-h-72 overflow-y-auto">
          <table className="w-full text-sm">
            <thead className="sticky top-0 bg-panel text-left text-xs uppercase tracking-wider text-muted">
              <tr>
                <th className="py-2 font-medium">Ay</th>
                <th className="py-2 text-right font-medium">Ödeme</th>
                <th className="py-2 text-right font-medium">İade</th>
                <th className="py-2 text-right font-medium">Gelir</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-white/[0.04]">
              {[...veri].reverse().map((d) => (
                <tr key={d.anahtar} className="cursor-pointer hover:bg-white/[0.02]" onClick={() => onAySec?.({ yil: d.yil, ay: d.ay })}>
                  <td className="py-2 text-white">{AYLAR_UZUN[d.ay - 1]} {d.yil}</td>
                  <td className="py-2 text-right tabular-nums">{d.adet}</td>
                  <td className="py-2 text-right tabular-nums text-muted">{d.iade ? para(d.iade) : '—'}</td>
                  <td className="py-2 text-right font-semibold tabular-nums text-white">{para(d.gelir)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}

import { Check, X, ShieldCheck } from 'lucide-react'
import { sifreKurallari } from '../utils/sifrePolitikasi'

// Şifre alanının altında kuralların anlık durumunu gösterir.
// Kişisel bilgi kuralları (TC, doğum tarihi...) ilgili alan doldurulunca listeye eklenir.
export default function SifreKurallari({ sifre, baglam }) {
  const kurallar = sifreKurallari(sifre, baglam).filter((k) => k.uygulanabilir)
  const gecen = kurallar.filter((k) => k.gecti).length
  const hepsi = gecen === kurallar.length

  return (
    <div className="rounded-xl border border-white/[0.06] bg-white/[0.02] p-3" aria-live="polite">
      <div className="mb-2 flex items-center justify-between text-xs">
        <span className="flex items-center gap-1.5 font-medium text-white">
          <ShieldCheck className={`size-3.5 ${hepsi ? 'text-lime' : 'text-muted'}`} /> Şifre güvenlik kuralları
        </span>
        <span className={hepsi ? 'text-lime' : 'text-muted'}>{gecen}/{kurallar.length}</span>
      </div>
      <ul className="grid gap-1 text-xs sm:grid-cols-2">
        {kurallar.map((k) => (
          <li key={k.metin} className={`flex items-start gap-1.5 ${k.gecti ? 'text-lime' : sifre ? 'text-danger' : 'text-muted'}`}>
            {k.gecti ? <Check className="mt-px size-3.5 shrink-0" /> : <X className="mt-px size-3.5 shrink-0" />}
            <span>{k.metin}</span>
          </li>
        ))}
      </ul>
      <p className="mt-2 text-[11px] leading-relaxed text-muted">
        Şifreniz düz metin olarak saklanmaz; BCrypt (cost 12) ile tuzlanıp tek yönlü hash’lenir.
      </p>
    </div>
  )
}

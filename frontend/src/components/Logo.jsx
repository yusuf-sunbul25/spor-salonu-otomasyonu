import { Dumbbell } from 'lucide-react'

export default function Logo({ className = '' }) {
  return (
    <div className={`flex items-center gap-2.5 ${className}`}>
      <span className="grid size-9 place-items-center rounded-xl bg-lime text-obsidian shadow-[0_0_24px_-4px_rgb(163_230_53/0.6)]">
        <Dumbbell className="size-5" strokeWidth={2.5} />
      </span>
      <span className="font-display text-lg font-bold tracking-tight text-white">
        IRON<span className="text-lime">PULSE</span>
      </span>
    </div>
  )
}

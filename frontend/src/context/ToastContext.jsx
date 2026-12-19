import { createContext, useCallback, useContext, useState } from 'react'
import { CheckCircle2, AlertTriangle, X } from 'lucide-react'

const ToastContext = createContext(null)

export function ToastProvider({ children }) {
  const [liste, setListe] = useState([])

  const kapat = useCallback((id) => setListe((l) => l.filter((t) => t.id !== id)), [])

  const goster = useCallback(
    (mesaj, tur = 'basari') => {
      const id = crypto.randomUUID()
      setListe((l) => [...l, { id, mesaj, tur }])
      setTimeout(() => kapat(id), 4500)
    },
    [kapat],
  )

  const api = { basari: (m) => goster(m, 'basari'), hata: (m) => goster(m, 'hata') }

  return (
    <ToastContext.Provider value={api}>
      {children}
      <div className="pointer-events-none fixed inset-x-0 bottom-4 z-[100] flex flex-col items-center gap-2 px-4 sm:inset-x-auto sm:right-4 sm:items-end">
        {liste.map((t) => (
          <div
            key={t.id}
            role="status"
            className={`glass pointer-events-auto flex w-full max-w-sm animate-fade-up items-start gap-3 px-4 py-3 text-sm ${
              t.tur === 'hata' ? 'border-danger/40' : 'border-lime/30'
            }`}
          >
            {t.tur === 'hata' ? (
              <AlertTriangle className="mt-0.5 size-4 shrink-0 text-danger" />
            ) : (
              <CheckCircle2 className="mt-0.5 size-4 shrink-0 text-lime" />
            )}
            <p className="flex-1 text-white">{t.mesaj}</p>
            <button onClick={() => kapat(t.id)} className="text-muted hover:text-white" aria-label="Kapat">
              <X className="size-4" />
            </button>
          </div>
        ))}
      </div>
    </ToastContext.Provider>
  )
}

export const useToast = () => useContext(ToastContext)

'use client'
import Link from 'next/link'
export default function Erro({ reset }: { error: Error; reset: () => void }) {
  return <div className="mx-auto grid max-w-[440px] justify-items-center gap-4 py-24 text-center"><h1 className="text-[26px] font-semibold">Esta tela não abriu</h1><p className="text-[14px] text-tinta2">Nada foi perdido: o que já estava salvo continua no banco.</p><div className="flex gap-2"><button className="bt cheio" onClick={reset}>Tentar de novo</button><Link href="/dashboard" className="bt">Ir para o início</Link></div></div>
}

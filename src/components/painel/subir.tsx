'use client'
import { useEffect, useRef, useState } from 'react'
import { usePathname } from 'next/navigation'
const VOLTA = 2 * Math.PI * 27
/** Voltar ao topo dentro do painel, com o mesmo anel do site: enche conforme a tela rola. */
export default function Subir() {
  const [p, setP] = useState(0), alvo = useRef<HTMLElement | null>(null), path = usePathname()
  useEffect(() => {
    const m = (alvo.current = document.getElementById('conteudo')); if (!m) return
    m.scrollTop = 0
    const f = () => { const resto = m.scrollHeight - m.clientHeight; setP(resto > 240 && m.scrollTop > 160 ? Math.min(1, m.scrollTop / resto) : 0) }
    m.addEventListener('scroll', f, { passive: true }); f(); return () => m.removeEventListener('scroll', f)
  }, [path])
  const g = p * 2 * Math.PI
  return <button type="button" aria-label="Voltar ao topo" tabIndex={p ? 0 : -1} className={`subir no-print ${p ? 've' : ''} ${p > 0.985 ? 'fim' : ''}`} onClick={() => alvo.current?.scrollTo({ top: 0, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' })}>
    <svg className="anel" viewBox="0 0 58 58" aria-hidden><circle className="trilha" cx="29" cy="29" r="27" /><circle className="cheio" cx="29" cy="29" r="27" strokeDasharray={VOLTA} strokeDashoffset={VOLTA * (1 - p)} />{p < 0.985 && <circle className="ponta" cx={29 + 27 * Math.cos(g)} cy={29 + 27 * Math.sin(g)} r="3.6" />}</svg>
    <span className="vao"><svg className="seta" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden><path d="M12 20V4.5M5 11.5l7-7 7 7" /></svg></span>
  </button>
}

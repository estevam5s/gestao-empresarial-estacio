'use client'
import { useEffect, useRef } from 'react'
import { usePathname } from 'next/navigation'

/** Entradas ao rolar, cursor de anel e inclinação das fotos. Sem JavaScript ou com movimento reduzido, tudo aparece parado. */
export default function Efeitos() {
  const path = usePathname(), anel = useRef<HTMLDivElement>(null), ponto = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return
    let limpa = () => {}, vivo = true
    const tocar = async () => {
      const [{ gsap }, { ScrollTrigger }] = await Promise.all([import('gsap'), import('gsap/ScrollTrigger')]); if (!vivo) return
      gsap.registerPlugin(ScrollTrigger)
      const c = gsap.context(() => {
        gsap.utils.toArray<HTMLElement>('[data-linhas]').forEach((h) => gsap.from(h.querySelectorAll('.lin > span'), { yPercent: 112, rotate: 2, duration: 0.95, ease: 'power4.out', stagger: 0.1, scrollTrigger: { trigger: h, start: 'top 88%' } }))
        ScrollTrigger.batch('[data-sobe]', { start: 'top 90%', once: true, onEnter: (l) => gsap.fromTo(l, { y: 42, opacity: 0 }, { y: 0, opacity: 1, duration: 0.8, ease: 'power3.out', stagger: 0.09, clearProps: 'transform,opacity' }) })
        gsap.utils.toArray<HTMLElement>('[data-zoom] img').forEach((i) => gsap.fromTo(i, { scale: 1.18, yPercent: -5 }, { scale: 1.04, yPercent: 5, ease: 'none', scrollTrigger: { trigger: i.parentElement!, scrub: true, start: 'top bottom', end: 'bottom top' } }))
        gsap.utils.toArray<HTMLElement>('[data-inclina]').forEach((i) => gsap.from(i, { rotateY: -34, rotateX: 10, y: 70, opacity: 0, duration: 1.2, ease: 'power3.out', scrollTrigger: { trigger: i, start: 'top 82%' } }))
        gsap.utils.toArray<HTMLElement>('[data-barra]').forEach((i) => gsap.from(i, { width: 0, duration: 1.3, ease: 'power3.out', scrollTrigger: { trigger: i, start: 'top 92%' } }))
        gsap.utils.toArray<SVGPathElement>('[data-risca] path').forEach((p) => { const n = p.getTotalLength(); gsap.fromTo(p, { strokeDasharray: n, strokeDashoffset: n }, { strokeDashoffset: 0, duration: 1.4, ease: 'power2.inOut', scrollTrigger: { trigger: p, start: 'top 90%' } }) })
      })
      limpa = () => c.revert()
    }
    if (document.documentElement.classList.contains('sem-abertura')) tocar(); else addEventListener('app:preloader-done', tocar, { once: true })
    return () => { vivo = false; removeEventListener('app:preloader-done', tocar); limpa() }
  }, [path])
  useEffect(() => {
    if (!matchMedia('(hover: hover) and (pointer: fine)').matches || matchMedia('(prefers-reduced-motion: reduce)').matches) return
    let x = -80, y = -80, ax = x, ay = y, raf = 0
    const passo = () => { ax += (x - ax) * 0.17; ay += (y - ay) * 0.17; if (anel.current) anel.current.style.transform = `translate(${ax}px,${ay}px)`; if (ponto.current) ponto.current.style.transform = `translate(${x}px,${y}px)`; raf = Math.abs(x - ax) + Math.abs(y - ay) > 0.2 ? requestAnimationFrame(passo) : 0 }
    const m = (e: PointerEvent) => { x = e.clientX; y = e.clientY; anel.current?.classList.toggle('sobre', !!(e.target as HTMLElement).closest?.('a,button,summary')); document.body.classList.add('tem-cursor'); if (!raf) raf = requestAnimationFrame(passo) }
    addEventListener('pointermove', m, { passive: true }); return () => { removeEventListener('pointermove', m); cancelAnimationFrame(raf); document.body.classList.remove('tem-cursor') }
  }, [])
  return <><div ref={anel} className="cur anel-c" aria-hidden /><div ref={ponto} className="cur ponto-c" aria-hidden /></>
}

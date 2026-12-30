'use client'
import { useEffect, useRef } from 'react'
import { PRATELEIRA } from '@/components/marca'
import { SITE } from '@/lib/site'

const CSS = `#ab{position:fixed;inset:0;z-index:2147483000;display:block}#ab svg.f{position:absolute;inset:0;width:100%;height:100%}#ab .m{position:absolute;left:50%;top:50%;translate:-50% -50%;display:flex;align-items:center;gap:22px;color:#f4f7f2;font:700 clamp(24px,4.2vw,50px)/1 'Space Grotesk Variable',system-ui,sans-serif;letter-spacing:-.045em;white-space:nowrap}#ab .m svg{width:clamp(74px,9vw,124px);flex:none;overflow:visible}#ab .n{overflow:hidden;display:flex;padding:.12em 0}#ab .n span{display:block;opacity:0}#ab .t{position:absolute;left:50%;top:calc(50% + clamp(60px,8vw,104px));translate:-50% 0;margin:0;color:#a5adb6;font:500 15px/1.4 'Figtree Variable',system-ui,sans-serif;opacity:0;white-space:nowrap}#ab .tr{fill:none;stroke:#f4f7f2;stroke-width:7;stroke-linejoin:round}#ab .ch{fill:#f4f7f2;opacity:0}#ab .cx{fill:#cef12b;opacity:0}.sem-abertura #ab{display:none}html:not(.sem-abertura):has(#ab){overflow:hidden}`

/** A prateleira se monta e abre a página por um círculo que nasce na caixa. Toca uma vez por aba; ?abertura repete. */
export default function Abertura() {
  const ref = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const el = ref.current, raiz = document.documentElement, pronto = () => { raiz.classList.add('sem-abertura'); (window as any).aberturaPronta = true; dispatchEvent(new Event('app:preloader-done')) }
    if (!el || raiz.classList.contains('sem-abertura')) return pronto()
    let vivo = true, mata = () => {}
    ;(async () => {
      const { gsap } = await import('gsap'); if (!vivo) return
      const q = gsap.utils.selector(el), tr = q('.tr')[0] as unknown as SVGPathElement, len = tr.getTotalLength(), logo = q('.m svg')[0] as unknown as SVGSVGElement, nome = q('.n')[0] as HTMLElement, meio = (nome.offsetWidth + 22) / 2, buraco = q('circle')[0]
      const fontes = Promise.race([document.fonts.ready, new Promise((r) => setTimeout(r, 1200))])
      gsap.set(tr, { strokeDasharray: len, strokeDashoffset: len })
      const tl = gsap.timeline({ onComplete: () => { try { sessionStorage.setItem('abertura', '1') } catch {} pronto() } })
      tl.fromTo(logo, { x: meio, scale: 1.5 }, { x: meio, scale: 1.5, duration: 0 })
        .fromTo(q('.cx'), { scale: 0, opacity: 1, svgOrigin: '200 200' }, { scale: 1, opacity: 1, svgOrigin: '200 200', duration: 0.45, ease: 'back.out(2.4)' }, 0.1)
        .to(tr, { strokeDashoffset: 0, duration: 1.05, ease: 'power2.inOut' }, 0.35)
        .to(q('.ch'), { opacity: 1, duration: 0.28 }, 1.25)
        .to(logo, { x: 0, scale: 1, duration: 0.65, ease: 'power3.inOut' }, 1.45)
        .fromTo(q('.n span'), { yPercent: 110, opacity: 0 }, { yPercent: 0, opacity: 1, duration: 0.5, ease: 'power3.out', stagger: 0.022 }, 1.75)
        .to(q('.t'), { opacity: 1, duration: 0.35 }, 2.15)
        .add(() => { tl.pause(); void fontes.then(() => { if (vivo) tl.resume() }) }, 2.45)
        .add(() => { const c = q('.cx')[0].getBoundingClientRect(), x = c.left + c.width / 2, y = c.top + c.height / 2; gsap.set(buraco, { attr: { cx: x, cy: y } }); gsap.to(buraco, { attr: { r: Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y)) + 20 }, duration: 0.85, ease: 'power3.in' }) }, 2.6)
        .to([q('.m'), q('.t')], { opacity: 0, duration: 0.3 }, 2.72)
        .to({}, { duration: 0.05 }, 3.45)
      mata = () => tl.kill()
    })().catch(pronto)
    const teto = setTimeout(pronto, 7000)
    return () => { vivo = false; mata(); clearTimeout(teto) }
  }, [])
  return <><style dangerouslySetInnerHTML={{ __html: CSS }} /><div id="ab" ref={ref} aria-hidden><svg className="f"><defs><mask id="iris"><rect width="100%" height="100%" fill="#fff" /><circle r="0" fill="#000" /></mask></defs><rect width="100%" height="100%" fill="#05080c" mask="url(#iris)" /></svg><div className="m"><svg viewBox="0 0 256 256"><path className="ch" d={PRATELEIRA} /><path className="tr" d={PRATELEIRA} /><rect className="cx" x="172" y="172" width="56" height="56" rx="12" /></svg><div className="n">{[...SITE.nome].map((l, i) => <span key={i}>{l === ' ' ? '\u00a0' : l}</span>)}</div></div><p className="t">Saiba o que tem antes de faltar.</p></div></>
}

/** Um E feito de três prateleiras; na de baixo, a caixa que falta. Desenho único em public/brand/logo.svg. */
export const PRATELEIRA = 'M28 40a12 12 0 0 1 12-12h176a12 12 0 0 1 12 12v32a12 12 0 0 1-12 12H84v16h84a12 12 0 0 1 12 12v32a12 12 0 0 1-12 12H84v16h56a12 12 0 0 1 12 12v32a12 12 0 0 1-12 12H40a12 12 0 0 1-12-12Z'
export function Simbolo({ size = 32, cor = 'currentColor', caixa, className }: { size?: number; cor?: string; caixa?: string; className?: string }) {
  return <svg width={size} height={size} viewBox="0 0 256 256" className={className} aria-hidden><path d={PRATELEIRA} fill={cor} /><rect className="caixa" x="172" y="172" width="56" height="56" rx="12" fill={caixa || cor} /></svg>
}
export function Selo({ size = 38, fundo = 'var(--btn)', cor = 'var(--btn-t)', caixa }: { size?: number; fundo?: string; cor?: string; caixa?: string }) {
  return <span className="selo grid shrink-0 place-items-center" style={{ width: size, height: size, background: fundo, borderRadius: size * 0.27 }}><Simbolo size={size * 0.7} cor={cor} caixa={caixa} /></span>
}

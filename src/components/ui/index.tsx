'use client'
import { createContext, useCallback, useContext, useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react'
import { Check, TriangleAlert, X } from 'lucide-react'
import { motivo } from '@/lib/formato'

/* Avisos que sobem no rodapé e somem sozinhos. */
type Recado = { id: number; t: string; ok: boolean }
const CtxAviso = createContext<(t: string, ok?: boolean) => void>(() => {})
export const useAviso = () => useContext(CtxAviso)
export function Avisos({ children }: { children: ReactNode }) {
  const [l, setL] = useState<Recado[]>([])
  const avisar = useCallback((t: string, ok = true) => { const id = Date.now() + Math.random(); setL((x) => [...x.slice(-2), { id, t, ok }]); setTimeout(() => setL((x) => x.filter((a) => a.id !== id)), ok ? 4000 : 7000) }, [])
  return <CtxAviso.Provider value={avisar}>{children}<div className="avisos" role="status" aria-live="polite">{l.map((a) => <p key={a.id}>{a.ok ? <Check size={16} aria-hidden /> : <TriangleAlert size={16} aria-hidden />}{a.t}</p>)}</div></CtxAviso.Provider>
}

/** Lê dados e guarda o resultado. `reler` atualiza sem apagar a tela. */
export function useDados<T>(ler: () => Promise<T>, deps: unknown[] = []) {
  const [d, setD] = useState<T | null>(null), [erro, setErro] = useState(''), [lendo, setLendo] = useState(true), vez = useRef(0)
  const reler = useCallback(async () => {
    const eu = ++vez.current; setLendo(true)
    try { const r = await ler(); if (eu === vez.current) { setD(r); setErro('') } } catch (e) { if (eu === vez.current) setErro(motivo(e, 'Não consegui ler os dados. Tente de novo.')) } finally { if (eu === vez.current) setLendo(false) }
  }, deps) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { reler() }, [reler])
  return { d, erro, lendo, reler, setD }
}

/** Grava no banco com trava contra clique duplo, recado de sucesso e motivo do erro. */
export function useGravar() {
  const [ocupado, setO] = useState(false), [erro, setErro] = useState(''), trava = useRef(false), avisar = useAviso()
  const gravar = async (faz: () => PromiseLike<any>, ok?: string) => {
    if (trava.current) return false
    trava.current = true; setO(true); setErro('')
    try { const r = await faz(); if (r?.error) throw r.error; if (ok) avisar(ok); return true } catch (e) { const m = motivo(e); setErro(m); avisar(m, false); return false } finally { trava.current = false; setO(false) }
  }
  return { gravar, ocupado, erro, setErro }
}

export function Topo({ titulo, texto, children }: { titulo: string; texto?: ReactNode; children?: ReactNode }) {
  return <header className="mb-5 flex flex-wrap items-end justify-between gap-x-6 gap-y-4"><div className="min-w-0"><h1 className="text-[27px] font-semibold leading-tight sm:text-[32px]">{titulo}</h1>{texto && <p className="mt-1 max-w-[62ch] text-[14px] text-tinta2">{texto}</p>}</div>{children && <div className="flex flex-wrap gap-2">{children}</div>}</header>
}
export function Campo({ rotulo, dica, children, className = '' }: { rotulo: ReactNode; dica?: ReactNode; children: ReactNode; className?: string }) {
  return <label className={`cp ${className}`}><span>{rotulo}</span>{children}{dica && <small className="text-tinta3">{dica}</small>}</label>
}
export const Marca = ({ tom = '', children }: { tom?: '' | 'bom' | 'ruim' | 'medio'; children: ReactNode }) => <span className={`mk ${tom}`}>{children}</span>
export function Vazio({ titulo, children }: { titulo: string; children?: ReactNode }) {
  return <div className="grid justify-items-center gap-3 px-4 py-12 text-center"><p className="text-[15px] font-medium">{titulo}</p>{children && <div className="max-w-[46ch] text-[13.5px] text-tinta2">{children}</div>}</div>
}
export const Lendo = ({ linhas = 5 }: { linhas?: number }) => <div className="grid gap-3" role="status" aria-label="Lendo">{Array.from({ length: linhas }, (_, i) => <span key={i} className="skeleton block h-11 rounded-[14px]" />)}</div>
export const Falha = ({ texto, denovo }: { texto: string; denovo: () => void }) => <div className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-[20px] border border-linha bg-cd px-5 py-4" role="alert"><p className="erro">{texto}</p><button className="bt p" onClick={denovo}>Tentar de novo</button></div>

/** Janela com o <dialog> do navegador: prende o foco, fecha no Esc e devolve o foco para onde estava. */
export function Janela({ titulo, texto, larga, fechar, children, enviar }: { titulo: string; texto?: ReactNode; larga?: boolean; fechar: () => void; children: ReactNode; enviar?: () => void }) {
  const ref = useRef<HTMLDialogElement>(null)
  useEffect(() => { const d = ref.current; if (d && !d.open) d.showModal(); return () => d?.close() }, [])
  const miolo = <><div className="mb-5 flex items-start justify-between gap-4"><div><h2 className="text-[20px] font-semibold leading-tight">{titulo}</h2>{texto && <p className="mt-1.5 text-[13.5px] text-tinta2">{texto}</p>}</div><button type="button" onClick={fechar} aria-label="Fechar" className="grid size-9 shrink-0 place-items-center rounded-full border border-linha text-tinta2 hover:text-tinta"><X size={16} /></button></div><div className="grid gap-4">{children}</div></>
  return <dialog ref={ref} aria-label={titulo} className={`jan ${larga ? 'larga' : ''}`} onCancel={(e) => { e.preventDefault(); fechar() }} onPointerDown={(e) => e.target === ref.current && fechar()}>{enviar ? <form onSubmit={(e: FormEvent) => { e.preventDefault(); enviar() }}>{miolo}</form> : miolo}</dialog>
}
export const Pe = ({ children }: { children: ReactNode }) => <div className="mt-1 flex flex-wrap items-center justify-end gap-2 border-t border-linha pt-4">{children}</div>

/** Botão de excluir em dois toques: o primeiro pergunta, o segundo faz. */
export function Certeza({ rotulo, pergunta, aoConfirmar, disabled, className = 'mr-auto' }: { rotulo: string; pergunta: string; aoConfirmar: () => void; disabled?: boolean; className?: string }) {
  const [c, setC] = useState(false)
  useEffect(() => { if (!c) return; const t = setTimeout(() => setC(false), 5000); return () => clearTimeout(t) }, [c])
  return <button type="button" disabled={disabled} className={`bt mal ${className}`} onClick={() => (c ? aoConfirmar() : setC(true))}>{c ? pergunta : rotulo}</button>
}

/** Campo de número que aceita vírgula e não perde o que está sendo digitado. */
export function Num({ valor, mudar, ...p }: { valor: number | null; mudar: (v: number | null) => void } & Omit<React.InputHTMLAttributes<HTMLInputElement>, 'value' | 'onChange'>) {
  const [t, setT] = useState(valor === null ? '' : String(valor).replace('.', ','))
  useEffect(() => { setT((a) => { const n = a.trim() === '' ? null : Number(a.replace(',', '.')); return n === valor ? a : valor === null ? '' : String(valor).replace('.', ',') }) }, [valor])
  return <input {...p} inputMode="decimal" autoComplete="off" value={t} onFocus={(e) => e.target.select()} onChange={(e) => { const s = e.target.value.replace(/\./g, ',').replace(/[^\d,]/g, '').replace(/,(?=.*,)/g, ''); setT(s); const n = Number(s.replace(',', '.')); mudar(s === '' ? null : Number.isFinite(n) ? n : null) }} />
}
export const Abas = <T extends string>({ valor, opcoes, mudar, nome }: { valor: T; opcoes: [T, ReactNode][]; mudar: (v: T) => void; nome: string }) => <div role="group" aria-label={nome} className="flex flex-wrap gap-1.5">{opcoes.map(([k, n]) => <button key={k} type="button" className="bt p" aria-pressed={k === valor} onClick={() => mudar(k)}>{n}</button>)}</div>

/** Número em bloco, com nota embaixo. */
export function Dado({ rotulo, valor, nota, tom, className = '' }: { rotulo: string; valor: ReactNode; nota?: ReactNode; tom?: 'bom' | 'ruim' | 'medio'; className?: string }) {
  return <section className={`min-w-0 rounded-[26px] border border-linha bg-cd p-5 ${className}`}><p className="text-[13px] font-medium text-tinta2">{rotulo}</p><p className={`mt-2 font-mono text-[25px] max-sm:text-[clamp(16px,5vw,21px)] font-semibold leading-tight tracking-[-0.06em] tabular-nums ${tom === 'ruim' ? 'text-ruim' : tom === 'bom' ? 'text-bom' : tom === 'medio' ? 'text-[var(--avi)]' : ''}`}>{valor}</p>{nota && <p className="mt-1.5 text-[12.5px] text-tinta3">{nota}</p>}</section>
}

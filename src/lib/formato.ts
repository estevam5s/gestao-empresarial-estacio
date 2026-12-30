export const dinheiro = (v: unknown) => (Number(v) || 0).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' })
export const numero = (v: unknown, casas = 3) => (Number(v) || 0).toLocaleString('pt-BR', { maximumFractionDigits: casas })
export const diaHora = (d: string | Date) => new Date(d).toLocaleString('pt-BR', { day: '2-digit', month: '2-digit', year: '2-digit', hour: '2-digit', minute: '2-digit' })
/** Data local em AAAA-MM-DD, sem o pulo de dia do horário de Londres. */
export const chaveDia = (d: Date = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
export const br = (iso?: string | null) => (iso || '').slice(0, 10).split('-').reverse().join('/')
export const atras = (dias: number) => new Date(Date.now() - dias * 864e5).toISOString()
export const TIPOS: Record<string, string> = { in: 'Entrada', out: 'Saída', sale: 'Venda' }
export const UNIDADES: Record<string, string> = { unidade: 'un', kg: 'kg', g: 'g', l: 'L', ml: 'mL', pacote: 'pct', caixa: 'cx', fardo: 'fardo', duzia: 'dz' }
export const NOMES_UN: Record<string, string> = { unidade: 'Unidade', kg: 'Quilo', g: 'Grama', l: 'Litro', ml: 'Mililitro', pacote: 'Pacote', caixa: 'Caixa', fardo: 'Fardo', duzia: 'Dúzia' }
export const emDias = (v: number) => { const n = Math.floor(v); return n < 1 ? 'menos de 1 dia' : n === 1 ? '1 dia' : `${n} dias` }
export const quanto = (v: unknown, un?: string) => `${numero(v)} ${UNIDADES[un || ''] || un || ''}`.trim()
export const limpa = (t: unknown) => String(t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export function motivo(e: any, padrao = 'Não deu certo agora. Tente de novo.') {
  const t = e?.message || ''
  if (e?.code === '42501' || /row-level security/i.test(t)) return 'Sua conta não pode fazer isso.'
  if (e?.code === '23505') return 'Já existe um registro igual a este.'
  if (e?.code === '23503') return 'Este registro está em uso em outro lugar.'
  if (e?.code === '23514') return 'Um dos valores não é aceito. Confira os campos.'
  if (e?.code === 'PGRST116') return 'Nada foi salvo: sua conta não pode mudar este registro.'
  return /[áéíóúãõç ]/i.test(t) && !/fetch|JSON|undefined|column|relation/i.test(t) ? t : padrao
}
/** Uma série com todos os dias do período, inclusive os sem movimento. */
export function porDia(dias: number, itens: { quando: string; v: number }[]) {
  const m = new Map<string, number>()
  for (let i = dias - 1; i >= 0; i--) { const d = new Date(); d.setDate(d.getDate() - i); m.set(chaveDia(d), 0) }
  for (const x of itens) { const k = x.quando.length === 10 ? x.quando : chaveDia(new Date(x.quando)); if (m.has(k)) m.set(k, m.get(k)! + x.v) }
  return [...m].map(([d, v]) => ({ d, v }))
}
export async function planilha(nome: string, abas: Record<string, Record<string, unknown>[]>) {
  const X = await import('xlsx'); const wb = X.utils.book_new()
  for (const [aba, linhas] of Object.entries(abas)) X.utils.book_append_sheet(wb, X.utils.json_to_sheet(linhas), aba.slice(0, 31))
  X.writeFile(wb, `${nome}-${chaveDia()}.xlsx`)
}

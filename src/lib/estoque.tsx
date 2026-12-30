'use client'
import { createContext, useContext, useMemo, type ReactNode } from 'react'
import { supabase, todas } from './supabase'
import { useDados } from '@/components/ui'

export type Produto = { id: string; nome: string; categoria_id: string | null; preco: number; custo: number; current_stock: number; min_stock: number; max_stock: number | null; unidade: string; descricao: string | null; codigo_barras: string | null; ativo: boolean; fornecedor_id: string | null; created_at: string; categorias?: { nome: string } | null; suppliers?: { name: string; phone: string | null } | null }
export type Categoria = { id: string; nome: string }
type Ctx = { produtos: Produto[]; categorias: Categoria[]; repor: Produto[]; lendo: boolean; erro: string; reler: () => Promise<void> }
const C = createContext<Ctx | null>(null)
export const useEstoque = () => { const c = useContext(C); if (!c) throw new Error('fora do painel'); return c }

const n = (v: unknown) => Number(v) || 0
/** Produtos e categorias lidos uma vez e divididos por todas as telas, pela busca e pelo sino. */
export function Estoque({ children }: { children: ReactNode }) {
  const { d, lendo, erro, reler } = useDados(async () => {
    const [p, c] = await Promise.all([todas<any>(() => supabase.from('produtos').select('*, categorias(nome), suppliers(name, phone)').eq('ativo', true).order('nome').order('id')), supabase.from('categorias').select('id, nome').eq('ativo', true).order('nome')])
    if (c.error) throw c.error
    return { produtos: p.map((x): Produto => ({ ...x, preco: n(x.preco), custo: n(x.custo), current_stock: n(x.current_stock), min_stock: n(x.min_stock), max_stock: x.max_stock === null ? null : n(x.max_stock) })), categorias: (c.data || []) as Categoria[] }
  })
  const v = useMemo<Ctx>(() => {
    const produtos = d?.produtos ?? []
    return { produtos, categorias: d?.categorias ?? [], repor: produtos.filter(precisaRepor).sort((a, b) => a.current_stock / (a.min_stock || 1) - b.current_stock / (b.min_stock || 1)), lendo: lendo && !d, erro, reler }
  }, [d, lendo, erro, reler])
  return <C.Provider value={v}>{children}</C.Provider>
}
/** Mesma regra do MCP: acabou, ou tem mínimo definido e chegou nele. */
export const precisaRepor = (p: Produto) => p.current_stock <= 0 || (p.min_stock > 0 && p.current_stock <= p.min_stock)
export const situacao = (p: Produto): ['ruim' | 'medio' | 'bom', string] => p.current_stock <= 0 ? ['ruim', 'Acabou'] : precisaRepor(p) ? ['medio', 'Repor'] : ['bom', 'Em dia']
export const mover = (produto: string, tipo: 'in' | 'out' | 'sale', quantidade: number, nota?: string) => supabase.rpc('movimentar', { produto, tipo, quantidade, nota: nota || null })

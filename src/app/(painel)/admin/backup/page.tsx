'use client'
import { useState } from 'react'
import { FileJson, FileSpreadsheet } from 'lucide-react'
import { Falha, Lendo, Topo, useDados, useGravar } from '@/components/ui'
import { supabase, todas } from '@/lib/supabase'
import { chaveDia, numero } from '@/lib/formato'

const TABELAS: Record<string, string> = { produtos: 'Produtos', categorias: 'Categorias', movements: 'Movimentações', suppliers: 'Fornecedores', menu_items: 'Cardápio', menu_item_ingredientes: 'Ingredientes do cardápio', financial_data: 'Caixa por dia', employees: 'Funcionários', employee_bank_accounts: 'Contas bancárias', salary_configs: 'Regras de pagamento', daily_payments: 'Pagamentos', logs: 'Histórico' }
export default function Copia() {
  const { gravar, ocupado } = useGravar(), [passo, setPasso] = useState(0), [feito, setFeito] = useState(''), nomes = Object.keys(TABELAS)
  const { d, erro, lendo, reler } = useDados(async () => Object.fromEntries(await Promise.all(nomes.map(async (t) => { const { count, error } = await supabase.from(t).select('id', { count: 'exact', head: true }); if (error) throw error; return [t, count || 0] }))) as Record<string, number>)
  const baixar = (tipo: 'xlsx' | 'json') => { setFeito(''); return gravar(async () => {
    const dados: Record<string, any[]> = {}
    try { for (const [i, t] of nomes.entries()) { setPasso(i + 1); dados[t] = await todas(() => supabase.from(t).select('*').order('id'), 500) } 
      const nome = `copia-estoque-${chaveDia()}.${tipo}`
      if (tipo === 'json') { const a = Object.assign(document.createElement('a'), { href: URL.createObjectURL(new Blob([JSON.stringify({ feita_em: new Date().toISOString(), dados }, null, 1)], { type: 'application/json' })), download: nome }); a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000) }
      else { const X = await import('xlsx'), wb = X.utils.book_new(); for (const [t, l] of Object.entries(dados)) X.utils.book_append_sheet(wb, X.utils.json_to_sheet(l.map((r) => Object.fromEntries(Object.entries(r).map(([k, v]) => [k, v && typeof v === 'object' ? JSON.stringify(v).slice(0, 32000) : v])))), TABELAS[t].slice(0, 31)); X.writeFile(wb, nome) }
      setFeito(`${nome}, com ${numero(Object.values(dados).reduce((a, l) => a + l.length, 0))} registros.`)
    } finally { setPasso(0) }
  }, 'Cópia baixada.') }
  const max = d ? Math.max(1, ...Object.values(d)) : 1
  return <>
    <Topo titulo="Cópia dos dados" texto="Baixe tudo o que está no sistema para guardar em outro lugar. A cópia traz dados bancários da equipe: guarde em lugar seguro." />
    {erro && <Falha texto={erro} denovo={reler} />}
    <div className="grid items-start gap-3 lg:grid-cols-[1fr_1.5fr]">
      <section className="grid gap-3"><button disabled={ocupado} onClick={() => baixar('xlsx')} className="grid min-h-[150px] content-between rounded-[26px] bg-[var(--btn)] p-5 text-left text-[var(--btn-t)] transition-transform hover:-translate-y-0.5 disabled:opacity-60"><FileSpreadsheet size={22} aria-hidden /><span><b className="block text-[20px] font-semibold">Planilha do Excel</b><span className="text-[13.5px]">Uma aba para cada assunto. Boa para consultar.</span></span></button><button disabled={ocupado} onClick={() => baixar('json')} className="grid min-h-[150px] content-between rounded-[26px] border border-linha bg-cd p-5 text-left transition-transform hover:-translate-y-0.5 disabled:opacity-60"><FileJson size={22} aria-hidden /><span><b className="block text-[20px] font-semibold">Arquivo completo</b><span className="text-[13.5px] text-tinta2">JSON com todos os campos. Bom para restaurar.</span></span></button>
        {passo > 0 && <div className="rounded-[26px] border border-linha bg-cd p-5" role="status"><p className="text-[13.5px]">Lendo {TABELAS[nomes[passo - 1]].toLowerCase()}, {passo} de {nomes.length}</p><span className="mt-3 block h-1.5 rounded-full bg-[var(--ln)]"><i className="block h-full rounded-full bg-[var(--btn)] transition-[width]" style={{ width: `${(passo / nomes.length) * 100}%` }} /></span></div>}{feito && <p className="rounded-[26px] border border-linha bg-cd p-5 text-[13.5px]">{feito}</p>}</section>
      <section className="rounded-[26px] border border-linha bg-cd p-5"><h2 className="mb-4 text-[13px] font-medium text-tinta2">O que há guardado</h2>{!d ? lendo && <Lendo /> : <ul className="grid gap-3 text-[13.5px]">{nomes.map((t) => <li key={t} className="grid grid-cols-[minmax(110px,190px)_1fr_64px] items-center gap-3"><span>{TABELAS[t]}</span><span className="h-2 rounded-full bg-[var(--ln)]"><i className="block h-full rounded-full bg-[var(--c3)]" style={{ width: `${d[t] ? Math.max(2, (d[t] / max) * 100) : 0}%` }} /></span><span className="text-right font-mono">{numero(d[t])}</span></li>)}</ul>}</section>
    </div>
  </>
}

export const ACOES: Record<string, string> = { criou: 'Criou', alterou: 'Alterou', excluiu: 'Excluiu', entrou: 'Entrou', conta_criada: 'Conta criada', senha_trocada: 'Senha trocada', conta_excluida: 'Conta excluída', pergunta_ia: 'Usou a IA' }
export const ONDE: Record<string, string> = { produtos: 'Produtos', categorias: 'Categorias', suppliers: 'Fornecedores', menu_items: 'Cardápio', financial_data: 'Caixa do dia', employees: 'Funcionários', employee_bank_accounts: 'Contas bancárias', salary_configs: 'Regras de pagamento', admin_users: 'Usuários', usuarios: 'Usuários', role_permissions: 'Permissões', api_keys: 'Chaves de API', system_alerts: 'Alertas', sistema: 'Sistema', ia: 'IA' }
const CAMPOS: Record<string, string> = { nome: 'nome', name: 'nome', preco: 'preço', custo: 'custo', current_stock: 'estoque', min_stock: 'mínimo', ativo: 'ativo', granted: 'liberada', resolved: 'resolvido', max_stock: 'máximo', fornecedor_id: 'fornecedor', role: 'papel', is_active: 'ativa', total: 'total', amount: 'garçons', status: 'situação', preco_venda: 'preço', custo_ingredientes: 'custo', disponivel: 'servindo', phone: 'telefone', email: 'e-mail', avatar_url: 'foto', descricao: 'descrição', categoria_id: 'categoria', codigo_barras: 'código de barras' }
const v = (x: any) => (x === null || x === '' ? 'vazio' : x === true ? 'sim' : x === false ? 'não' : typeof x === 'object' ? '...' : String(x).slice(0, 60))
/** Conta bancária e foto mostram só o nome do campo, nunca o valor. */
export function detalhe(l: any): string {
  const d = l.details || {}
  if (l.action === 'alterou') return Object.entries(d).slice(0, 5).map(([k, c]: any) => (l.resource === 'employee_bank_accounts' || k === 'avatar_url' || k.endsWith('_id') ? CAMPOS[k] || k : `${CAMPOS[k] || k}: ${v(c?.antes)} para ${v(c?.depois)}`)).join('; ')
  return d.nome || d.email || ''
}
export const tomAcao = (a: string) => (a === 'excluiu' || a === 'conta_excluida' ? 'ruim' : a === 'criou' || a === 'conta_criada' ? 'bom' : a === 'alterou' || a === 'senha_trocada' ? 'medio' : '') as '' | 'bom' | 'ruim' | 'medio'

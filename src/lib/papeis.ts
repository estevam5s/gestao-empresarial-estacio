export type Papel = 'admin' | 'manager' | 'stock_controller' | 'user'
export type Permissao = 'inventory_view' | 'inventory_create' | 'inventory_edit' | 'inventory_delete' | 'financial_view' | 'reports_view' | 'users_view' | 'users_create' | 'users_edit' | 'users_delete' | 'settings_manage' | 'backup_manage'
export type Pessoa = { id: string; username: string; email: string; name: string; role: Papel; avatar_url?: string | null }
export const PAPEIS: { id: Papel; nome: string; texto: string }[] = [
  { id: 'admin', nome: 'Administrador', texto: 'Faz tudo, inclusive criar contas.' },
  { id: 'manager', nome: 'Gerente', texto: 'Estoque, cardápio, caixa, equipe e relatórios.' },
  { id: 'stock_controller', nome: 'Estoquista', texto: 'Cadastra produtos e movimenta o estoque.' },
  { id: 'user', nome: 'Consulta', texto: 'Só olha o estoque e o cardápio.' },
]
export const nomePapel = (p?: string) => PAPEIS.find((x) => x.id === p)?.nome || 'Sem papel'
/** As mesmas chaves que o banco confere em cada tabela. */
export const PERMISSOES: { grupo: string; itens: [Permissao, string, string][] }[] = [
  { grupo: 'Estoque', itens: [['inventory_view', 'Ver o estoque', 'Produtos, movimentações, fornecedores e cardápio.'], ['inventory_create', 'Cadastrar', 'Produto, categoria, fornecedor e prato novos.'], ['inventory_edit', 'Movimentar e editar', 'Entrada, venda, retirada, contagem e edição.'], ['inventory_delete', 'Excluir', 'Tirar produto, prato, fornecedor e categoria.']] },
  { grupo: 'Dinheiro', itens: [['financial_view', 'Caixa e equipe', 'Caixa do dia, funcionários, presença e pagamentos.'], ['reports_view', 'Relatórios', 'Classes de venda, giro, PDF e Excel.']] },
  { grupo: 'Pessoas', itens: [['users_view', 'Ver usuários', 'Lista de contas e histórico de todos.'], ['users_create', 'Criar contas', 'Conta nova com senha provisória.'], ['users_edit', 'Mudar contas', 'Papel, situação e permissões.'], ['users_delete', 'Excluir contas', 'Tira o acesso de vez.']] },
  { grupo: 'Sistema', itens: [['settings_manage', 'Ajustes e chaves', 'Dados do estabelecimento e chaves de API.'], ['backup_manage', 'Cópia dos dados', 'Baixar tudo em Excel ou JSON.']] },
]

import { ArrowLeftRight, BellRing, BookOpen, Bot, ChartColumn, ClipboardCheck, DatabaseBackup, HandCoins, History, KeyRound, LayoutGrid, LockKeyhole, MessagesSquare, Package, Settings2, ShieldCheck, ShoppingBasket, Truck, UserRound, Users, UtensilsCrossed, Wallet, type LucideIcon } from 'lucide-react'
import type { Permissao } from '@/lib/papeis'
export type Item = { nome: string; href: string; icone: LucideIcon; perm?: Permissao; palavras?: string }
export const MENU: { titulo: string; itens: Item[] }[] = [
  { titulo: '', itens: [{ nome: 'Início', href: '/dashboard', icone: LayoutGrid }, { nome: 'Alertas', href: '/alerts', icone: BellRing, perm: 'inventory_view', palavras: 'avisos lembrete parado' }] },
  { titulo: 'Estoque', itens: [
    { nome: 'Produtos', href: '/inventory', icone: Package, perm: 'inventory_view', palavras: 'estoque categorias código de barras' },
    { nome: 'Compras', href: '/purchases', icone: ShoppingBasket, perm: 'inventory_view', palavras: 'lista repor pedido' },
    { nome: 'Contagem', href: '/count', icone: ClipboardCheck, perm: 'inventory_edit', palavras: 'inventário contar conferir' },
    { nome: 'Movimentações', href: '/movements', icone: ArrowLeftRight, perm: 'inventory_view', palavras: 'entrada saída venda' },
    { nome: 'Fornecedores', href: '/suppliers', icone: Truck, perm: 'inventory_view' },
    { nome: 'Cardápio', href: '/menu', icone: UtensilsCrossed, perm: 'inventory_view', palavras: 'prato receita custo semana planejamento' },
  ] },
  { titulo: 'Gestão', itens: [
    { nome: 'Relatórios', href: '/reports', icone: ChartColumn, perm: 'reports_view', palavras: 'pdf excel' },
    { nome: 'Análise com IA', href: '/ai', icone: Bot, perm: 'inventory_edit' },
    { nome: 'Financeiro', href: '/financial', icone: Wallet, perm: 'financial_view', palavras: 'caixa do dia garçons meta' },
    { nome: 'Funcionários', href: '/employees', icone: HandCoins, perm: 'financial_view', palavras: 'equipe pagamento pix regras presença folga' },
    { nome: 'Histórico', href: '/logs', icone: History, perm: 'users_view', palavras: 'registro auditoria' },
  ] },
  { titulo: 'Administração', itens: [
    { nome: 'Visão do sistema', href: '/admin', icone: ShieldCheck, perm: 'settings_manage' },
    { nome: 'Usuários', href: '/admin/users', icone: Users, perm: 'users_view', palavras: 'contas senha papel' },
    { nome: 'Permissões', href: '/permissions', icone: LockKeyhole, perm: 'users_edit', palavras: 'papel acesso' },
    { nome: 'Chaves de API', href: '/admin/api', icone: KeyRound, perm: 'settings_manage', palavras: 'integração token' },
    { nome: 'Cópia dos dados', href: '/admin/backup', icone: DatabaseBackup, perm: 'backup_manage', palavras: 'backup' },
  ] },
  { titulo: 'Ajuda', itens: [
    { nome: 'Suporte', href: '/support', icone: MessagesSquare, palavras: 'conversa mensagem ajuda' },
    { nome: 'Guia de uso', href: '/doc', icone: BookOpen, palavras: 'documentação manual' },
    { nome: 'Ajustes', href: '/settings', icone: Settings2, palavras: 'configurações tema meta margem' },
  ] },
]
export const PERFIL: Item = { nome: 'Perfil', href: '/profile', icone: UserRound, palavras: 'senha foto tema' }
export const TELAS = [...MENU.flatMap((g) => g.itens), PERFIL]
/** A tela dona do endereço: a de caminho mais longo que combina. */
export const telaDe = (path: string) => TELAS.filter((i) => path === i.href || path.startsWith(`${i.href}/`)).sort((a, b) => b.href.length - a.href.length)[0]

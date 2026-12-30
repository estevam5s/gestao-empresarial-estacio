import { supabase } from '@/config/supabase'

export interface MenuItem {
  id: string
  nome: string
  descricao?: string
  categoria_id?: string
  preco_venda: number
  custo_ingredientes: number
  tempo_preparo: number
  dificuldade: 'easy' | 'medium' | 'hard'
  porcoes: number
  score_popularidade: number
  disponivel: boolean
  destaque: boolean
  calorias?: number
  proteina_g?: number
  carboidratos_g?: number
  gordura_g?: number
  tags?: string[]
  ativo: boolean
  created_at: string
  updated_at: string
  categoria?: {
    nome: string
    icone: string
  }
}

export interface MenuDiario {
  id: string
  planejamento_semanal_id: string
  menu_item_id: string
  data_planejada: string
  periodo_refeicao: 'cafe_manha' | 'almoco' | 'jantar'
  quantidade_estimada: number
  receita_estimada: number
  status: 'planejado' | 'preparando' | 'pronto' | 'cancelado'
  observacoes?: string
  created_at: string
  menu_item?: MenuItem
}

export interface PlanejamentoSemanal {
  id: string
  data_inicio: string
  data_fim: string
  status: 'rascunho' | 'planejado' | 'ativo' | 'concluido'
  observacoes?: string
  receita_estimada: number
  created_at: string
  updated_at: string
}

export interface CreateMenuItemData {
  nome: string
  descricao?: string
  categoria_id?: string
  preco_venda: number
  custo_ingredientes?: number
  tempo_preparo?: number
  dificuldade?: 'easy' | 'medium' | 'hard'
  porcoes?: number
  disponivel?: boolean
  destaque?: boolean
  calorias?: number
  proteina_g?: number
  carboidratos_g?: number
  gordura_g?: number
  tags?: string[]
}

class MenuService {
  // Menu Items
  async getMenuItems(): Promise<MenuItem[]> {
    try {
      const { data, error } = await supabase
        .from('menu_items')
        .select(`
          *,
          categoria:categorias(nome, icone)
        `)
        .eq('ativo', true)
        .order('nome')

      if (error) {
        console.error('Erro ao buscar itens do menu:', error)
        return []
      }

      return data || []
    } catch (error) {
      console.error('Erro no serviço de menu:', error)
      return []
    }
  }

  async getMenuItemById(id: string): Promise<MenuItem | null> {
    try {
      const { data, error } = await supabase
        .from('menu_items')
        .select(`
          *,
          categoria:categorias(nome, icone)
        `)
        .eq('id', id)
        .single()

      if (error) {
        console.error('Erro ao buscar item do menu:', error)
        return null
      }

      return data
    } catch (error) {
      console.error('Erro ao buscar item do menu:', error)
      return null
    }
  }

  async createMenuItem(itemData: CreateMenuItemData): Promise<MenuItem | null> {
    try {
      const { data, error } = await supabase
        .from('menu_items')
        .insert([{
          ...itemData,
          custo_ingredientes: itemData.custo_ingredientes || 0,
          tempo_preparo: itemData.tempo_preparo || 0,
          dificuldade: itemData.dificuldade || 'medium',
          porcoes: itemData.porcoes || 1,
          score_popularidade: 0,
          disponivel: itemData.disponivel ?? true,
          destaque: itemData.destaque || false,
          ativo: true
        }])
        .select()
        .single()

      if (error) {
        console.error('Erro ao criar item do menu:', error)
        throw new Error('Não foi possível criar o item do menu')
      }

      return data
    } catch (error) {
      console.error('Erro ao criar item do menu:', error)
      throw error
    }
  }

  async updateMenuItem(id: string, itemData: Partial<CreateMenuItemData>): Promise<MenuItem | null> {
    try {
      const { data, error } = await supabase
        .from('menu_items')
        .update({
          ...itemData,
          updated_at: new Date().toISOString()
        })
        .eq('id', id)
        .select()
        .single()

      if (error) {
        console.error('Erro ao atualizar item do menu:', error)
        throw new Error('Não foi possível atualizar o item do menu')
      }

      return data
    } catch (error) {
      console.error('Erro ao atualizar item do menu:', error)
      throw error
    }
  }

  async deleteMenuItem(id: string): Promise<boolean> {
    try {
      const { error } = await supabase
        .from('menu_items')
        .update({ ativo: false })
        .eq('id', id)

      if (error) {
        console.error('Erro ao excluir item do menu:', error)
        throw new Error('Não foi possível excluir o item do menu')
      }

      return true
    } catch (error) {
      console.error('Erro ao excluir item do menu:', error)
      throw error
    }
  }

  // Menu Diário
  async getMenuDiario(startDate: string, endDate: string): Promise<MenuDiario[]> {
    try {
      const { data, error } = await supabase
        .from('menu_diario')
        .select(`
          *,
          menu_item:menu_items(
            nome,
            preco_venda,
            custo_ingredientes,
            tempo_preparo,
            dificuldade
          )
        `)
        .gte('data_planejada', startDate)
        .lte('data_planejada', endDate)
        .order('data_planejada')
        .order('periodo_refeicao')

      if (error) {
        console.error('Erro ao buscar menu diário:', error)
        return []
      }

      return data || []
    } catch (error) {
      console.error('Erro no serviço de menu diário:', error)
      return []
    }
  }

  async createPlanejamentoSemanal(startDate: string, endDate: string): Promise<PlanejamentoSemanal | null> {
    try {
      const { data, error } = await supabase
        .from('planejamento_semanal')
        .insert([{
          data_inicio: startDate,
          data_fim: endDate,
          status: 'rascunho',
          receita_estimada: 0
        }])
        .select()
        .single()

      if (error) {
        console.error('Erro ao criar planejamento semanal:', error)
        throw new Error('Não foi possível criar o planejamento semanal')
      }

      return data
    } catch (error) {
      console.error('Erro ao criar planejamento semanal:', error)
      throw error
    }
  }

  // Estatísticas
  async getMenuStats() {
    try {
      const items = await this.getMenuItems()

      const total = items.length
      const disponíveis = items.filter(item => item.disponivel).length
      const destaque = items.filter(item => item.destaque).length

      const porDificuldade = items.reduce((acc, item) => {
        acc[item.dificuldade] = (acc[item.dificuldade] || 0) + 1
        return acc
      }, {} as Record<string, number>)

      const precoMedio = items.length > 0
        ? items.reduce((acc, item) => acc + item.preco_venda, 0) / items.length
        : 0

      const custoMedio = items.length > 0
        ? items.reduce((acc, item) => acc + item.custo_ingredientes, 0) / items.length
        : 0

      return {
        total,
        disponíveis,
        destaque,
        porDificuldade,
        precoMedio: Math.round(precoMedio * 100) / 100,
        custoMedio: Math.round(custoMedio * 100) / 100,
        margemMedia: precoMedio > 0 ? Math.round(((precoMedio - custoMedio) / precoMedio) * 100) : 0
      }
    } catch (error) {
      console.error('Erro ao calcular estatísticas do menu:', error)
      return {
        total: 0,
        disponíveis: 0,
        destaque: 0,
        porDificuldade: {},
        precoMedio: 0,
        custoMedio: 0,
        margemMedia: 0
      }
    }
  }


}

export const menuService = new MenuService()
import { supabase } from '@/config/supabase'
// import { DB_TABLES } from '@/config/supabase'

export interface DatabaseStats {
  totalSize: number // em MB
  usedSpace: number // em MB
  availableSpace: number // em MB
  usagePercentage: number
  tableStats: TableStat[]
  storageStats: {
    totalFiles: number
    totalSize: number // em MB
  }
  projectInfo: {
    projectId: string
    planType: 'free' | 'pro' | 'team' | 'enterprise'
    maxDbSize: number // em MB
    maxStorage: number // em MB
  }
}

export interface TableStat {
  tableName: string
  rowCount: number
  sizeInMB: number
  lastUpdated: string
}

class DatabaseStatsService {
  private readonly FREE_PLAN_DB_LIMIT = 500 // MB
  private readonly FREE_PLAN_STORAGE_LIMIT = 1000 // MB
  private tableCategoriesMap: Map<string, string> = new Map()

  private getProjectInfo() {
    return {
      projectId: 'gestao-estacio',
      url: window.location.origin,
      planType: 'free' as const,
      maxDbSize: this.FREE_PLAN_DB_LIMIT,
      maxStorage: this.FREE_PLAN_STORAGE_LIMIT
    }
  }

  /**
   * Obtém estatísticas completas do banco de dados
   */
  async getDatabaseStats(): Promise<DatabaseStats> {
    try {
      const projectInfo = this.getProjectInfo()

      console.log('📊 Coletando estatísticas do banco de dados...', {
        projectId: projectInfo.projectId,
        url: projectInfo.url,
        planType: projectInfo.planType
      })

      const [tableStats, storageStats, dbSizeInfo] = await Promise.all([
        this.getTableStatistics(),
        this.getStorageStatistics(),
        this.getDatabaseSizeInfo()
      ])

      const totalSize = dbSizeInfo.totalSize
      const usedSpace = totalSize
      const availableSpace = Math.max(0, projectInfo.maxDbSize - usedSpace)
      const usagePercentage = Math.min(100, (usedSpace / projectInfo.maxDbSize) * 100)

      const stats: DatabaseStats = {
        totalSize,
        usedSpace,
        availableSpace,
        usagePercentage,
        tableStats,
        storageStats,
        projectInfo
      }

      console.log('✅ Estatísticas coletadas com sucesso:', {
        totalSize: this.formatSize(totalSize),
        usagePercentage: `${Math.round(usagePercentage)}%`,
        tablesCount: tableStats.length,
        recordsTotal: tableStats.reduce((sum, t) => sum + t.rowCount, 0),
        storageFiles: storageStats.totalFiles,
        storageSize: this.formatSize(storageStats.totalSize)
      })

      return stats

    } catch (error) {
      console.error('❌ Erro ao coletar estatísticas:', error)
      throw new Error('Erro ao obter estatísticas do banco de dados')
    }
  }

  /**
   * Obtém estatísticas de cada tabela
   */
  private async getTableStatistics(): Promise<TableStat[]> {
    // Todas as tabelas do sistema conforme tables.sql
    const tables = [
      // Autenticação e Usuários
      { name: 'admin_users', label: 'Usuários Administrativos', category: 'Autenticação' },
      { name: 'user_roles', label: 'Funções de Usuário', category: 'Autenticação' },
      { name: 'permissions', label: 'Permissões', category: 'Segurança' },
      { name: 'role_permissions', label: 'Permissões por Função', category: 'Segurança' },

      // Estoque e Produtos
      { name: 'produtos', label: 'Produtos', category: 'Estoque' },
      { name: 'categorias', label: 'Categorias', category: 'Estoque' },
      { name: 'movements', label: 'Movimentações de Estoque', category: 'Estoque' },
      { name: 'suppliers', label: 'Fornecedores', category: 'Gestão' },

      // Cardápio e Menu
      { name: 'menu_items', label: 'Itens do Menu', category: 'Cardápio' },
      { name: 'menu_item_ingredientes', label: 'Ingredientes do Menu', category: 'Cardápio' },
      { name: 'menu_diario', label: 'Planejamento Diário', category: 'Cardápio' },
      { name: 'planejamento_semanal', label: 'Planejamento Semanal', category: 'Cardápio' },

      // Financeiro
      { name: 'financial_data', label: 'Dados Financeiros', category: 'Financeiro' },
      { name: 'daily_financial_summary', label: 'Resumo Financeiro Diário', category: 'Financeiro' },

      // Funcionários e Pagamentos
      { name: 'employees', label: 'Funcionários', category: 'Gestão' },
      { name: 'banks', label: 'Bancos', category: 'Financeiro' },
      { name: 'employee_bank_accounts', label: 'Contas Bancárias de Funcionários', category: 'Financeiro' },
      { name: 'salary_configs', label: 'Configurações de Salário', category: 'Financeiro' },
      { name: 'daily_payments', label: 'Pagamentos Diários', category: 'Financeiro' },
      { name: 'employee_attendance', label: 'Presença de Funcionários', category: 'Gestão' },
      { name: 'employee_performance_metrics', label: 'Métricas de Performance', category: 'Analytics' },
      { name: 'payment_audit_log', label: 'Auditoria de Pagamentos', category: 'Financeiro' },

      // API e Integrações
      { name: 'api_keys', label: 'Chaves de API', category: 'API' },
      { name: 'api_requests', label: 'Requisições de API', category: 'API' },
      { name: 'api_metrics', label: 'Métricas de API', category: 'API' },

      // Suporte
      { name: 'support_conversations', label: 'Conversas de Suporte', category: 'Suporte' },
      { name: 'support_messages', label: 'Mensagens de Suporte', category: 'Suporte' },
      { name: 'support_participants', label: 'Participantes do Suporte', category: 'Suporte' },

      // Sistema
      { name: 'logs', label: 'Logs do Sistema', category: 'Sistema' },
      { name: 'reports', label: 'Relatórios', category: 'Analytics' },
      { name: 'app_settings', label: 'Configurações do App', category: 'Sistema' },
      { name: 'system_alerts', label: 'Alertas do Sistema', category: 'Sistema' }
    ]

    const tableStats: TableStat[] = []
    const tableCategories = new Map<string, string>()

    for (const table of tables) {
      try {
        // Contar linhas da tabela
        const { count, error } = await supabase
          .from(table.name)
          .select('*', { count: 'exact', head: true })

        if (error) {
          console.warn(`Erro ao contar ${table.name}:`, error)
          continue
        }

        // Estimar tamanho da tabela (aproximado)
        const estimatedSizeKB = (count || 0) * 2 // ~2KB por linha (estimativa)
        const sizeInMB = estimatedSizeKB / 1024

        tableStats.push({
          tableName: table.label,
          rowCount: count || 0,
          sizeInMB: parseFloat(sizeInMB.toFixed(2)),
          lastUpdated: new Date().toISOString()
        })

        // Armazenar categoria para uso posterior
        tableCategories.set(table.label, table.category)

      } catch (error) {
        console.warn(`Erro ao processar tabela ${table.name}:`, error)
      }
    }

    // Armazenar map de categorias para uso no getAllTablesInfo
    this.tableCategoriesMap = tableCategories

    return tableStats.sort((a, b) => b.rowCount - a.rowCount)
  }

  /**
   * Obtém estatísticas do Supabase Storage
   */
  private async getStorageStatistics(): Promise<{ totalFiles: number; totalSize: number }> {
    try {
      // Listar todos os buckets
      const { data: buckets, error: bucketsError } = await supabase.storage.listBuckets()

      if (bucketsError) {
        console.warn('Erro ao listar buckets:', bucketsError)
        return { totalFiles: 0, totalSize: 0 }
      }

      let totalFiles = 0
      let totalSize = 0

      for (const bucket of buckets || []) {
        try {
          const { data: files, error: filesError } = await supabase.storage
            .from(bucket.name)
            .list()

          if (!filesError && files) {
            totalFiles += files.length

            // Somar tamanhos dos arquivos
            for (const file of files) {
              if (file.metadata?.size) {
                totalSize += file.metadata.size
              }
            }
          }
        } catch (error) {
          console.warn(`Erro ao processar bucket ${bucket.name}:`, error)
        }
      }

      return {
        totalFiles,
        totalSize: parseFloat((totalSize / (1024 * 1024)).toFixed(2)) // Converter para MB
      }

    } catch (error) {
      console.warn('Erro ao obter estatísticas de storage:', error)
      return { totalFiles: 0, totalSize: 0 }
    }
  }

  /**
   * Obtém informações sobre o tamanho do banco via consulta SQL
   */
  private async getDatabaseSizeInfo(): Promise<{ totalSize: number }> {
    try {
      // Query para obter tamanho do banco (funciona no PostgreSQL)
      const { data, error } = await supabase.rpc('get_database_size')

      if (error) {
        console.warn('RPC get_database_size não disponível:', error)

        // Fallback: estimar baseado no número de registros
        const estimatedSize = await this.estimateDatabaseSize()
        return { totalSize: estimatedSize }
      }

      // Se a função RPC funcionar, converter bytes para MB
      const sizeInMB = (data || 0) / (1024 * 1024)
      return { totalSize: parseFloat(sizeInMB.toFixed(2)) }

    } catch (error) {
      console.warn('Erro ao obter tamanho do banco:', error)

      // Fallback para estimativa
      const estimatedSize = await this.estimateDatabaseSize()
      return { totalSize: estimatedSize }
    }
  }

  /**
   * Estima o tamanho do banco baseado nos dados das tabelas
   */
  private async estimateDatabaseSize(): Promise<number> {
    try {
      const tableStats = await this.getTableStatistics()
      const totalEstimated = tableStats.reduce((sum, table) => sum + table.sizeInMB, 0)

      // Adicionar overhead do PostgreSQL (índices, metadados, etc.) - aproximadamente 30%
      const withOverhead = totalEstimated * 1.3

      return parseFloat(Math.max(1, withOverhead).toFixed(2)) // Mínimo 1MB
    } catch (error) {
      console.warn('Erro ao estimar tamanho:', error)
      return 1 // Fallback para 1MB
    }
  }

  /**
   * Verifica se o banco está próximo do limite
   */
  async checkDatabaseHealth(): Promise<{
    status: 'healthy' | 'warning' | 'critical'
    message: string
    usagePercentage: number
  }> {
    try {
      const stats = await this.getDatabaseStats()
      const usagePercentage = stats.usagePercentage

      if (usagePercentage >= 95) {
        return {
          status: 'critical',
          message: 'Banco de dados quase cheio! Considere fazer limpeza ou upgrade.',
          usagePercentage
        }
      } else if (usagePercentage >= 80) {
        return {
          status: 'warning',
          message: 'Banco de dados com uso elevado. Monitor o crescimento.',
          usagePercentage
        }
      } else {
        return {
          status: 'healthy',
          message: 'Banco de dados com espaço adequado.',
          usagePercentage
        }
      }
    } catch (error) {
      return {
        status: 'critical',
        message: 'Erro ao verificar status do banco de dados.',
        usagePercentage: 0
      }
    }
  }

  /**
   * Formatar tamanho em bytes para formato legível
   */
  formatSize(sizeInMB: number): string {
    if (sizeInMB < 1) {
      return `${(sizeInMB * 1024).toFixed(1)} KB`
    } else if (sizeInMB < 1024) {
      return `${sizeInMB.toFixed(1)} MB`
    } else {
      return `${(sizeInMB / 1024).toFixed(1)} GB`
    }
  }

  /**
   * Obter informações de memória e sistema
   */
  async getSystemMetrics(): Promise<{
    memoryAvailable: number // em MB
    totalRecords: number
    filesCount: number
    storageUsed: number // em MB
  }> {
    try {
      const stats = await this.getDatabaseStats()

      return {
        memoryAvailable: stats.availableSpace,
        totalRecords: stats.tableStats.reduce((sum, table) => sum + table.rowCount, 0),
        filesCount: stats.storageStats.totalFiles,
        storageUsed: stats.storageStats.totalSize
      }
    } catch (error) {
      console.error('Erro ao obter métricas do sistema:', error)
      return {
        memoryAvailable: 0,
        totalRecords: 0,
        filesCount: 0,
        storageUsed: 0
      }
    }
  }

  /**
   * Obter informações detalhadas de todas as tabelas
   */
  async getAllTablesInfo(): Promise<{
    tables: Array<{
      name: string
      records: number
      size: string
      category: string
      lastUpdate: string
      status: 'active' | 'empty' | 'large'
    }>
    summary: {
      totalTables: number
      totalRecords: number
      totalSize: string
      activeTables: number
    }
  }> {
    try {
      const tableStats = await this.getTableStatistics()

      const tables = tableStats.map(table => ({
        name: table.tableName,
        records: table.rowCount,
        size: this.formatSize(table.sizeInMB),
        category: this.getCategoryByTable(table.tableName),
        lastUpdate: new Date(table.lastUpdated).toLocaleDateString('pt-BR'),
        status: table.rowCount === 0 ? 'empty' as const :
                table.rowCount > 1000 ? 'large' as const : 'active' as const
      }))

      const summary = {
        totalTables: tables.length,
        totalRecords: tables.reduce((sum, table) => sum + table.records, 0),
        totalSize: this.formatSize(tableStats.reduce((sum, table) => sum + table.sizeInMB, 0)),
        activeTables: tables.filter(table => table.status === 'active').length
      }

      return { tables, summary }
    } catch (error) {
      console.error('Erro ao obter informações das tabelas:', error)
      return {
        tables: [],
        summary: {
          totalTables: 0,
          totalRecords: 0,
          totalSize: '0 MB',
          activeTables: 0
        }
      }
    }
  }

  /**
   * Categorizar tabelas por função
   */
  private getCategoryByTable(tableName: string): string {
    // Usar o mapa de categorias armazenado durante getTableStatistics
    return this.tableCategoriesMap.get(tableName) || 'Sistema'
  }

  /**
   * Obter recomendações para otimização
   */
  async getOptimizationRecommendations(): Promise<string[]> {
    try {
      const stats = await this.getDatabaseStats()
      const recommendations: string[] = []

      // Verificar tabelas grandes
      const largeTables = stats.tableStats.filter(table => table.rowCount > 1000)
      if (largeTables.length > 0) {
        recommendations.push('Considere arquivar dados antigos das tabelas: ' +
          largeTables.map(t => t.tableName).join(', '))
      }

      // Verificar logs
      const logsTable = stats.tableStats.find(table => table.tableName === 'Logs do Sistema')
      if (logsTable && logsTable.rowCount > 5000) {
        recommendations.push('Implemente rotação de logs para reduzir o tamanho da tabela de logs')
      }

      // Verificar storage
      if (stats.storageStats.totalSize > 100) {
        recommendations.push('Otimize as imagens do storage ou implemente CDN')
      }

      // Verificar uso geral
      if (stats.usagePercentage > 70) {
        recommendations.push('Considere upgrade do plano do Supabase para mais espaço')
      }

      return recommendations
    } catch (error) {
      return ['Erro ao gerar recomendações de otimização']
    }
  }
}

export const databaseStatsService = new DatabaseStatsService()
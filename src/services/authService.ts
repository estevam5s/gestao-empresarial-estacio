import type { User } from '@/types/auth'

// O login é conferido no servidor. Aqui fica só o nome de quem entrou, para montar a tela;
// a sessão vive num cookie que o JavaScript não lê.
export async function chamar<T = any>(metodo: string, caminho: string, corpo?: unknown): Promise<T> {
  const r = await fetch(caminho, {
    method: metodo,
    credentials: 'same-origin',
    headers: corpo === undefined ? {} : { 'Content-Type': 'application/json' },
    body: corpo === undefined ? undefined : JSON.stringify(corpo)
  })
  const j = await r.json().catch(() => ({}))
  if (!r.ok) throw new Error(j.erro || 'Não foi possível falar com o servidor.')
  return j as T
}

export class AuthService {
  private currentUser: User | null = null

  constructor() {
    try {
      this.currentUser = JSON.parse(localStorage.getItem('userSession') || 'null')
    } catch {
      localStorage.removeItem('userSession')
    }
  }

  private guardar(u: User | null) {
    this.currentUser = u
    if (u) localStorage.setItem('userSession', JSON.stringify(u))
    else localStorage.removeItem('userSession')
  }

  async login(usuario: string, senha: string): Promise<{ success: boolean; user?: User; error?: string }> {
    try {
      const user = await chamar<User>('POST', '/api/entrar', { usuario, senha })
      this.guardar(user)
      return { success: true, user }
    } catch (e) {
      return { success: false, error: e instanceof Error ? e.message : 'Erro desconhecido' }
    }
  }

  /** Quem está logado segundo o servidor. Sem sessão, limpa o que sobrou no navegador. */
  async conferir(): Promise<User | null> {
    try {
      const r = await fetch('/api/eu', { credentials: 'same-origin' })
      if (r.status === 401) this.guardar(null)
      else if (r.ok) this.guardar(await r.json())
    } catch {
      /* sem rede: mantém o que havia */
    }
    return this.currentUser
  }

  async logout() {
    await chamar('POST', '/api/sair', {}).catch(() => {})
    this.guardar(null)
    return { success: true }
  }

  getCurrentUser(): User | null {
    return this.currentUser
  }

  isAuthenticated(): boolean {
    return this.currentUser !== null
  }
}

export const authService = new AuthService()

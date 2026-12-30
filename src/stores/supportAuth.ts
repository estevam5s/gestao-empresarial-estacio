import { defineStore } from 'pinia'
import { chamar } from '@/services/authService'

interface SupportUser {
  id: string
  email: string
  role?: string
}

export const useSupportAuthStore = defineStore('supportAuth', {
  state: () => ({
    user: null as SupportUser | null,
    loading: false,
    error: '' as string | ''
  }),
  getters: {
    isAuthenticated: (state) => !!state.user
  },
  actions: {
    async signIn(email: string, password: string) {
      this.loading = true
      this.error = ''
      try {
        this.user = await chamar<SupportUser>('POST', '/api/conferir', { usuario: email, senha: password })
        localStorage.setItem('supportSession', JSON.stringify(this.user))
        return true
      } catch (e: any) {
        this.error = e.message
        return false
      } finally {
        this.loading = false
      }
    },
    async signOut() {
      this.user = null
      localStorage.removeItem('supportSession')
    },
    restore() {
      const stored = localStorage.getItem('supportSession')
      if (stored) this.user = JSON.parse(stored)
    }
  }
})


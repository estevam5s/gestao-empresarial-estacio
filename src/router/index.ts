import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import LoginView from '@/views/LoginView.vue'
import DashboardView from '@/views/DashboardView.vue'
import InventoryView from '@/views/InventoryView.vue'
import AIView from '@/views/AIView.vue'
import ProfileView from '@/views/ProfileView.vue'
import ReportsView from '@/views/ReportsView.vue'
import LogsView from '@/views/LogsView.vue'
import SuppliersView from '@/views/SuppliersView.vue'
import MenuView from '@/views/MenuView.vue'
import SettingsView from '@/views/SettingsView.vue'
import AboutView from '@/views/AboutView.vue'
import FinancialView from '@/views/FinancialView.vue'
import EmployeeManagementView from '@/views/EmployeeManagementView.vue'
import DocumentationView from '@/views/DocumentationView.vue'
import SupportChatView from '@/views/SupportChatView.vue'
import UsersView from '@/views/admin/UsersView.vue'
import { authService } from '@/services/authService'
import APIManagementView from '@/views/admin/APIManagementView.vue'
import PermissionsView from '@/views/admin/PermissionsView.vue'
import TermsView from '@/views/legal/TermsView.vue'
import PrivacyView from '@/views/legal/PrivacyView.vue'
import LGPDView from '@/views/legal/LGPDView.vue'
import CookiesView from '@/views/legal/CookiesView.vue'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    {
      path: '/',
      redirect: '/dashboard'
    },
    {
      path: '/support',
      name: 'support',
      component: SupportChatView,
      meta: { requiresAuth: true }
    },
    {
      path: '/login',
      name: 'login',
      component: LoginView,
      meta: { requiresGuest: true }
    },
    {
      path: '/dashboard',
      name: 'dashboard',
      component: DashboardView,
      meta: { requiresAuth: true }
    },
    {
      path: '/inventory',
      name: 'inventory',
      component: InventoryView,
      meta: { requiresAuth: true }
    },
    {
      path: '/ai',
      name: 'ai',
      component: AIView,
      meta: { requiresAuth: true }
    },
    {
      path: '/profile',
      name: 'profile',
      component: ProfileView,
      meta: { requiresAuth: true }
    },
    {
      path: '/reports',
      name: 'reports',
      component: ReportsView,
      meta: { requiresAuth: true }
    },
    {
      path: '/logs',
      name: 'logs',
      component: LogsView,
      meta: { requiresAuth: true }
    },
    {
      path: '/suppliers',
      name: 'suppliers',
      component: SuppliersView,
      meta: { requiresAuth: true }
    },
    {
      path: '/menu',
      name: 'menu',
      component: MenuView,
      meta: { requiresAuth: true }
    },
    {
      path: '/settings',
      name: 'settings',
      component: SettingsView,
      meta: { requiresAuth: true }
    },
    {
      path: '/about',
      name: 'about',
      component: AboutView,
      meta: { requiresAuth: true }
    },
    {
      path: '/financial',
      name: 'financial',
      component: FinancialView,
      meta: { requiresAuth: true }
    },
    {
      path: '/employees',
      name: 'employees',
      component: EmployeeManagementView,
      meta: { requiresAuth: true }
    },
    {
      path: '/doc',
      name: 'documentation',
      component: DocumentationView,
      meta: { requiresAuth: true }
    },
    // Rotas administrativas
    {
      path: '/admin/users',
      name: 'admin-users',
      component: UsersView,
      meta: { requiresAuth: true, requiresAdmin: true }
    },
    // Estas quatro telas só mostravam dados de exemplo: a auditoria de verdade são os Logs
    { path: '/admin/audit', redirect: '/logs' },
    { path: '/admin/backup', redirect: '/dashboard' },
    { path: '/admin/security', redirect: '/admin/permissions' },
    { path: '/admin/notifications', redirect: '/dashboard' },
    {
      path: '/admin/api',
      name: 'admin-api',
      component: APIManagementView,
      meta: { requiresAuth: true, requiresAdmin: true }
    },
    {
      path: '/permissions',
      name: 'permissions',
      component: PermissionsView,
      meta: { requiresAuth: true }
    },
    {
      path: '/admin/permissions',
      name: 'admin-permissions',
      component: PermissionsView,
      meta: { requiresAuth: true, requiresAdmin: true }
    },
    // Rotas legais (acessíveis sem autenticação)
    {
      path: '/legal/terms',
      name: 'terms',
      component: TermsView
    },
    {
      path: '/legal/privacy',
      name: 'privacy',
      component: PrivacyView
    },
    {
      path: '/legal/lgpd',
      name: 'lgpd',
      component: LGPDView
    },
    {
      path: '/legal/cookies',
      name: 'cookies',
      component: CookiesView
    }
  ]
})

let conferido = false
router.beforeEach(async (to) => {
  const authStore = useAuthStore()

  // A primeira tela pergunta ao servidor quem está logado
  if (!conferido) {
    conferido = true
    authStore.user = await authService.conferir()
  }

  const isAuthenticated = authStore.isAuthenticated
  const isAdmin = authStore.user?.role === 'admin'

  if (to.meta.requiresAuth && !isAuthenticated) {
    return '/login'
  }

  if (to.meta.requiresGuest && isAuthenticated) {
    return '/dashboard'
  }

  if (to.meta.requiresAdmin && !isAdmin) {
    return '/dashboard'
  }
})

export default router

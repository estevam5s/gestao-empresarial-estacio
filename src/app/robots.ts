import type { MetadataRoute } from 'next'
import { SITE } from '@/lib/site'
import { TELAS } from '@/components/painel/menu'
export const dynamic = 'force-static'
export default function robots(): MetadataRoute.Robots { return { rules: { userAgent: '*', allow: ['/', '/api-de-leitura'], disallow: ['/api/', '/rest/', '/storage/', '/login', ...TELAS.map((t) => `${t.href}$`)] }, sitemap: `${SITE.url}/sitemap.xml` } }

import type { MetadataRoute } from 'next'
import { LEGAL, LEGAL_ISO } from '@/lib/legal'
import { PAGINAS, SITE } from '@/lib/site'
export const dynamic = 'force-static'
export default function sitemap(): MetadataRoute.Sitemap { return [...PAGINAS.map((p) => p[1]), ...LEGAL.map((d) => `/legal/${d.slug}`)].map((h) => ({ url: `${SITE.url}${h === '/' ? '' : h}`, lastModified: LEGAL_ISO })) }

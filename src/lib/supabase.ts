import { PostgrestClient } from '@supabase/postgrest-js'

// Tudo passa pelo servidor deste site: ele confere o cookie do login e só então repassa ao banco.
// eslint-disable-next-line @typescript-eslint/no-explicit-any
export const supabase: any = new PostgrestClient(typeof window === 'undefined' ? 'http://localhost/rest/v1' : `${location.origin}/rest/v1`, {
  fetch: async (u: any, o: any) => { const r = await fetch(u, o); if (r.status === 401) dispatchEvent(new Event('sessao-caiu')); return r },
})

/** O banco devolve no máximo 1000 linhas por vez: esta função lê todas as páginas. */
export async function todas<T = any>(consulta: () => any, paginas = 40): Promise<T[]> {
  const l: T[] = []
  for (let i = 0; i < paginas; i++) {
    const { data, error } = await consulta().range(i * 1000, i * 1000 + 999)
    if (error) throw error
    l.push(...(data || []))
    if ((data || []).length < 1000) break
  }
  return l
}
const FOTOS = '/storage/v1/object'
export const enviarFoto = async (caminho: string, blob: Blob) => {
  const r = await fetch(`${FOTOS}/user-avatars/${caminho}`, { method: 'POST', headers: { 'Content-Type': blob.type }, body: blob })
  if (!r.ok) throw new Error((await r.json().catch(() => ({}))).erro || 'Não consegui enviar a foto.')
  return `${FOTOS}/public/user-avatars/${caminho}`
}
export const tirarFoto = (url: string) => fetch(`${FOTOS}/user-avatars`, { method: 'DELETE', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ prefixes: [url.split('/user-avatars/')[1]] }) }).catch(() => {})

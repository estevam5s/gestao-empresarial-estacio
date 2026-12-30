/** Markdown simples e seguro: escapa tudo antes de montar o HTML. */
export function marcar(md: string): string {
  const esc = (md || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')
  const linha = (t: string) => t.replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>').replace(/`([^`]+)`/g, '<code>$1</code>').replace(/(^|\s)\*(?!\s)(.+?)\*/g, '$1<em>$2</em>')
  const out: string[] = []; let lista = ''; let tab: string[] = []
  const fecha = () => { if (lista) { out.push(`</${lista}>`); lista = '' } }
  const fechaTab = () => {
    if (!tab.length) return
    const ls = tab.filter((l) => !/^\|?[\s:|-]+\|?$/.test(l)).map((l) => l.replace(/^\||\|$/g, '').split('|').map((c) => linha(c.trim())))
    out.push('<div class="rola"><table>' + ls.map((c, i) => '<tr>' + c.map((x) => (i ? `<td>${x}</td>` : `<th>${x}</th>`)).join('') + '</tr>').join('') + '</table></div>'); tab = []
  }
  for (const bruta of esc.split('\n')) {
    const l = bruta.trimEnd()
    if (/^\s*\|.*\|\s*$/.test(l)) { fecha(); tab.push(l.trim()); continue }
    fechaTab()
    const h = l.match(/^(#{1,4})\s+(.*)/), u = l.match(/^\s*[-*]\s+(.*)/), o = l.match(/^\s*\d+[.)]\s+(.*)/)
    if (h) { fecha(); const n = Math.min(h[1].length + 2, 5); out.push(`<h${n}>${linha(h[2])}</h${n}>`) }
    else if (u || o) { const t = u ? 'ul' : 'ol'; if (lista !== t) { fecha(); out.push(`<${t}>`); lista = t } out.push(`<li>${linha((u || o)![1])}</li>`) }
    else if (!l.trim() || /^-{3,}$/.test(l)) fecha()
    else { fecha(); out.push(`<p>${linha(l)}</p>`) }
  }
  fecha(); fechaTab()
  return out.join('')
}

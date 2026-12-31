// Ligação com o sistema principal do restaurante: lê as vendas por MCP e atende os avisos assinados que ele manda.
import { createHmac, timingSafeEqual } from 'node:crypto';
const E = process.env, BASE = (E.FUNCIONARIOS_URL || 'https://funcionarios.restpedacinhodoceu.com.br').replace(/\/$/, '');
const ehDia = (x) => typeof x === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(x);

async function vendas(faixas) {
  const r = await fetch(`${BASE}/api/mcp`, { method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json', Authorization: `Bearer ${E.FUNCIONARIOS_MCP_KEY}` }, signal: AbortSignal.timeout(25000),
    body: JSON.stringify(faixas.map(([from, to], i) => ({ jsonrpc: '2.0', id: i + 1, method: 'tools/call', params: { name: 'vendas_periodo', arguments: { from, to, limit: 366 } } }))) });
  if (!r.ok) throw new Error(`o sistema de funcionários respondeu ${r.status}`);
  const partes = await r.json();
  return faixas.flatMap((_, i) => { const x = partes.find((y) => y.id === i + 1)?.result; if (!x || x.isError) throw new Error('vendas_periodo não respondeu'); return x.structuredContent.data; });
}
const anos = (de) => Array.from({ length: new Date(Date.now() - 3 * 36e5).getUTCFullYear() - de + 1 }, (_, i) => [`${de + i}-01-01`, `${de + i}-12-31`]);
const br = (d) => d.split('-').reverse().join('/');

/** Devolve [status, corpo]. `gravar(dias, apagar)` é a função srv_vendas do banco. */
export async function aviso(corpo, assinatura, gravar) {
  const segredo = E.FUNCIONARIOS_AVISO_SEGREDO; if (!segredo || !E.FUNCIONARIOS_MCP_KEY) return [503, { erro: 'ligação não configurada' }];
  const certa = Buffer.from(`sha256=${createHmac('sha256', segredo).update(corpo).digest('hex')}`), veio = Buffer.from(String(assinatura || ''));
  if (veio.length !== certa.length || !timingSafeEqual(veio, certa)) return [401, { erro: 'assinatura inválida' }];
  let m; try { m = JSON.parse(corpo); } catch { return [400, { erro: 'aviso ilegível' }]; }
  if (!(Math.abs(Date.now() - Date.parse(m.created_at)) < 15 * 6e4)) return [401, { erro: 'aviso vencido' }];
  const evento = String(m.event || ''), grava = (l, apagar) => gravar(l.map((v) => ({ dia: br(v.date), total: v.net ?? 0, acrescimo: v.additions })), apagar.map(br));
  try {
    if (evento === 'ping') return [200, { ok: true, prova: { dias: (await vendas(anos(new Date().getUTCFullYear()))).length } }];
    let feito = null;
    if (evento.startsWith('sale.')) {
      const dias = [m.data?.data, ...(Array.isArray(m.data?.datas) ? m.data.datas : [])].filter(ehDia).slice(0, 62);
      if (dias.length) { const l = await vendas(dias.map((d) => [d, d])); feito = await grava(l, dias.filter((d) => !l.some((v) => v.date === d))); }
    } else if (evento.startsWith('tudo.')) { const l = await vendas(anos(2020)); if (!l.length) throw new Error('veio vazio'); feito = await grava(l, []); }
    return [200, { ok: true, evento, feito }];
  } catch (e) { console.error('aviso do Funcionários', evento, e.message); return [502, { erro: 'não consegui atualizar agora' }]; }
}

// Servidor do Gestão Empresarial: entrega o site, faz o login e só deixa passar ao banco quem entrou.
import http from 'node:http';
import { createHmac, randomBytes, randomUUID, scrypt as _scrypt, timingSafeEqual } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { mkdir, readdir, rm, stat, writeFile } from 'node:fs/promises';
import { extname, join, normalize, resolve } from 'node:path';
import { promisify } from 'node:util';

const scrypt = promisify(_scrypt), E = process.env;
const REST = E.REST_URL || 'http://gestao-estacio-rest:3000', SITE = resolve(E.SITE || './dist'), DADOS = resolve(E.DADOS || './dados'), FOTOS = join(DADOS, 'fotos');
const JWT = E.JWT_SECRET, SESSAO = E.SESSAO_SECRET, ORIGEM = E.APP_URL || '';
if (!JWT || JWT.length < 32 || !SESSAO || SESSAO.length < 32) { console.error('Faltam JWT_SECRET e SESSAO_SECRET, com 32 caracteres ou mais'); process.exit(1); }
await mkdir(FOTOS, { recursive: true });
const HORAS = 12, b64 = (x) => Buffer.from(typeof x === 'string' ? x : JSON.stringify(x)).toString('base64url');
const assina = (t, k) => createHmac('sha256', k).update(t).digest('base64url');
const igual = (a, b) => { const x = Buffer.from(a), y = Buffer.from(b); return x.length === y.length && timingSafeEqual(x, y); };
const jwt = (role, sub) => { const c = `${b64({ alg: 'HS256', typ: 'JWT' })}.${b64({ role, ...(sub ? { sub } : {}), exp: Math.floor(Date.now() / 1000) + 60 })}`; return `${c}.${assina(c, JWT)}`; };
class Recado extends Error { constructor(status, texto) { super(texto); this.status = status; } }

async function resumir(senha) { const sal = randomBytes(16); return `s1.${sal.toString('base64url')}.${(await scrypt(senha, sal, 32, { N: 32768, r: 8, maxmem: 64 << 20 })).toString('base64url')}`; }
async function confere(senha, resumo) { const [, sal, h] = resumo.split('.'); return igual((await scrypt(senha, Buffer.from(sal, 'base64url'), 32, { N: 32768, r: 8, maxmem: 64 << 20 })).toString('base64url'), h); }
const FALSO = await resumir(randomBytes(20).toString('hex'));
const senhaBoa = (s) => { if (typeof s !== 'string' || s.length < 10 || s.length > 200) throw new Recado(400, 'A senha precisa de 10 caracteres ou mais.'); return s; };

async function rpc(nome, corpo) {
  const r = await fetch(`${REST}/rpc/${nome}`, { method: 'POST', headers: { Authorization: `Bearer ${jwt('gestao_servidor')}`, 'Content-Type': 'application/json' }, body: JSON.stringify(corpo), signal: AbortSignal.timeout(8000) });
  if (!r.ok) throw new Error(`${nome}: ${r.status} ${(await r.text()).slice(0, 200)}`);
  return r.status === 204 ? null : r.json();
}
const comoUsuario = (id, caminho, o = {}) => fetch(REST + caminho, { ...o, headers: { Authorization: `Bearer ${jwt('gestao_equipe', id)}`, 'Content-Type': 'application/json', ...(o.headers || {}) }, signal: AbortSignal.timeout(20000) });
const pode = async (id, p) => (await (await comoUsuario(id, '/rpc/pode', { method: 'POST', body: JSON.stringify({ p }) })).json()) === true;

// A conta é relida a cada 15 s: desativar alguém ou trocar a senha derruba as sessões abertas.
const contas = new Map();
async function sessao(req) {
  const v = /(?:^|; )gestao=([^;]+)/.exec(req.headers.cookie || '')?.[1]; if (!v) return null;
  const [c, h] = v.split('.'); if (!h || !igual(h, assina(c, SESSAO))) return null;
  let s; try { s = JSON.parse(Buffer.from(c, 'base64url')); } catch { return null; }
  if (s.ate < Date.now()) return null;
  let g = contas.get(s.id); if (!g || g.em < Date.now() - 15000) { g = { em: Date.now(), u: (await rpc('srv_conta', { p_id: s.id }))[0] }; contas.set(s.id, g); if (contas.size > 5000) contas.clear(); }
  return g.u && g.u.versao === s.v ? g.u : null;
}
const cookie = (u) => { const c = b64({ id: u.id, v: u.versao, ate: Date.now() + HORAS * 36e5 }); return `gestao=${c}.${assina(c, SESSAO)}; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=${HORAS * 3600}`; };
const publico = ({ id, email, username, name, role, avatar_url }) => ({ id, email, username, name, role, avatar_url });

const contagem = new Map();
setInterval(() => { for (const [k, v] of contagem) if (v.ate < Date.now()) contagem.delete(k); }, 60000).unref();
function limite(chave, max, minutos) { let c = contagem.get(chave); if (!c || c.ate < Date.now()) contagem.set(chave, c = { n: 0, ate: Date.now() + minutos * 60000 }); if (++c.n > max) throw new Recado(429, 'Muitas tentativas. Espere alguns minutos.'); }
const ip = (req) => String(req.headers['x-real-ip'] || req.headers['x-forwarded-for'] || req.socket.remoteAddress).split(',').pop().trim();

async function ler(req, max) { const p = []; let n = 0; for await (const b of req) { if ((n += b.length) > max) throw new Recado(413, 'Arquivo ou pedido grande demais.'); p.push(b); } return Buffer.concat(p); }
async function json(req, max = 65536) { if (!/^application\/json/.test(req.headers['content-type'] || '')) throw new Recado(415, 'Pedido malformado.'); try { return JSON.parse(await ler(req, max)) || {}; } catch (e) { throw e instanceof Recado ? e : new Recado(400, 'Pedido malformado.'); } }
const responde = (res, status, corpo, h = {}) => { res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...h }); res.end(JSON.stringify(corpo)); };

async function conferirSenha(req, login, senha) {
  login = String(login || '').trim().slice(0, 200); if (!login || typeof senha !== 'string' || senha.length > 200) throw new Recado(400, 'Informe e-mail e senha.');
  limite(`ip:${ip(req)}`, 30, 15); limite(`conta:${login.toLowerCase()}`, 8, 15);
  const u = (await rpc('srv_credencial', { p_login: login }))[0], certa = await confere(senha, u?.resumo || FALSO);
  if (!u || !certa) throw new Recado(401, 'E-mail ou senha incorretos.');
  contagem.delete(`conta:${login.toLowerCase()}`); return u;
}
const ERRO_BANCO = async (r) => { const j = await r.json().catch(() => ({})); return new Recado(r.status === 409 ? 409 : r.status >= 500 ? 502 : 400, j.code === '23505' ? 'Já existe uma conta com este e-mail ou usuário.' : j.message || 'O banco recusou.'); };

const API = {
  async 'POST /api/entrar'(req, res) { const d = await json(req), u = await conferirSenha(req, d.usuario, d.senha); await rpc('srv_entrou', { p_id: u.id }); responde(res, 200, publico(u), { 'Set-Cookie': cookie(u) }); },
  async 'POST /api/sair'(req, res) { responde(res, 200, {}, { 'Set-Cookie': 'gestao=; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=0' }); },
  async 'GET /api/eu'(req, res) { const u = await sessao(req); if (!u) throw new Recado(401, 'Entre para continuar.'); responde(res, 200, publico(u)); },
  // O chat de suporte pede a senha de novo; vale só para a conta que já está aberta.
  async 'POST /api/conferir'(req, res, eu) { const d = await json(req), u = await conferirSenha(req, d.usuario, d.senha); if (u.id !== eu.id) throw new Recado(403, 'Use a mesma conta com que você entrou.'); responde(res, 200, publico(u)); },
  async 'POST /api/senha'(req, res, eu) {
    const d = await json(req); await conferirSenha(req, eu.email, d.atual); if (d.atual === d.nova) throw new Recado(400, 'A senha nova precisa ser diferente.');
    await rpc('srv_senha', { p_id: eu.id, p_resumo: await resumir(senhaBoa(d.nova)) }); contas.delete(eu.id);
    responde(res, 200, {}, { 'Set-Cookie': cookie((await rpc('srv_conta', { p_id: eu.id }))[0]) });
  },
  async 'POST /api/usuarios'(req, res, eu) {
    if (!await pode(eu.id, 'users_create')) throw new Recado(403, 'Sem permissão.');
    const d = await json(req), resumo = await resumir(senhaBoa(d.password)), email = String(d.email || '').trim().toLowerCase();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]{2,}$/.test(email) || !String(d.name || '').trim()) throw new Recado(400, 'Informe nome e e-mail.');
    if (!['admin', 'manager', 'stock_controller', 'user'].includes(d.role) || (d.role === 'admin' && eu.role !== 'admin')) throw new Recado(400, 'Cargo inválido.');
    const id = randomUUID(), r = await fetch(`${REST}/admin_users`, { method: 'POST', headers: { Authorization: `Bearer ${jwt('gestao_servidor')}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ id, email, username: email, name: String(d.name).trim().slice(0, 120), role: d.role, is_active: d.status !== 'inactive' }) });
    if (!r.ok) throw await ERRO_BANCO(r); await rpc('srv_senha', { p_id: id, p_resumo: resumo }); responde(res, 201, { id });
  },
  async 'POST /api/usuarios/senha'(req, res, eu) {
    if (eu.role !== 'admin') throw new Recado(403, 'Sem permissão.'); const d = await json(req);
    if (!(await rpc('srv_conta', { p_id: d.id })).length) throw new Recado(404, 'Conta não encontrada ou inativa.');
    await rpc('srv_senha', { p_id: d.id, p_resumo: await resumir(senhaBoa(d.nova)) }); contas.delete(d.id); responde(res, 200, {});
  },
  // Mesmo formato que as telas já esperavam; a chave fica aqui e nunca vai ao navegador.
  async 'POST /api/ia'(req, res, eu) {
    if (!E.NVIDIA_API_KEY) throw new Recado(503, 'A IA não está ligada.'); limite(`ia:${eu.id}`, 40, 60);
    const d = await json(req, 400000), texto = String(d.contents?.[0]?.parts?.[0]?.text || '').slice(0, 60000); if (!texto) throw new Recado(400, 'Pergunta vazia.');
    const r = await fetch('https://integrate.api.nvidia.com/v1/chat/completions', { method: 'POST', signal: AbortSignal.timeout(55000), headers: { Authorization: `Bearer ${E.NVIDIA_API_KEY}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ model: E.NVIDIA_MODEL || 'nvidia/nemotron-3.5-lightning-30b-a3b', temperature: 0.4, max_tokens: 3000, chat_template_kwargs: { enable_thinking: false }, messages: [{ role: 'system', content: 'Responda em português do Brasil, só com os dados recebidos. Se faltar dado, diga que falta; nunca invente números.' }, { role: 'user', content: texto }] }) });
    if (!r.ok) throw new Recado(502, 'A IA não respondeu. Tente de novo.');
    const t = String((await r.json()).choices?.[0]?.message?.content || '').replace(/<think>[\s\S]*?<\/think>/g, '').trim(); if (!t) throw new Recado(502, 'A IA não respondeu. Tente de novo.');
    responde(res, 200, { candidates: [{ content: { parts: [{ text: t }] } }] });
  },
};

// Fotos de perfil, no formato que a biblioteca do Supabase usa. Nada além de JPG, PNG e WebP.
const TIPOS = { jpg: 'image/jpeg', png: 'image/png', webp: 'image/webp' };
const tipoDe = (b) => b[0] === 0xff && b[1] === 0xd8 ? 'jpg' : b.subarray(0, 8).toString('hex') === '89504e470d0a1a0a' ? 'png' : b.subarray(0, 4).toString() === 'RIFF' && b.subarray(8, 12).toString() === 'WEBP' ? 'webp' : null;
const nomeFoto = (s) => { const n = decodeURIComponent(s).replaceAll('/', '_'); if (!/^[\w.-]{1,160}$/.test(n) || n.startsWith('.')) throw new Recado(400, 'Nome inválido.'); return n; };
async function fotos(req, res, eu, caminho) {
  const p = caminho.replace('/storage/v1/', ''), B = 'user-avatars';
  if (p === 'bucket' && req.method === 'GET') return responde(res, 200, [{ id: B, name: B, public: true }]);
  if (p === `object/list/${B}`) { const l = []; for (const n of await readdir(FOTOS)) { const s = await stat(join(FOTOS, n)); l.push({ name: n, id: n, created_at: s.birthtime, updated_at: s.mtime, metadata: { size: s.size } }); } return responde(res, 200, l); }
  if (p.startsWith(`object/public/${B}/`)) { const n = nomeFoto(p.slice(15 + B.length)); if (!await stat(join(FOTOS, n)).catch(() => null)) throw new Recado(404, 'Não encontrado.'); res.writeHead(200, { 'Content-Type': TIPOS[n.split('.').pop()] || 'application/octet-stream', 'Cache-Control': 'private, max-age=3600' }); return createReadStream(join(FOTOS, n)).pipe(res); }
  if (p.startsWith(`object/${B}/`) && (req.method === 'POST' || req.method === 'PUT')) {
    limite(`foto:${eu.id}`, 20, 60); const chave = decodeURIComponent(p.slice(8 + B.length)); let b = await ler(req, 6 << 20);
    if (/^multipart/.test(req.headers['content-type'] || '')) { const f = await new Response(b, { headers: { 'content-type': req.headers['content-type'] } }).formData(); const a = [...f.values()].find((x) => typeof x !== 'string'); b = a ? Buffer.from(await a.arrayBuffer()) : Buffer.alloc(0); }
    const t = tipoDe(b); if (!t) throw new Recado(400, 'Envie uma foto JPG, PNG ou WebP.'); if (!chave.includes(eu.id)) throw new Recado(403, 'Só a sua própria foto.');
    const n = nomeFoto(chave).replace(/\.\w+$/, '') + '.' + (/\.(\w+)$/.exec(chave)?.[1].toLowerCase().replace('jpeg', 'jpg') || t); if (TIPOS[n.split('.').pop()] !== TIPOS[t]) throw new Recado(400, 'O nome e o tipo da foto não combinam.');
    await writeFile(join(FOTOS, nomeFoto(chave)), b); return responde(res, 200, { Id: chave, Key: `${B}/${chave}` });
  }
  if (p === `object/${B}` && req.method === 'DELETE') { const { prefixes = [] } = await json(req); for (const x of prefixes.slice(0, 20)) if (String(x).includes(eu.id) || eu.role === 'admin') await rm(join(FOTOS, nomeFoto(String(x))), { force: true }); return responde(res, 200, []); }
  throw new Recado(404, 'Não existe aqui.');
}

async function banco(req, res, eu, url) {
  const h = {}; for (const k of ['accept', 'content-type', 'prefer', 'range', 'range-unit']) if (req.headers[k]) h[k] = req.headers[k];
  const r = await fetch(REST + url.pathname.slice(8) + url.search, { method: req.method, headers: { ...h, Authorization: `Bearer ${jwt('gestao_equipe', eu.id)}`, 'X-Ip': ip(req) }, body: ['GET', 'HEAD'].includes(req.method) ? undefined : await ler(req, 4 << 20), signal: AbortSignal.timeout(25000) });
  const s = {}; for (const k of ['content-type', 'content-range', 'preference-applied', 'location']) if (r.headers.get(k)) s[k] = r.headers.get(k);
  res.writeHead(r.status, { ...s, 'Cache-Control': 'no-store' }); res.end(Buffer.from(await r.arrayBuffer()));
}

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.jpeg': 'image/jpeg', '.jpg': 'image/jpeg', '.ico': 'image/x-icon', '.svg': 'image/svg+xml', '.pdf': 'application/pdf', '.woff2': 'font/woff2', '.webp': 'image/webp', '.txt': 'text/plain; charset=utf-8' };
async function site(req, res, url) {
  let a = join(SITE, normalize(decodeURIComponent(url.pathname))); if (!a.startsWith(SITE)) throw new Recado(400, 'Endereço inválido.');
  let s = await stat(a).catch(() => null); if (!s?.isFile()) { if (extname(a) && extname(a) !== '.html') throw new Recado(404, 'Não encontrado.'); a = join(SITE, 'index.html'); s = await stat(a); }
  res.writeHead(200, { 'Content-Type': MIME[extname(a)] || 'application/octet-stream', 'Content-Length': s.size, 'Cache-Control': url.pathname.startsWith('/assets/') ? 'public, max-age=31536000, immutable' : 'no-cache' });
  req.method === 'HEAD' ? res.end() : createReadStream(a).pipe(res);
}

http.createServer(async (req, res) => {
  res.setHeader('Content-Security-Policy', "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' data: https://fonts.gstatic.com; img-src 'self' data: blob: https:; connect-src 'self'; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors https://sistemas.estevamsouza.com.br");
  res.setHeader('X-Content-Type-Options', 'nosniff'); res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin'); res.setHeader('Strict-Transport-Security', 'max-age=31536000'); res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()'); res.setHeader('X-Robots-Tag', 'noindex');
  try {
    const url = new URL(req.url, 'http://x'), c = url.pathname;
    if (c === '/healthz') { const r = await fetch(`${REST}/user_roles?select=id&limit=1`, { headers: { Authorization: `Bearer ${jwt('gestao_equipe')}` }, signal: AbortSignal.timeout(4000) }); return responde(res, r.ok ? 200 : 503, { ok: r.ok }); }
    const fechado = /^\/(api|rest\/v1|storage\/v1)\//.test(c);
    if (!fechado) { if (!['GET', 'HEAD'].includes(req.method)) throw new Recado(405, 'Não aceito aqui.'); return await site(req, res, url); }
    if (!['GET', 'HEAD'].includes(req.method) && ORIGEM && req.headers.origin && req.headers.origin !== ORIGEM) throw new Recado(403, 'Pedido de outro site.');
    const f = API[`${req.method} ${c}`]; if (c.startsWith('/api/') && !f) throw new Recado(404, 'Não existe aqui.');
    if (['/api/entrar', '/api/sair', '/api/eu'].includes(c)) return await f(req, res);
    const eu = await sessao(req); if (!eu) throw new Recado(401, 'Entre para continuar.');
    if (f) await f(req, res, eu); else if (c.startsWith('/rest/')) await banco(req, res, eu, url); else await fotos(req, res, eu, c);
  } catch (e) {
    if (!(e instanceof Recado)) console.error(req.method, req.url.split('?')[0], e.message);
    if (res.headersSent) return res.end();
    const m = e instanceof Recado ? e.message : 'Algo falhou aqui. Tente de novo.'; responde(res, e.status || 500, { erro: m, message: m });
  }
}).listen(Number(E.PORT || 3000), () => console.log('no ar'));

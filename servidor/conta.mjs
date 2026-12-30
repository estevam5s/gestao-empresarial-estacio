// Cria uma conta, ou troca a senha se ela já existir. Uso na VPS:
//   docker exec gestao-estacio node servidor/conta.mjs e-mail "Nome" admin
// A senha é sorteada e sai uma vez só na tela. Cargos: admin, manager, stock_controller, user.
import { createHmac, randomBytes, randomUUID, scryptSync } from 'node:crypto';
const [email, nome, cargo = 'admin'] = process.argv.slice(2); if (!email || !nome) { console.error('uso: conta.mjs e-mail nome cargo'); process.exit(1); }
const b = (x) => Buffer.from(JSON.stringify(x)).toString('base64url'), c = `${b({ alg: 'HS256', typ: 'JWT' })}.${b({ role: 'gestao_servidor', exp: Math.floor(Date.now() / 1000) + 60 })}`;
const token = `${c}.${createHmac('sha256', process.env.JWT_SECRET).update(c).digest('base64url')}`;
const pede = async (rota, corpo) => { const r = await fetch(process.env.REST_URL + rota, { method: corpo ? 'POST' : 'GET', headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' }, body: corpo && JSON.stringify(corpo) }); const t = await r.text(); if (!r.ok) { console.error(t); process.exit(1); } return t ? JSON.parse(t) : null; };
const e = email.trim().toLowerCase(); let id = (await pede(`/admin_users?select=id&email=eq.${encodeURIComponent(e)}`))[0]?.id;
if (!id) { id = randomUUID(); await pede('/admin_users', { id, email: e, username: e, name: nome, role: cargo, is_active: true }); }
const senha = randomBytes(15).toString('base64url'), sal = randomBytes(16);
await pede('/rpc/srv_senha', { p_id: id, p_resumo: `s1.${sal.toString('base64url')}.${scryptSync(senha, sal, 32, { N: 32768, r: 8, maxmem: 64 << 20 }).toString('base64url')}` });
console.log(senha);

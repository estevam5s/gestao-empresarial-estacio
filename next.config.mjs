/** Páginas estáticas: quem entrega o site, faz o login e fala com o banco é servidor/servidor.mjs. */
const dev = process.env.NODE_ENV === 'development'
export default { ...(dev ? { rewrites: async () => ['api', 'rest', 'storage'].map((p) => ({ source: `/${p}/:x*`, destination: `http://127.0.0.1:9930/${p}/:x*` })) } : { output: 'export' }), images: { unoptimized: true }, poweredByHeader: false, turbopack: { root: import.meta.dirname } }

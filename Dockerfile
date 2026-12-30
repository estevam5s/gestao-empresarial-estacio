# O site já vem compilado (dist/): a VPS só copia os arquivos.
FROM public.ecr.aws/docker/library/node:22-alpine
WORKDIR /app
ENV NODE_ENV=production PORT=3000 SITE=/app/dist DADOS=/dados
COPY servidor ./servidor
COPY dist ./dist
RUN mkdir -p /dados && chown node:node /dados && chmod -R a+rX /app
USER node
EXPOSE 3000
HEALTHCHECK --interval=60s --timeout=6s CMD wget -qO- http://127.0.0.1:3000/healthz || exit 1
CMD ["node", "servidor/servidor.mjs"]

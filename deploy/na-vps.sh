#!/bin/bash
# Roda na VPS, em /opt/gestao-estacio. Cria o que falta e recria os dois contêineres. Não apaga dados.
set -euo pipefail
N=gestao-estacio; D=/opt/$N; cd $D; umask 077
PG="docker exec -i supabase_supabase-db-1 psql -v ON_ERROR_STOP=1 -qtA -U supabase_admin"
if [ ! -f rest.env ]; then
  S=$(openssl rand -hex 24); J=$(openssl rand -hex 32)
  printf 'PGRST_DB_URI=postgres://gestao_rest:%s@supabase_supabase-db-1:5432/gestao_estacio\nPGRST_DB_SCHEMAS=public\nPGRST_DB_POOL=6\nPGRST_DB_MAX_ROWS=20000\nPGRST_JWT_SECRET=%s\n' "$S" "$J" > rest.env
  printf 'APP_URL=https://gestao-estoque.77-216-203-35.sslip.io\nREST_URL=http://%s-rest:3000\nJWT_SECRET=%s\nSESSAO_SECRET=%s\n' "$N" "$J" "$(openssl rand -hex 32)" > .env
fi
S=$(sed -n 's/^PGRST_DB_URI=postgres:\/\/gestao_rest:\([^@]*\)@.*/\1/p' rest.env)
if [ -z "$($PG -d postgres -c "select 1 from pg_database where datname='gestao_estacio'")" ]; then
  $PG -d postgres <<Q
do \$\$ declare r text; begin foreach r in array array['gestao_estacio','gestao_equipe','gestao_servidor'] loop if not exists(select 1 from pg_roles where rolname=r) then execute 'create role '||r||' nologin'; end if; end loop;
if not exists(select 1 from pg_roles where rolname='gestao_rest') then create role gestao_rest login noinherit connection limit 10; end if; end \$\$;
alter role gestao_rest password '$S';
grant gestao_equipe, gestao_servidor to gestao_rest;
create database gestao_estacio owner gestao_estacio template template0 encoding 'UTF8';
revoke connect on database gestao_estacio from public;
grant connect on database gestao_estacio to gestao_rest;
Q
  (echo 'set role gestao_estacio;'; cat banco.sql) | $PG -d gestao_estacio >/dev/null
  echo "banco criado"
fi
sed -i 's#^APP_URL=.*#APP_URL=https://gestao-estoque.77-216-203-35.sslip.io#' .env
mkdir -p copias; docker exec supabase_supabase-db-1 pg_dump -U supabase_admin -Fc gestao_estacio > copias/$(date +%Y%m%d%H%M%S).dump; ls -1t copias/*.dump | tail -n +8 | xargs -r rm -f
(echo 'set role gestao_estacio;'; cat v2.sql) | $PG --single-transaction -d gestao_estacio >/dev/null && echo "banco atualizado"
docker network inspect $N >/dev/null 2>&1 || docker network create $N >/dev/null
docker tag $N:1 $N:anterior 2>/dev/null || true
docker build -q -t $N:1 app >/dev/null
docker volume create $N-dados >/dev/null
docker rm -f $N $N-rest >/dev/null 2>&1 || true
docker run -d --name $N-rest --restart unless-stopped --env-file rest.env --network supabase_supabase_default --memory 128m --cpus 0.5 --read-only --cap-drop ALL --security-opt no-new-privileges postgrest/postgrest:v14.18 >/dev/null
docker network connect $N $N-rest
docker run -d --name $N --restart unless-stopped --env-file .env --network $N --memory 256m --cpus 1 --read-only --tmpfs /tmp:size=32m -v $N-dados:/dados --cap-drop ALL --security-opt no-new-privileges $N:1 >/dev/null
docker network connect easypanel $N
cp zz-$N.yaml /etc/easypanel/traefik/config/zz-$N.yaml; chmod 644 /etc/easypanel/traefik/config/zz-$N.yaml
for i in $(seq 1 15); do sleep 2; docker exec $N wget -qO- http://127.0.0.1:3000/healthz 2>/dev/null && break; done; echo

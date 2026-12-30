#!/bin/bash
# Publica na VPS. Uso, de uma cópia fora do HD: npm install && npx next build && deploy/deploy.sh
# Volta: na VPS, docker tag gestao-estacio:anterior gestao-estacio:1 e recriar o contêiner.
set -euo pipefail
cd "$(dirname "$0")/.."
K=${VPS_KEY:-$HOME/.ssh/nexodesk-vps}; H=${VPS_HOST:-root@77.216.203.35}; D=/opt/gestao-estacio
[ -f out/index.html ] || { echo "Falta compilar: npx next build"; exit 1; }
COPYFILE_DISABLE=1 tar czf - --no-xattrs --exclude '._*' Dockerfile servidor out | ssh -i "$K" -o BatchMode=yes "$H" "mkdir -p $D/app && chmod 700 $D && rm -rf $D/app/out $D/app/dist && tar xzf - -C $D/app"
scp -q -i "$K" -o BatchMode=yes deploy/na-vps.sh deploy/zz-gestao-estacio.yaml banco/banco.sql banco/v2.sql "$H:$D/"
ssh -i "$K" -o BatchMode=yes "$H" "bash $D/na-vps.sh"

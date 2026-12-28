#!/bin/bash
# Tworzy .env i nakama.yml z losowymi sekretami. Istniejących wartości nie zmienia.
# Wyjątek: identyfikatory Google są publiczne i zawsze przychodzą z deploy.sh.
# Użycie, w katalogu serwera:
# init-env.sh <nazwa> <port konsoli> <limit RAM> <limit CPU> <nazwa węzła, do 16 znaków> [klienci Google po przecinku]
set -euo pipefail
umask 077
touch .env iap.yml # iap.yml: klucze zakupów wpisane ręcznie (README); pusty = zakupy wyłączone
put() { grep -q "^$1=" .env || echo "$1=$2" >> .env; }
rnd() { openssl rand -hex "$1"; }
put STACK "$1"; put CONSOLE_PORT "$2"; put MEM_LIMIT "$3"; put CPU_LIMIT "$4"; put NODE_NAME "$5"
sed -i '/^GOOGLE_CLIENT_IDS=/d' .env
echo "GOOGLE_CLIENT_IDS=${6:-}" >> .env
put POSTGRES_PASSWORD "$(rnd 32)"
put NAKAMA_DB_PASSWORD "$(rnd 32)"
put SERVER_KEY "$(rnd 16)"
put HTTP_KEY "$(rnd 32)"
put SESSION_KEY "$(rnd 32)"
put REFRESH_KEY "$(rnd 32)"
put CONSOLE_USER "admin-$(rnd 3)"
put CONSOLE_PASSWORD "$(rnd 20)"
put CONSOLE_SIGNING_KEY "$(rnd 32)"
put CONSOLE_MFA_KEY "$(rnd 16)"
. ./.env
[ -e nakama.yml ] || cat > nakama.yml <<Y
name: $NODE_NAME
database:
  address: ["nakama:$NAKAMA_DB_PASSWORD@postgres:5432/nakama"]
logger:
  level: INFO
matchmaker:
  interval_sec: 2
runtime:
  js_entrypoint: index.js
  http_key: $HTTP_KEY
socket:
  server_key: $SERVER_KEY
session:
  encryption_key: $SESSION_KEY
  refresh_encryption_key: $REFRESH_KEY
console:
  username: $CONSOLE_USER
  password: $CONSOLE_PASSWORD
  signing_key: $CONSOLE_SIGNING_KEY
  mfa:
    storage_encryption_key: $CONSOLE_MFA_KEY
Y

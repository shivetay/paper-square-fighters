#!/bin/bash
# Wdrożenie na VPS z tego komputera (Git Bash). Opis: deploy/README.md
# Użycie: PSF_VPS=root@adres deploy/deploy.sh test|prod|caddy|site
set -euo pipefail
: "${PSF_VPS:?ustaw PSF_VPS=root@adres}"
cd "$(dirname "$0")"
# Na Windows klucz trzyma agent systemowy, którego ssh z Git Bash nie widzi.
win_ssh=/c/Windows/System32/OpenSSH/ssh.exe
if [ -x "$win_ssh" ]; then ssh() { "$win_ssh" "$@"; }; fi

# Klienci OAuth z projektu Google Cloud paper-square-fighters (publiczne): Web, Android debug i po jednym na każdy
# klucz, którym Google Play podpisuje aplikację (obecny, postkwantowy, poprzedni).
google_web=57045877168-7jlenjb2qpf63pcn7212k95becpt3u3o.apps.googleusercontent.com
google_debug=57045877168-gj12mv8vmaai49pgb1rr4pldg4vp2iss.apps.googleusercontent.com
google_store=57045877168-tu8ffaob71tlplmej41iu76ock69okh3.apps.googleusercontent.com
google_store_pqc=57045877168-qvbl0rqrp5b3gshfh4chj8oaba7vbc9u.apps.googleusercontent.com
google_store_old=57045877168-fft477uv15g728lec1it6irg09fht9bc.apps.googleusercontent.com

case "${1:-}" in
  prod) args=(paper-square-fighters 7351 2g 1.5 psf-prod "$google_web,$google_store,$google_store_pqc,$google_store_old") ;;
  test) args=(paper-square-fighters-test 7361 768m 0.5 psf-test "$google_web,$google_debug") ;;
  caddy)
    tar cf - caddy | ssh "$PSF_VPS" 'set -e
      mkdir -p /opt/caddy
      tar xf - -C /opt/caddy --strip-components=1 --no-same-owner
      cd /opt/caddy
      docker compose run --rm --no-deps -T caddy caddy validate --config /etc/caddy/Caddyfile </dev/null
      docker compose up -d --force-recreate </dev/null'
    exit ;;
  site)
    # Strona gry: repo paper-fighters-lp obok tego repo albo w PSF_SITE. Podmiana katalogu nie restartuje Caddy.
    site=${PSF_SITE:-../../paper-fighters-lp}
    (cd "$site" && npm run build)
    tar cf - -C "$site/dist" . | ssh "$PSF_VPS" 'set -e
      mkdir -p /opt/caddy/site
      cd /opt/caddy/site
      rm -rf new old
      mkdir new
      tar xf - -C new --no-same-owner
      chmod -R u=rwX,go=rX new
      if [ -e current ]; then mv current old; fi
      mv new current
      rm -rf old'
    exit ;;
  *) echo "Użycie: deploy.sh test|prod|caddy|site" >&2; exit 2 ;;
esac

(cd ../server && npm run build)
tar cf - compose.yml initdb init-env.sh -C ../server/build index.js | ssh "$PSF_VPS" "set -e
  mkdir -p /opt/${args[0]}/modules
  cd /opt/${args[0]}
  chmod 700 .
  tar xf - --no-same-owner
  mv index.js modules/
  chmod 755 initdb modules
  chmod 644 initdb/* modules/*
  bash init-env.sh ${args[*]}
  docker network inspect ${args[0]}-edge >/dev/null 2>&1 || docker network create ${args[0]}-edge
  docker compose up -d --wait --wait-timeout 120 postgres </dev/null
  docker compose up -d --wait --wait-timeout 120 --force-recreate --no-deps nakama </dev/null"

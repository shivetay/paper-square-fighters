#!/bin/bash
# Nocna kopia produkcji: baza, .env i nakama.yml, zaszyfrowane kluczem publicznym age i wysłane poza VPS.
# Uruchamia ją psf-backup.timer. Opis: deploy/README.md, ADR 0030.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
set -a; . ./backup.env; set +a
: "${AGE_RECIPIENT:?}" "${BACKUP_TARGET:?}" "${PING_URL:?}"

# Stała nazwa: gdy poprzednia kopia padła w połowie, ta sprzątnie po niej jawne dane.
tmp=$PWD/.backup-tmp
finish() {
  local code=$?
  rm -rf "$tmp"
  [ "$code" -eq 0 ] || curl -fsS -m 10 --retry 3 -o /dev/null "$PING_URL/fail" || true
}
trap finish EXIT
rm -rf "$tmp"
mkdir "$tmp" "$tmp/data"

docker compose exec -T postgres pg_dump -U postgres -Fc nakama </dev/null >"$tmp/data/nakama.dump"
cp .env nakama.yml "$tmp/data/"
name=psf-prod-$(date -u +%Y%m%dT%H%M%SZ).tar.age
tar cf - -C "$tmp/data" . | age -r "$AGE_RECIPIENT" -o "$tmp/$name"
rclone copyto "$tmp/$name" "$BACKUP_TARGET/$name"
curl -fsS -m 10 --retry 3 -o /dev/null "$PING_URL"
echo "Kopia wysłana: $name ($(stat -c %s "$tmp/$name") B)"

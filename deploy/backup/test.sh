#!/bin/bash
# Test kopii od początku do końca na prawdziwym PostgreSQL i schemacie Nakamy; zamiast R2 zwykły katalog.
# Uruchamia go CI. Wymaga roota, Dockera, age i rclone: sudo bash deploy/backup/test.sh
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
dir=$(mktemp -d)
cd "$dir"
cleanup() {
  docker compose down -v >/dev/null 2>&1 || true
  docker network rm psf-backup-ci-edge >/dev/null 2>&1 || true
  rm -rf "$dir"
}
trap cleanup EXIT
fail() { echo "TEST: $*" >&2; exit 1; }

cp -r "$src/compose.yml" "$src/initdb" "$src/init-env.sh" "$src/backup/backup.sh" "$src/backup/restore-test.sh" .
chmod 755 initdb; chmod 644 initdb/*
bash init-env.sh psf-backup-ci 17351 1g 1 psf-ci
docker network create psf-backup-ci-edge >/dev/null
docker compose up -d --wait --wait-timeout 120 postgres
docker compose run --rm --no-deps -T --entrypoint /nakama/nakama nakama migrate up --config /config/nakama.yml </dev/null
sql() { docker compose exec -T postgres psql -U postgres -d nakama -v ON_ERROR_STOP=1 -tAc "$1" </dev/null; }
sql "INSERT INTO users (id, username) VALUES (gen_random_uuid(), 'backup_test')"

mkdir store
copies() { find store -type f | wc -l; }
touch ping
age-keygen -o key.txt 2>/dev/null
age-keygen -o other.txt 2>/dev/null
cat > backup.env <<V
AGE_RECIPIENT=$(age-keygen -y key.txt)
BACKUP_TARGET=r2:$dir/store
PING_URL=file://$dir/ping
RCLONE_CONFIG_R2_TYPE=local
V

if bash restore-test.sh <key.txt; then fail "pusty magazyn powinien dać błąd"; fi
bash backup.sh
[ "$(copies)" = 1 ] || fail "w magazynie powinna być jedna kopia"
if grep -qaE 'backup_test|SERVER_KEY' store/*; then fail "kopia nie jest zaszyfrowana"; fi
[ ! -e .backup-tmp ] || fail "zostały jawne dane po kopii"

# Kopia ma mieć konto, którego na serwerze już nie ma: test czyta kopię, nie działającą bazę.
sql "DELETE FROM users WHERE username = 'backup_test'"
out=$(bash restore-test.sh <key.txt)
echo "$out"
grep -qx 'users: w kopii 2, teraz na serwerze 1' <<<"$out" || fail "zła liczba kont po odtworzeniu"
[ ! -e .restore-tmp ] || fail "zostały jawne dane po teście odtworzenia"
[ -z "$(docker ps -aq --filter name=psf-restore-test)" ] || fail "została tymczasowa baza"

if bash restore-test.sh <other.txt; then fail "obcy klucz nie powinien otworzyć kopii"; fi
mv store/* store/psf-prod-20200101T030000Z.tar.age
if bash restore-test.sh <key.txt; then fail "stara kopia powinna dać błąd"; fi
docker compose stop postgres
if bash backup.sh; then fail "kopia bez działającej bazy powinna dać błąd"; fi
[ "$(copies)" = 1 ] || fail "nieudana kopia trafiła do magazynu"
echo "TEST: OK"

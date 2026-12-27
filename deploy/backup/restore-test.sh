#!/bin/bash
# Test odtworzenia: najnowsza kopia trafia do tymczasowej bazy bez sieci, a po sprawdzeniu wszystko znika.
# Działającej bazy nie zmienia. Klucz prywatny age przychodzi na wejściu i nie jest zapisywany na dysku.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
set -a; . ./backup.env; set +a
: "${BACKUP_TARGET:?}"
fail() { echo "BŁĄD: $*" >&2; exit 1; }

key=$(tr -d '\r')
[[ $key == *AGE-SECRET-KEY-* ]] || fail "na wejściu nie ma klucza prywatnego age"

tmp=$PWD/.restore-tmp
box=psf-restore-test
cleanup() { rm -rf "$tmp"; docker rm -fv "$box" >/dev/null 2>&1 || true; }
trap cleanup EXIT
cleanup
mkdir "$tmp" "$tmp/data"

name=$(rclone lsf --files-only "$BACKUP_TARGET" | { grep '\.tar\.age$' || true; } | sort | tail -n1)
[ -n "$name" ] || fail "brak kopii w magazynie"
ts=${name%.tar.age}; ts=${ts##*-}
age_h=$(( ($(date +%s) - $(date -d "${ts:0:8} ${ts:9:2}:${ts:11:2}:${ts:13:2}Z" +%s)) / 3600 ))
echo "Najnowsza kopia: $name (sprzed $age_h h)"
[ "$age_h" -le 26 ] || fail "najnowsza kopia jest starsza niż doba"

rclone copyto "$BACKUP_TARGET/$name" "$tmp/$name"
printf '%s\n' "$key" | age -d -i - -o "$tmp/data.tar" "$tmp/$name"
tar xf "$tmp/data.tar" -C "$tmp/data"

# Bez SERVER_KEY wydane aplikacje nie połączą się z odtworzonym serwerem.
server_key=$(grep '^SERVER_KEY=.' .env)
grep -qxF "$server_key" "$tmp/data/.env" || fail "SERVER_KEY w kopii jest inny niż na serwerze"
[ -s "$tmp/data/nakama.yml" ] || fail "w kopii brak nakama.yml"

live=$(docker compose ps -q postgres)
[ -n "$live" ] || fail "baza na serwerze nie działa"
docker run -d --name "$box" --network none --memory 1g --cpus 0.5 --env-file "$tmp/data/.env" \
  -e POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256 -v "$PWD/initdb:/docker-entrypoint-initdb.d:ro" \
  "$(docker inspect --format '{{.Config.Image}}' "$live")" >/dev/null
# Serwer z czasu inicjalizacji słucha tylko na gnieździe, więc 127.0.0.1 odpowiada dopiero po niej.
for _ in $(seq 60); do
  if docker exec "$box" pg_isready -q -h 127.0.0.1 -U nakama -d nakama; then ready=1; break; fi
  sleep 1
done
[ -n "${ready:-}" ] || fail "tymczasowa baza nie wstała"
docker exec -i "$box" pg_restore -U postgres -d nakama --exit-on-error <"$tmp/data/nakama.dump"

count() { docker exec "$1" psql -U postgres -d nakama -v ON_ERROR_STOP=1 -tAc "SELECT count(*) FROM $2"; }
for table in users storage leaderboard_record; do
  copy=$(count "$box" "$table")
  now=$(count "$live" "$table")
  echo "$table: w kopii $copy, teraz na serwerze $now"
  [ "$table" != users ] || [ "$copy" -gt 0 ] || fail "w kopii nie ma żadnego konta"
done
echo "OK: kopia odtwarza się poprawnie"

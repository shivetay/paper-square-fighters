#!/bin/bash
# Stan produkcji co 5 minut do healthchecks.io: wszystko w porządku albo lista problemów. Bez danych graczy i logów.
# Gdy VPS padnie, zgłoszenia ustają i to też jest alarm. Uruchamia go psf-monitor.timer. Opis: deploy/README.md, ADR 0032.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
set -a; . ./monitor.env; set +a
: "${PING_URL:?}"
state=${STATE_DIRECTORY:-/var/lib/psf-monitor}/restarts # licznik restartów z poprzedniego zgłoszenia
proc=${PROC:-/proc}                                     # testy podstawiają własny katalog
db=paper-square-fighters-postgres-1
containers=(paper-square-fighters-nakama-1 "$db" caddy-caddy-1)
host=api.paperfighters.com

check() {
  problems=()
  restarts=
  local name info id count status health before
  for name in "${containers[@]}"; do
    # .ID, nie .Id: przy .Id kontener bez healthchecka (Caddy) daje błąd szablonu.
    info=$(timeout 20 docker inspect -f \
      '{{.ID}} {{.RestartCount}} {{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' "$name" 2>/dev/null) || info=
    read -r id count status health <<<"$info" || true
    if [ "$status" != running ] || [ "$health" = unhealthy ]; then problems+=("$name nie działa"); fi
    [ -n "$id" ] || continue
    restarts+="$id $count"$'\n'
    # Wdrożenie tworzy nowy kontener z licznikiem od zera, więc samo nie włącza alarmu.
    before=$(awk -v id="$id" '$1 == id { print $2 }' "$state" 2>/dev/null) || before=
    if [ "$count" -gt "${before:-0}" ]; then problems+=("$name sam się zrestartował"); fi
  done

  timeout 20 docker exec "$db" psql -U postgres -d nakama -tAc 'SELECT 1' >/dev/null 2>&1 </dev/null \
    || problems+=("baza nie odpowiada")

  local disk
  disk=$(df --output=pcent / | tr -dc '0-9')
  if [ "$disk" -gt 80 ]; then problems+=("dysk zajęty w $disk%"); fi
  awk '/^MemTotal:/ { all = $2 } /^MemAvailable:/ { free = $2 } END { exit !(free * 10 < all) }' "$proc/meminfo" \
    && problems+=("wolne poniżej 10% RAM")
  awk -v cpus="$(nproc)" '{ exit !($3 > cpus * 0.8) }' "$proc/loadavg" \
    && problems+=("procesor zajęty ponad 80% od 15 minut")

  # 1209600 s = 14 dni. Caddy odnawia certyfikat dużo wcześniej.
  timeout 20 openssl s_client -connect "$host:443" -servername "$host" </dev/null 2>/dev/null \
    | openssl x509 -noout -checkend 1209600 >/dev/null 2>&1 \
    || problems+=("certyfikat $host wygasa za mniej niż 14 dni albo nie da się go odczytać")
}

check
if [ ${#problems[@]} -gt 0 ]; then
  sleep "${RETRY_S:-60}" # wdrożenie i chwilowe zacięcie mijają same
  check
fi

if [ ${#problems[@]} -gt 0 ]; then
  report=$(printf '%s\n' "${problems[@]}")
  echo "$report" >&2
  curl -fsS -m 10 --retry 3 -o /dev/null --data-raw "$report" "$PING_URL/fail"
else
  curl -fsS -m 10 --retry 3 -o /dev/null "$PING_URL"
fi
# Dopiero po udanym zgłoszeniu: niewysłana wiadomość o restarcie pójdzie następnym razem.
printf '%s' "$restarts" >"$state"

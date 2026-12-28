#!/bin/bash
# Test alarmów z VPS na sztucznych awariach: polecenia systemu i healthchecks.io są podstawione.
# Uruchamia go CI, działa też w Git Bash: bash deploy/monitoring/test.sh
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
dir=$(mktemp -d)
docker=$(command -v docker || true)
cleanup() {
  [ -z "$docker" ] || "$docker" rm -f psf-monitor-ci >/dev/null 2>&1 || true
  rm -rf "$dir"
}
trap cleanup EXIT
cd "$dir"
fail() { echo "TEST: $*" >&2; exit 1; }

cp "$src/monitor.sh" .
echo 'PING_URL=https://hc.example/abc' >monitor.env
mkdir bin proc state
stub() { { echo '#!/bin/bash'; cat; } >"bin/$1"; chmod +x "bin/$1"; }
# Stan kontenera czyta z pliku o jego nazwie; psql kończy się kodem z pliku sql.
stub docker <<'S'
if [ "$1" = exec ]; then exit "$(cat sql)"; fi
cat "${*: -1}"
S
stub df <<<'printf "Use%%\n %s%%\n" "$(cat disk)"'
stub nproc <<<'echo 2'
stub sleep <<<'if [ -e recover ]; then bash recover; fi'
stub openssl <<<'if [ "$1" = x509 ]; then exit "$(cat cert)"; fi'
# Zapisuje adres i treść zgłoszenia; plik offline udaje brak internetu.
stub curl <<'S'
[ ! -e offline ] || exit 7
echo "${*: -1}" >sent
while [ $# -gt 0 ]; do if [ "$1" = --data-raw ]; then echo "$2" >>sent; fi; shift; done
S

nakama=paper-square-fighters-nakama-1 postgres=paper-square-fighters-postgres-1 caddy=caddy-caddy-1
healthy() {
  rm -f recover offline sent state/*
  echo 'n1 0 running healthy' >$nakama
  echo 'p1 0 running healthy' >$postgres
  echo 'c1 0 running ' >$caddy
  echo 0 >sql; echo 0 >cert; echo 80 >disk
  printf 'MemTotal: 1000 kB\nMemAvailable: 100 kB\n' >proc/meminfo
  echo '9.00 9.00 1.60 1/1 1' >proc/loadavg
}
monitor() { rm -f sent; PATH="$dir/bin:$PATH" STATE_DIRECTORY="$dir/state" PROC="$dir/proc" bash monitor.sh 2>/dev/null; }
ok() { monitor || fail "$1: błąd skryptu"; [ "$(cat sent)" = https://hc.example/abc ] || fail "$1: jest alarm: $(cat sent)"; }
alarm() {
  monitor || fail "$1: błąd skryptu"
  [ "$(cat sent)" = "https://hc.example/abc/fail"$'\n'"$1" ] || fail "oczekiwany alarm „$1”, jest: $(cat sent)"
}

healthy; ok 'zdrowy serwer na granicy progów'
healthy; echo 'n1 0 exited unhealthy' >$nakama; alarm "$nakama nie działa"
healthy; echo 'n1 0 running unhealthy' >$nakama; alarm "$nakama nie działa"
healthy; rm $caddy; alarm "$caddy nie działa"
healthy; echo 1 >sql; alarm 'baza nie odpowiada'
healthy; echo 81 >disk; alarm 'dysk zajęty w 81%'
healthy; printf 'MemTotal: 1000 kB\nMemAvailable: 99 kB\n' >proc/meminfo; alarm 'wolne poniżej 10% RAM'
healthy; echo '0.00 0.00 1.61 1/1 1' >proc/loadavg; alarm 'procesor zajęty ponad 80% od 15 minut'
healthy; echo 1 >cert; alarm 'certyfikat api.paperfighters.com wygasa za mniej niż 14 dni albo nie da się go odczytać'
healthy; echo 81 >disk; echo 1 >sql; alarm $'baza nie odpowiada\ndysk zajęty w 81%'

healthy; echo 'n1 0 exited ' >$nakama; echo "echo 'n2 0 running healthy' >$nakama" >recover
ok 'wdrożenie: nowy kontener wstał przed drugim sprawdzeniem'

healthy; ok 'przed restartem'
echo 'n1 1 running healthy' >$nakama; touch offline
if monitor; then fail 'niewysłane zgłoszenie powinno dać błąd'; fi
rm offline; alarm "$nakama sam się zrestartował"
ok 'ten sam restart zgłasza się raz'
echo 'n1 2 running healthy' >$nakama; alarm "$nakama sam się zrestartował"
echo 'n2 0 running healthy' >$nakama; ok 'nowy kontener liczy od zera'

# Prawdziwy Docker: kontener bez healthchecka, jak Caddy.
if [ -n "$docker" ]; then
  healthy
  "$docker" run -d --name psf-monitor-ci alpine:3 sleep 300 >/dev/null
  { echo '#!/bin/bash'; echo "if [ \"\${*: -1}\" = $caddy ]; then exec $docker \"\${@:1:\$#-1}\" psf-monitor-ci; fi"; sed 1d bin/docker; } >docker2
  mv docker2 bin/docker; chmod +x bin/docker
  ok 'prawdziwy kontener bez healthchecka'
  grep -qE '^[0-9a-f]{64} 0$' state/restarts || fail 'brak prawdziwego kontenera w stanie'
  "$docker" stop -t 0 psf-monitor-ci >/dev/null
  alarm "$caddy nie działa"
else
  echo 'TEST: bez Dockera, pomijam prawdziwy kontener'
fi
echo "TEST: OK"

# Lokalny serwer bez Dockera: przenośny PostgreSQL + Nakama dla Windows w katalogu .local/.
# Użycie (z katalogu głównego repo):  powershell -File server/run-local.ps1
# Pierwsze uruchomienie pobiera ok. 350 MB. Zatrzymanie: Ctrl+C (PostgreSQL zatrzyma się razem z Nakamą).
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$local = Join-Path $root '.local'
$pg = Join-Path $local 'pgsql\bin'
$data = Join-Path $local 'pgdata'
$nakama = Join-Path $local 'nakama\nakama.exe'
$nakamaVersion = '3.43.1'
$pgUrl = 'https://get.enterprisedb.com/postgresql/postgresql-17.7-1-windows-x64-binaries.zip'
New-Item -ItemType Directory -Force $local | Out-Null

if (-not (Test-Path $nakama)) {
  Write-Host "Pobieram Nakamę $nakamaVersion..."
  $tgz = Join-Path $local 'nakama.tar.gz'
  Invoke-WebRequest "https://github.com/heroiclabs/nakama/releases/download/v$nakamaVersion/nakama-$nakamaVersion-windows-amd64.tar.gz" -OutFile $tgz
  New-Item -ItemType Directory -Force (Join-Path $local 'nakama') | Out-Null
  tar -xzf $tgz -C (Join-Path $local 'nakama') nakama.exe
  Remove-Item $tgz
}
if (-not (Test-Path (Join-Path $pg 'postgres.exe'))) {
  Write-Host 'Pobieram PostgreSQL (binaria, bez instalatora)...'
  $zip = Join-Path $local 'pgsql.zip'
  Invoke-WebRequest $pgUrl -OutFile $zip
  Expand-Archive $zip -DestinationPath $local
  Remove-Item $zip
}
if (-not (Test-Path $data)) {
  & (Join-Path $pg 'initdb.exe') -D $data -U postgres -A trust -E UTF8 | Out-Null
}

# Moduł gry
Push-Location (Join-Path $root 'server')
if (-not (Test-Path 'node_modules')) { npm install }
npm run build
Pop-Location

& (Join-Path $pg 'pg_ctl.exe') -D $data -l (Join-Path $local 'postgres.log') -o '-p 5432' -w start
try {
  $exists = & (Join-Path $pg 'psql.exe') -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='nakama'"
  if ("$exists".Trim() -ne '1') { & (Join-Path $pg 'createdb.exe') -U postgres nakama }
  $db = 'postgres@127.0.0.1:5432/nakama'
  & $nakama migrate up --database.address $db
  # Klienci OAuth Web i Android debug, te same co dla serwera testowego w deploy/deploy.sh.
  $google = '57045877168-7jlenjb2qpf63pcn7212k95becpt3u3o', '57045877168-gj12mv8vmaai49pgb1rr4pldg4vp2iss' |
    ForEach-Object { '--google_auth.client_ids', "$_.apps.googleusercontent.com" }
  # Klient na telefonie w tej samej sieci łączy się z IP tego komputera, port 7350.
  & $nakama --name nakama1 --database.address $db --data_dir (Join-Path $local 'nakama-data') `
    --runtime.path (Join-Path $root 'server\build') --runtime.js_entrypoint index.js --logger.level INFO --matchmaker.interval_sec 2 `
    @google --runtime.env GOOGLE_LOGIN=on --runtime.env ENERGY=on
} finally {
  & (Join-Path $pg 'pg_ctl.exe') -D $data -m fast stop
}

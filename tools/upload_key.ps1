# Tworzy klucz wysyłania do Google Play i zapisuje go w sekretach GitHuba (docs/WYDANIE.md).
# Uruchamia właściciel, raz. Hasło wpisuje się ukryte: nie trafia na ekran, do historii ani do listy procesów.
# Klucz powstaje poza repozytorium. Istniejącego klucza skrypt nie nadpisze; użyje go tylko do sekretów.
param([string]$Dir = "$env:USERPROFILE\psf-klucze", [string]$Repo = 'shivetay/paper-square-fighters')
$ErrorActionPreference = 'Stop'
$OutputEncoding = [Text.Encoding]::ASCII # Windows PowerShell mógłby dopisać BOM na początku sekretu

function Read-Password([string]$prompt) {
    $secure = Read-Host $prompt -AsSecureString
    [Net.NetworkCredential]::new('', $secure).Password
}

$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool) {
    $keytool = Get-ChildItem "$env:JAVA_HOME\bin\keytool.exe", "$env:ProgramFiles\Eclipse Adoptium\*\bin\keytool.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName
}
if (-not $keytool) { throw 'Brak keytool. Zainstaluj JDK 17.' }
gh auth status *> $null
if ($LASTEXITCODE -ne 0) { throw 'Najpierw zaloguj się: gh auth login' }

$store = Join-Path $Dir 'psf-upload.jks'
$exists = Test-Path $store
if ($exists) { Write-Host "Klucz już istnieje: $store. Zapiszę tylko sekrety." }
$password = Read-Password 'Hasło klucza (min. 12 znaków, bez polskich liter)'
if ($password -notmatch '^[\x21-\x7e]{12,}$') { throw 'Hasło: min. 12 znaków, bez spacji i polskich liter.' }
if (-not $exists -and $password -cne (Read-Password 'Powtórz hasło')) { throw 'Hasła się różnią.' }

$env:PSF_UPLOAD_PASS = $password
try {
    $ErrorActionPreference = 'Continue' # keytool pisze zwykłe komunikaty na stderr
    if (-not $exists) {
        New-Item -ItemType Directory -Force $Dir | Out-Null
        & $keytool -genkeypair -keystore $store -storetype PKCS12 -alias upload -keyalg RSA -keysize 2048 -validity 10000 `
            -dname 'CN=Paper Square Fighters' -storepass:env PSF_UPLOAD_PASS -keypass:env PSF_UPLOAD_PASS
        if ($LASTEXITCODE -ne 0) { throw 'keytool nie utworzył klucza.' }
    }
    & $keytool -list -keystore $store -alias upload -storepass:env PSF_UPLOAD_PASS | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Hasło nie pasuje do klucza.' }
} finally {
    Remove-Item Env:PSF_UPLOAD_PASS
}

$secrets = [ordered]@{
    ANDROID_UPLOAD_KEYSTORE_BASE64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($store))
    ANDROID_UPLOAD_KEY_ALIAS       = 'upload'
    ANDROID_UPLOAD_KEY_PASSWORD    = $password
}
foreach ($name in $secrets.Keys) {
    $secrets[$name] | gh secret set $name -R $Repo
    if ($LASTEXITCODE -ne 0) { throw "Nie udało się zapisać sekretu $name." }
}
Write-Host "Gotowe. Klucz: $store"
Write-Host 'Zrób teraz kopię tego pliku poza komputerem i zapisz hasło w menedżerze haseł.'

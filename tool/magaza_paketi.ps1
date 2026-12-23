<#
Google Play paketini hazırlar (magaza/YAYIN.md).
İlk çalıştırmada mağaza anahtarını oluşturur, şifreyi siz yazarsınız. Sonra
imzalı paketi derler, imzasını denetler ve magaza/ klasörüne koyar.
#>
param([string]$AnahtarKlasoru = (Join-Path $env:USERPROFILE 'magaza-anahtari'))
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$props = Join-Path $root 'android\key.properties'
$jks = Join-Path $AnahtarKlasoru 'magaza.jks'

function Find-Keytool {
    $candidates = @()
    if ($env:JAVA_HOME) { $candidates += Join-Path $env:JAVA_HOME 'bin\keytool.exe' }
    $command = Get-Command keytool -ErrorAction SilentlyContinue
    if ($command) { $candidates += $command.Source }
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
    throw 'keytool bulunamadı. JAVA_HOME ayarlı mı?'
}

function Read-Plain([string]$text) {
    $secure = Read-Host $text -AsSecureString
    return (New-Object System.Net.NetworkCredential('', $secure)).Password
}

$keytool = Find-Keytool
if (-not (Test-Path $props)) {
    $exists = Test-Path $jks
    if ($exists) {
        Write-Host "Anahtar bulundu: $jks"
        $password = Read-Plain 'Anahtarın şifresi'
    } else {
        Write-Host 'Mağaza anahtarı oluşturulacak. Şifreyi bir yere yazın.'
        Write-Host 'En az 12 karakter, Türkçe harf ve boşluk olmadan.'
        $password = Read-Plain 'Yeni şifre'
        if ($password -cnotmatch '^[\x21-\x7E]{12,}$') { throw 'Şifre en az 12 karakter olmalı, Türkçe harf veya boşluk içermemeli.' }
        if ($password -cne (Read-Plain 'Şifre, bir daha')) { throw 'İki şifre aynı değil. Yeniden çalıştırın.' }
        New-Item -ItemType Directory -Force $AnahtarKlasoru | Out-Null
    }
    # Şifre komut satırında görünmesin diye ortam değişkeninden okunur
    $env:MAGAZA_SIFRE = $password
    try {
        if ($exists) {
            & $keytool -list -keystore $jks -alias magaza -storepass:env MAGAZA_SIFRE | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Şifre bu anahtarı açmıyor.' }
        } else {
            & $keytool -genkeypair -keystore $jks -storetype PKCS12 -alias magaza -keyalg RSA -keysize 4096 -validity 10950 -dname 'CN=Kontak' -storepass:env MAGAZA_SIFRE
            if ($LASTEXITCODE -ne 0) { throw 'Anahtar oluşturulamadı.' }
        }
    } finally { Remove-Item Env:MAGAZA_SIFRE }
    $escaped = $password.Replace('\', '\\')
    $lines = @("storeFile=$($jks.Replace('\', '/'))", "storePassword=$escaped", 'keyAlias=magaza', "keyPassword=$escaped")
    [IO.File]::WriteAllLines($props, $lines)
    Write-Host "Anahtar hazır: $jks"
}

Push-Location $root
try {
    & flutter build appbundle --release
    if ($LASTEXITCODE -ne 0) { throw 'Paket derlenemedi.' }
} finally { Pop-Location }

$aab = Join-Path $root 'build\app\outputs\bundle\release\app-release.aab'
$signer = (& $keytool -printcert -jarfile $aab) -join "`n"
if ($LASTEXITCODE -ne 0 -or $signer -match 'Android Debug' -or $signer -notmatch 'CN=Kontak') {
    throw 'Paket mağaza anahtarıyla imzalanmamış, yüklemeyin.'
}
$version = ((Get-Content (Join-Path $root 'pubspec.yaml')) -match '^version:')[0].Split(':')[1].Trim().Replace('+', '-')
$target = Join-Path $root "magaza\kontak-$version.aab"
Copy-Item $aab $target -Force
Write-Host ''
Write-Host "Play Console'a yüklenecek dosya: $target"
Write-Host "Anahtarı ($jks) ve şifresini bilgisayarın dışında da saklayın."

# Stages a GitHub release for the in-app updater. Run it after:
#   flutter build apk --release --split-per-abi --target-platform android-arm64
#
# It checks the built APK, then writes the renamed APK, app-update.json and the
# notes to build\github_release\<tag>\ and prints the publish command. It never
# builds, publishes or touches the signing key.
#
#   powershell -ExecutionPolicy Bypass -File tool\prepare_release.ps1 -Notes "Short notes"

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Notes,
    [string]$ApkPath
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$repo = 'sadat46/jaamat-time-release'
$packageId = 'com.sadat.jamaattime'
# Certificate of every installed build. Android refuses an update signed by any other.
$signerSha1 = 'ae0d31cad7873271a7b0e11780f05c93fd453685'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Fail([string]$Message) { Write-Host "FAIL: $Message" -ForegroundColor Red; exit 1 }

if (-not $ApkPath) { $ApkPath = Join-Path $root 'build\app\outputs\flutter-apk\app-arm64-v8a-release.apk' }
if (-not (Test-Path -LiteralPath $ApkPath)) { Fail "APK not found: $ApkPath" }

$sdk = $env:ANDROID_HOME
if (-not $sdk) {
    $line = Select-String -Path (Join-Path $root 'android\local.properties') -Pattern '^sdk\.dir=(.*)$'
    $sdk = $line.Matches[0].Groups[1].Value -replace '\\\\', '\' -replace '\\:', ':'
}
$tools = Get-ChildItem (Join-Path $sdk 'build-tools') -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'apksigner.bat') } |
    Sort-Object { [version]($_.Name -replace '[^0-9.].*$', '') } | Select-Object -Last 1
if (-not $tools) { Fail 'Android build-tools not found.' }

# apksigner prints JDK warnings on stderr, which PowerShell 5.1 would treat as errors.
$ErrorActionPreference = 'Continue'
$badging = & (Join-Path $tools.FullName 'aapt2.exe') dump badging $ApkPath 2>$null
$certs = & (Join-Path $tools.FullName 'apksigner.bat') verify --print-certs $ApkPath 2>$null
$signatureValid = $LASTEXITCODE -eq 0
$ErrorActionPreference = 'Stop'

$badgingText = $badging -join "`n"
if ($badgingText -notmatch "package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'") { Fail 'Could not read the APK.' }
$apkPackage = $Matches[1]; $versionCode = [int]$Matches[2]; $versionName = $Matches[3]
if ($badgingText -notmatch "(?:minSdkVersion|sdkVersion):'(\d+)'") { Fail 'Could not read minSdk.' }
$minSdk = [int]$Matches[1]
if ($badgingText -notmatch "native-code: (.*)") { Fail 'The APK declares no ABI.' }
$abis = @([regex]::Matches($Matches[1], "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })

if ($apkPackage -ne $packageId) { Fail "Package is $apkPackage." }
if (-not $signatureValid) { Fail 'The APK signature is invalid.' }
$signers = @([regex]::Matches(($certs -join "`n"), 'SHA-1 digest: ([0-9a-f]{40})') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
if ($signers.Count -ne 1 -or $signers[0] -ne $signerSha1) { Fail "Wrong signer: $($signers -join ', ')" }

# --split-per-abi prefixes the build number: arm64 build 16 has versionCode 2016.
$tag = "$versionName+$($versionCode % 1000)"
$pubspec = (Select-String -Path (Join-Path $root 'pubspec.yaml') -Pattern '^version:\s*(\S+)').Matches[0].Groups[1].Value
if ($pubspec -ne $tag) { Fail "The APK is $tag but pubspec.yaml says $pubspec. Rebuild." }
if ($versionCode -lt 2000) { Fail "versionCode $versionCode has no ABI prefix. Build with --split-per-abi." }

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$latest = (Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -Headers @{ 'User-Agent' = 'release-tool' }).tag_name
# Installs up to 2.0.55 compare only x.y.z, so that has to go up every time.
if ([version]$versionName -le [version]($latest -split '\+')[0]) { Fail "$versionName is not above the published $latest." }

$assetName = "JamaatTime-$tag.apk"
$stage = Join-Path $root "build\github_release\$tag"
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$apk = Join-Path $stage $assetName
Copy-Item -LiteralPath $ApkPath -Destination $apk -Force

$manifest = [ordered]@{
    schemaVersion = 1
    packageId     = $packageId
    versionName   = $versionName
    versionCode   = $versionCode
    minSdk        = $minSdk
    abis          = $abis
    apkAssetName  = $assetName
    sizeBytes     = (Get-Item -LiteralPath $apk).Length
    sha256        = (Get-FileHash -Algorithm SHA256 -LiteralPath $apk).Hash.ToLowerInvariant()
    notes         = $Notes.Trim()
}
# No BOM: the app's JSON parser rejects one.
[System.IO.File]::WriteAllText((Join-Path $stage 'app-update.json'), (ConvertTo-Json $manifest), $utf8)
[System.IO.File]::WriteAllText((Join-Path $stage 'notes.txt'), $Notes.Trim(), $utf8)

Get-Content -LiteralPath (Join-Path $stage 'app-update.json') -Encoding UTF8
Write-Host "Staged $stage (published now: $latest). Attach only this one APK: older versions download the first .apk they find." -ForegroundColor Green
Write-Host "gh release create `"$tag`" --repo $repo --title `"JamaatTime-$tag`" --notes-file `"$stage\notes.txt`" --latest `"$apk`" `"$stage\app-update.json`""

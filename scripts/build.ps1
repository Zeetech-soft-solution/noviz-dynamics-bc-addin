<#
.SYNOPSIS
  Builds the Noviz AI Agent extension for Business Central.

.DESCRIPTION
  One source (app/), two packages:

  -Target AppSource  The marketplace package. Object IDs 73725075..73725124
                     (Microsoft-assigned), affix NVZ, CodeCop + UICop +
                     AppSourceCop. Customers install it from AppSource.
                     Sign it before uploading to Partner Center.

  -Target Private    The same code for a direct upload to one customer's
                     environment (Extension Management > Upload Extension).
                     Business Central accepts uploads only in the per-tenant
                     range 50000..99999, so the IDs are moved to 50100..50149
                     and the package gets its own app ID, so it never clashes
                     with the AppSource package in the same environment.
                     CodeCop + UICop + PerTenantExtensionCop.

  -Version (Private only) sets the package version. Business Central keeps
  every uploaded package by app ID and version, even after it is removed,
  so each changed private package must have a higher version than any
  uploaded before. app.json (the AppSource version) is not changed.

  Output: build/<Target>/<publisher>_<name>_<version>.app

.EXAMPLE
  ./scripts/build.ps1 -Target AppSource
  ./scripts/build.ps1 -Target Private -Version 1.0.0.1
#>
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('AppSource', 'Private')]
    [string]$Target,

    [ValidatePattern('^\d+\.\d+\.\d+\.\d+$')]
    [string]$Version
)

$ErrorActionPreference = 'Stop'

# The private package's own app ID. Fixed, so a newer private build upgrades
# an installed one instead of being a different app.
$PrivateAppId = '66f9b4de-9429-4161-931e-b671ccc8d23c'
$AppSourceFrom = 73725075
$PrivateFrom = 50100
$RangeSize = 50

$repo = Split-Path -Parent $PSScriptRoot
$appDir = Join-Path $repo 'app'
$outDir = Join-Path $repo "build/$Target"

# The AL compiler of the newest AL Language extension in VS Code.
$alExt = Get-ChildItem "$env:USERPROFILE/.vscode/extensions" -Directory -Filter 'ms-dynamics-smb.al-*' |
    Sort-Object { [version]($_.Name -replace '^ms-dynamics-smb\.al-', '') } | Select-Object -Last 1
if (-not $alExt) { throw 'AL Language extension not found in VS Code (ms-dynamics-smb.al-*).' }
$bin = Join-Path $alExt.FullName 'bin'
$alc = Join-Path $bin 'alc.exe'

$packageCache = Join-Path $appDir '.alpackages'
if (-not (Get-ChildItem $packageCache -Filter '*.app' -ErrorAction SilentlyContinue)) {
    throw "No symbols in $packageCache. Open app/ in VS Code and run 'AL: Download Symbols' once."
}

if (Test-Path $outDir) { Remove-Item $outDir -Recurse -Force }
New-Item -ItemType Directory -Force $outDir | Out-Null

if ($Target -eq 'AppSource') {
    if ($Version) { throw 'For AppSource the version is the one in app/app.json; -Version is for the Private package.' }
    $project = $appDir
    $analyzers = @('CodeCop', 'UICop', 'AppSourceCop')
}
else {
    # A copy of app/ with the per-tenant identity; app/ itself is never changed.
    $project = Join-Path ([System.IO.Path]::GetTempPath()) "noviz-bc-private-$([guid]::NewGuid())"
    Copy-Item $appDir $project -Recurse
    Remove-Item (Join-Path $project 'AppSourceCop.json') -ErrorAction SilentlyContinue

    $manifestPath = Join-Path $project 'app.json'
    $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
    $manifest.id = $PrivateAppId
    if ($Version) { $manifest.version = $Version }
    $manifest.idRanges = @([pscustomobject]@{ from = $PrivateFrom; to = $PrivateFrom + $RangeSize - 1 })
    $manifest | ConvertTo-Json -Depth 10 | Set-Content $manifestPath -Encoding utf8

    # Object declarations only ("codeunit 73725075 ..."): same order, per-tenant numbers.
    $pattern = '^(\s*(?:table|tableextension|page|pageextension|codeunit|report|reportextension|query|xmlport|enum|enumextension|permissionset|permissionsetextension)\s+)(\d+)\b'
    Get-ChildItem (Join-Path $project 'src') -Recurse -Filter '*.al' | ForEach-Object {
        $file = $_
        $text = Get-Content $file.FullName -Raw
        $new = [regex]::Replace($text, $pattern, {
                param($m)
                $id = [int]$m.Groups[2].Value
                if ($id -lt $AppSourceFrom -or $id -ge $AppSourceFrom + $RangeSize) { throw "Object ID $id in $($file.Name) is outside the AppSource range." }
                $m.Groups[1].Value + ($id - $AppSourceFrom + $PrivateFrom)
            }, [System.Text.RegularExpressions.RegexOptions]::Multiline)
        if ($new -ne $text) { Set-Content $file.FullName $new -Encoding utf8 -NoNewline }
    }
    $analyzers = @('CodeCop', 'UICop', 'PerTenantExtensionCop')
}

$manifest = Get-Content (Join-Path $project 'app.json') -Raw | ConvertFrom-Json
$outFile = Join-Path $outDir ("{0}_{1}_{2}.app" -f $manifest.publisher, $manifest.name, $manifest.version)

$alcArgs = @("/project:$project", "/packagecachepath:$packageCache", "/out:$outFile")
foreach ($a in $analyzers) { $alcArgs += "/analyzer:$(Join-Path $bin "Microsoft.Dynamics.Nav.$a.dll")" }

& $alc @alcArgs
$exitCode = $LASTEXITCODE
if ($Target -eq 'Private') { Remove-Item $project -Recurse -Force }
if ($exitCode -ne 0 -or -not (Test-Path $outFile)) { throw "Build failed ($Target)." }

Write-Host ""
Write-Host "Built $Target package: $outFile"

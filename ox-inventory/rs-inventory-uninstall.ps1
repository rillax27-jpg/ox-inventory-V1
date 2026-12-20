# Puts the real ox_inventory back (from the newest backup). Stop the server before running this.
$ErrorActionPreference = 'Stop'
$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$target = Join-Path $base 'resources\[ox]\ox_inventory'
$backups = Join-Path $base 'backups'

$backup = Get-ChildItem -LiteralPath $backups -Directory -Filter 'ox_inventory_original_*' -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1
if (-not $backup) { throw 'No ox_inventory backup found in backups\' }

if (Test-Path -LiteralPath $target) {
    $manifest = Get-Content -LiteralPath (Join-Path $target 'fxmanifest.lua') -Raw
    if ($manifest -notmatch "name 'rs-inventory'") { throw 'resources\[ox]\ox_inventory is not rs-inventory, nothing changed.' }
    Remove-Item -LiteralPath $target -Recurse -Force
}

Move-Item -LiteralPath $backup.FullName -Destination $target
Write-Host "ox_inventory is back ($($backup.Name)). Start the server."

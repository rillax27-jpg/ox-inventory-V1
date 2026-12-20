# Installs rs-inventory in place of ox_inventory (keeps a backup of ox_inventory).
# Stop the server before running this.
$ErrorActionPreference = 'Stop'
$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Join-Path $base 'resources\[rs]\rs-inventory'
$target = Join-Path $base 'resources\[ox]\ox_inventory'
$backups = Join-Path $base 'backups'

if (-not (Test-Path -LiteralPath $source)) { throw "rs-inventory not found: $source" }

if (Test-Path -LiteralPath $target) {
    $manifest = Get-Content -LiteralPath (Join-Path $target 'fxmanifest.lua') -Raw
    if ($manifest -match "name 'rs-inventory'") {
        Write-Host 'rs-inventory is already installed. Updating it...'
        Remove-Item -LiteralPath $target -Recurse -Force
    } else {
        New-Item -ItemType Directory -Force $backups | Out-Null
        $backup = Join-Path $backups ('ox_inventory_original_' + (Get-Date -Format 'yyyy-MM-dd_HH-mm'))
        Move-Item -LiteralPath $target -Destination $backup
        Write-Host "ox_inventory saved in: $backup"
    }
}

Copy-Item -LiteralPath $source -Destination $target -Recurse

# The installed copy IS ox_inventory: it does not need to "provide" it
$manifestPath = Join-Path $target 'fxmanifest.lua'
$text = (Get-Content -LiteralPath $manifestPath -Raw) -replace "(?m)^provide 'ox_inventory'\r?\n", ''
[IO.File]::WriteAllText($manifestPath, $text, (New-Object Text.UTF8Encoding($false)))

Write-Host 'rs-inventory installed as resources\[ox]\ox_inventory. Start the server.'

# Repair Linux shell line endings only in the dedicated downloaded checkout.
$ErrorActionPreference = 'Stop'
$sourceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../.local/belenios-src'))
if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot '.git'))) {
    throw 'Clone the dedicated Belenios checkout first.'
}
$shellFiles = git -C $sourceRoot ls-files '*.sh'
if ($LASTEXITCODE -ne 0) { throw 'Cannot enumerate tracked shell scripts.' }
foreach ($relativeFile in $shellFiles) {
    $shellPath = [System.IO.Path]::GetFullPath((Join-Path $sourceRoot $relativeFile))
    if (-not $shellPath.StartsWith($sourceRoot + [System.IO.Path]::DirectorySeparatorChar)) {
        throw 'Source path outside checkout.'
    }
    $shellContent = [System.IO.File]::ReadAllText($shellPath)
    [System.IO.File]::WriteAllText($shellPath, $shellContent.Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding $false))
}

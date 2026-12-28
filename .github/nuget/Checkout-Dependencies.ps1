param([Parameter(Mandatory)][string] $Source, [Parameter(Mandatory)][string] $Package)
. "$PSScriptRoot/Policy.ps1"
$allowed = @{
    'Dreamine.MVVM.Core'     = @('Attributes', 'Locators')
    'Dreamine.MVVM.Generators' = @('Attributes')
    'Dreamine.Hybrid.Wpf'    = @('Hybrid')
    'Dreamine.UI.Wpf.Controls' = @('UI.Abstractions','UI.Wpf','Attributes','Core','Locators','Interfaces','ViewModels')
}
if ([array]::IndexOf([string[]]$catalog.Keys, $Package) -lt 0) { throw 'Unexpected library.' }
$root = (Resolve-Path -LiteralPath $Source).Path
if ((Split-Path $root -Leaf) -cne $catalog[$Package].directory) { throw 'Unexpected project location.' }
$src = Split-Path $root -Parent
$central = Join-Path $root Directory.Packages.props
if ((Test-Path -LiteralPath $central) -and -not (Test-Path -LiteralPath "$src/Directory.Packages.props")) {
    Copy-Item -LiteralPath $central -Destination $src
}
if (-not $allowed.ContainsKey($Package)) { return }
$lock = Get-Content -Raw -LiteralPath "$root/.github/dependencies.json" | ConvertFrom-Json -AsHashtable
if ($lock.Count -ne $allowed[$Package].Count) { throw 'Check the sibling dependency lock.' }
foreach ($name in $allowed[$Package]) {
    $revision = $lock[$name]
    if (-not [regex]::IsMatch([string] $revision, '\A[0-9a-f]{40}\z')) { throw "Missing pinned revision for $name." }
    $repository = if ($name -eq 'Hybrid' -or $name.StartsWith('UI.')) { "Dreamine.$name" } else { "Dreamine.MVVM.$name" }
    $path = Join-Path $src $name
    if (Test-Path -LiteralPath $path) { throw "Existing checkout at $path." }
    git init -q $path
    if ($LASTEXITCODE) { throw "Cannot initialize $name." }
    git -C $path remote add origin "https://github.com/$publisher/$repository.git"
    if ($LASTEXITCODE) { throw "Cannot locate $name." }
    git -C $path fetch --no-tags --depth=1 origin $revision
    if ($LASTEXITCODE) { throw "Cannot fetch pinned revision of $name." }
    git -C $path checkout --detach $revision
    if ($LASTEXITCODE -or (git -C $path rev-parse HEAD) -cne $revision) { throw "Revision mismatch for $name." }
}

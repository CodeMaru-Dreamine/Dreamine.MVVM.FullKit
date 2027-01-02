#requires -Version 7.4
<#
.SYNOPSIS
Generates bilingual documentation and validated KnowledgeQA inputs in a fresh recursive checkout.
.DESCRIPTION
Run after building the test project. Use a separate worktree or disposable clone, never a production web root.
#>
[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path,
    [Parameter(Mandatory)][string]$VirtualEnvironment,
    [string]$ViewerArchive,
    [string]$NodeExecutable = 'node'
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$python = (Resolve-Path -LiteralPath (Join-Path $VirtualEnvironment 'Scripts\python.exe')).Path
$node = (Get-Command $NodeExecutable -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$setup = Join-Path $root '50_SETUP'
$ontology = Join-Path $setup 'Ontology'
$graphs = Join-Path $setup 'UnderstandAnything'
$output = Join-Path $root '.ua'
$website = Join-Path $root '20_SOURCES/000. Project/010. App/Dreamine.Web/wwwroot'
$project = Join-Path $ontology 'SourceAudit/Dreamine.Ontology.SourceAudit.csproj'
$audit = Join-Path $ontology 'SourceAudit/bin/Release/net10.0/Dreamine.Ontology.SourceAudit.dll'
if (Test-Path -Path "$root/10_DOCUMENTS/Doxygen/*/*/*/xml/index.xml" -PathType Leaf) {
    throw 'Use a fresh recursive checkout without generated reference documentation.'
}
foreach ($existing in @($output, "$website/understand")) {
    if (Test-Path -LiteralPath $existing) {
        throw "Use a clean recursive checkout. Existing generated content would be overwritten at $existing."
    }
}

$previous = @($env:PATH,$env:GITHUB_SHA,$env:PYTHONUTF8,$env:PYSTOW_HOME)
try {
    $env:PATH = "$(Split-Path -Parent $node);$env:PATH"
    $env:PYTHONUTF8 = '1'
    $env:GITHUB_SHA = git -C $root rev-parse --verify HEAD
    if ($env:GITHUB_SHA -cnotmatch '^[0-9a-f]{40}$') { throw 'Cannot identify the checkout.' }
    & $node --test "$graphs/tests/Enrich-UnderstandGraph.Tests.mjs"
    & $python -m pip check
    $parameters = @("$graphs/Prepare-Viewer.py", $root)
    if ($ViewerArchive) { $parameters += (Resolve-Path -LiteralPath $ViewerArchive).Path }
    & $python @parameters
    & $python "$graphs/Build-ReferenceDocs.py" $root
    dotnet restore $project --configfile "$ontology/SourceAudit/NuGet.Config" --nologo
    dotnet build $project --configuration Release --no-restore --nologo
    dotnet $audit --scan $root
    foreach ($lang in 'ko','en') {
        & $node "$graphs/Enrich-UnderstandGraph.mjs" $root $lang "$output/knowledge-graph.json" "$output/knowledge-graph.$lang.json"
    }
    & "$ontology/Generate-DreamineOntology.ps1" -RepositoryRoot $root -VirtualEnvironment $VirtualEnvironment
    & "$graphs/Publish-UnderstandDashboard.ps1" -RepositoryRoot $root -NodeExecutable $node
}
finally {
    $env:PATH,$env:GITHUB_SHA,$env:PYTHONUTF8,$env:PYSTOW_HOME = $previous
}

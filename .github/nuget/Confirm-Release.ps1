. "$PSScriptRoot/Policy.ps1"
Assert-Dispatch

function Get-GitHubData([string] $Path) {
    $headers = @{ Accept = 'application/vnd.github+json' }
    if ($env:GH_TOKEN) { $headers.Authorization = "Bearer $env:GH_TOKEN" }
    Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$Path" -MaximumRetryCount 2
}

function Assert-CurrentMain([string] $Repository, [string] $Revision) {
    $main = Get-GitHubData "$Repository/branches/main"
    if ($main.commit.sha -cne $Revision) { throw "$Repository main moved. Revalidate the new revision." }
    $runs = Get-GitHubData "$Repository/actions/workflows/ci.yml/runs?branch=main&event=push&head_sha=$Revision&per_page=1"
    $pulls = Get-GitHubData "$Repository/commits/$Revision/pulls"
    Assert-MergedRun $runs.workflow_runs[0] $pulls $Repository $Revision
    Write-Information -InformationAction Continue "Verified $Repository $Revision with $($runs.workflow_runs[0].html_url)"
}

$id = $env:PACKAGE_ID
$selected = $catalog[$id]
Assert-CurrentMain $orchestrator $env:GITHUB_SHA
Assert-CurrentMain "$publisher/$id" $env:MERGE_SHA
$sonar = 'https://sonarcloud.io/api'
$key = "$($publisher)_$id"
$latest = Invoke-RestMethod "$sonar/project_analyses/search?project=$key&ps=1"
$gate = Invoke-RestMethod "$sonar/qualitygates/project_status?projectKey=$key"
$metrics = Invoke-RestMethod "$sonar/measures/component?component=$key&metricKeys=security_rating,reliability_rating,sqale_rating,coverage,vulnerabilities"
Assert-Quality $latest.analyses[0] $gate.projectStatus $metrics.component.measures $env:MERGE_SHA $selected.coverage

$index = 'https://api.nuget.org/v3-flatcontainer'
$versions = (Invoke-RestMethod "$index/$($id.ToLowerInvariant())/index.json").versions
$stable = @($versions | Where-Object { $_ -match '^\d+\.\d+\.\d+$' } | Sort-Object { [version]$_ })
if ($versions -contains $env:PACKAGE_VERSION -or $stable[-1] -cne $selected.baseline) {
    throw 'Version already exists or NuGet baseline changed. Do not retry a push while indexing.'
}
$listing = Invoke-RestMethod "https://azuresearch-usnc.nuget.org/query?q=packageid:$id&prerelease=false"
$public = @($listing.data | Where-Object { $_.id -ceq $id -and $_.version -ceq $selected.baseline })
if ($public.Count -ne 1 -or $public[0].owners -notcontains 'minsujang') { throw 'Expected NuGet owner not found.' }
foreach ($dep in $selected.dependencies.GetEnumerator()) {
    $versions = (Invoke-RestMethod "$index/$($dep.Key.ToLowerInvariant())/index.json").versions
    if ($versions -notcontains $dep.Value) { throw "Missing public dependency $($dep.Key) $($dep.Value)." }
}

if ($env:OPERATION -eq 'publish') {
    $source = "$orchestrator/actions/runs/$env:SOURCE_RUN"
    $run = Get-GitHubData $source
    $files = Get-GitHubData "$source/artifacts"
    Assert-CandidateRun $run $files.artifacts
    "artifact=$($files.artifacts[0].id)" >> $env:GITHUB_OUTPUT
}
"directory=$($selected.directory)" >> $env:GITHUB_OUTPUT

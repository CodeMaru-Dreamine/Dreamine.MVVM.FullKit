# Offline regression tests for the actual eligibility functions. No authentication or publication.
. "$PSScriptRoot/Policy.ps1"
$script:rejections = 0
function Expect-Rejection([string] $Reason, [scriptblock] $Call) {
    try { & $Call }
    catch {
        Write-Output "BLOCKED $Reason"
        $script:rejections++
        return
    }
    throw "Unexpected eligibility for $Reason."
}

foreach ($id in $catalog.Keys) {
    Assert-Selection $id $catalog[$id].version ('a' * 40)
}
$env:GITHUB_REPOSITORY = $orchestrator
$env:GITHUB_EVENT_NAME = 'workflow_dispatch'
$env:GITHUB_REF = 'refs/heads/main'
$env:GITHUB_RUN_ATTEMPT = '1'
$env:GITHUB_SHA = 'f' * 40
$env:MERGE_SHA = 'a' * 40
$env:PACKAGE_ID = 'Dreamine.MVVM.Interfaces'
$env:PACKAGE_VERSION = $catalog[$env:PACKAGE_ID].version
$env:OPERATION = 'prepare'
$env:PACKAGE_HASH = ''
$env:SYMBOL_HASH = ''
$env:SOURCE_RUN = ''
Assert-Dispatch
Expect-Rejection 'unlisted package' { Assert-Selection 'Dreamine.MVVM.Attributes' '1.0.7' $env:MERGE_SHA }
Expect-Rejection 'multiple packages' { Assert-Selection '*' $env:PACKAGE_VERSION $env:MERGE_SHA }
Expect-Rejection 'prerelease' { Assert-Selection $env:PACKAGE_ID '1.1.0-preview.1' $env:MERGE_SHA }
Expect-Rejection 'case-changed package' { Assert-Selection $env:PACKAGE_ID.ToLowerInvariant() $env:PACKAGE_VERSION $env:MERGE_SHA }
Expect-Rejection 'uppercase revision' { Assert-Selection $env:PACKAGE_ID $env:PACKAGE_VERSION $env:MERGE_SHA.ToUpperInvariant() }
Expect-Rejection 'moving ref' { Assert-Selection $env:PACKAGE_ID $env:PACKAGE_VERSION 'main' }
$env:GITHUB_REF = 'refs/tags/v1.1.0'
Expect-Rejection 'tag dispatch' { Assert-Dispatch }
$env:GITHUB_REF = 'refs/heads/main'
$env:GITHUB_EVENT_NAME = 'push'
Expect-Rejection 'push event' { Assert-Dispatch }
$env:GITHUB_EVENT_NAME = 'workflow_dispatch'
$env:GITHUB_RUN_ATTEMPT = '2'
Expect-Rejection 're-run' { Assert-Dispatch }
$env:GITHUB_RUN_ATTEMPT = '1'
$env:SOURCE_RUN = '12345'
Expect-Rejection 'preparation with artifact' { Assert-Dispatch }
$env:OPERATION = 'publish'
Expect-Rejection 'missing package digest' { Assert-Dispatch }
$env:PACKAGE_HASH = '9' * 64
Expect-Rejection 'missing symbols digest' { Assert-Dispatch }
$env:SYMBOL_HASH = 'b' * 64
Assert-Dispatch
$env:PACKAGE_ID = 'Dreamine.MVVM.Generators'
$env:PACKAGE_VERSION = $catalog[$env:PACKAGE_ID].version
Expect-Rejection 'unexpected analyzer symbols' { Assert-Dispatch }
$env:SYMBOL_HASH = ''
Assert-Dispatch
$env:OPERATION = 'publish-all'
Expect-Rejection 'arbitrary operation' { Assert-Dispatch }
$env:OPERATION = 'publish'
$env:PACKAGE_ID = 'Dreamine.MVVM.Interfaces'
$env:PACKAGE_VERSION = $catalog[$env:PACKAGE_ID].version
$env:SYMBOL_HASH = 'b' * 64
$repo = @{full_name = $orchestrator}
$run = @{
    id = 12345; repository = $repo; head_repository = $repo
    event = 'workflow_dispatch'; head_branch = 'main'; head_sha = $env:GITHUB_SHA
    path = '.github/workflows/ci.yml'; run_attempt = 1; status = 'completed'; conclusion = 'success'
}
$artifact = @{
    id = 98765; expired = $false; workflow_run = @{ id = 12345 }
    name = "candidate-$env:PACKAGE_ID-$env:PACKAGE_VERSION-$env:MERGE_SHA"
}
Assert-CandidateRun $run @($artifact)
Expect-Rejection 'extra artifact' { Assert-CandidateRun $run @($artifact, $artifact) }
$artifact.expired = $true
Expect-Rejection 'expired artifact' { Assert-CandidateRun $run @($artifact) }
$artifact.expired = $false
$run.head_sha = 'd' * 40
Expect-Rejection 'other FullKit revision' { Assert-CandidateRun $run @($artifact) }
$run.head_sha = $env:GITHUB_SHA
$run.event = 'push'
$pull = @{ merged_at = '2026-01-01'; base = @{ repo = $repo; ref = 'main' }; merge_commit_sha = $env:GITHUB_SHA }
Assert-MergedRun $run $pull $orchestrator $env:GITHUB_SHA
Expect-Rejection 'direct push' { Assert-MergedRun $run @() $orchestrator $env:GITHUB_SHA }
$run.conclusion = 'failure'
Expect-Rejection 'CI failure' { Assert-MergedRun $run $pull $orchestrator $env:GITHUB_SHA }
$analysis = @{revision = $env:MERGE_SHA}
$gate = @{status = 'OK'}
$values = @(
    @{ metric = 'security_rating'; value = '1.0' }
    @{ metric = 'reliability_rating'; value = '1.0' }
    @{ metric = 'sqale_rating'; value = '1.0' }
    @{ metric = 'vulnerabilities'; value = '0' }
    @{ metric = 'coverage'; value = '90.1' }
)
Assert-Quality $analysis $gate $values $env:MERGE_SHA 90.1
Expect-Rejection 'coverage regression' { Assert-Quality $analysis $gate $values $env:MERGE_SHA 90.2 }
foreach ($invalid in 'NaN', 'Infinity', '101', '') {
    $values[4].value = $invalid
    Expect-Rejection "invalid coverage [$invalid]" { Assert-Quality $analysis $gate $values $env:MERGE_SHA 90 }
}
$values[4].value = '90.1'
$values[1].value = '2.0'
Expect-Rejection 'rating regression' { Assert-Quality $analysis $gate $values $env:MERGE_SHA 90 }
$values[1].value = '1.0'
Expect-Rejection 'stale analysis' { Assert-Quality $analysis $gate $values $env:GITHUB_SHA 90 }
$gate.status = 'ERROR'
Expect-Rejection 'quality gate failure' { Assert-Quality $analysis $gate $values $env:MERGE_SHA 90 }
$gate.status = 'OK'
$values[3].value = '1'
Expect-Rejection 'vulnerability' { Assert-Quality $analysis $gate $values $env:MERGE_SHA 90 }
"POLICY_OK $script:rejections invalid release cases rejected"

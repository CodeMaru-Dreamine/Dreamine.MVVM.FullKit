# Pure release policy. Keep input checks ahead of all file, GitHub, and NuGet operations.
$ErrorActionPreference = 'Stop'
$catalog = Get-Content -Raw -LiteralPath "$PSScriptRoot/packages.json" | ConvertFrom-Json -AsHashtable
$publisher = 'CodeMaru-Dreamine'
$orchestrator = "$publisher/Dreamine.MVVM.FullKit"

function Assert-Selection([string] $Package, [string] $Version, [string] $Revision) {
    if ([array]::IndexOf([string[]]$catalog.Keys, $Package) -lt 0) { throw 'Package is outside the release list.' }
    if ($Version -cne $catalog[$Package].version) { throw 'Unexpected or non-stable version.' }
    if (-not [regex]::IsMatch($Revision, '\A[0-9a-f]{40}\z')) { throw 'An exact merge SHA is required.' }
}

function Assert-Dispatch {
    Assert-Selection $env:PACKAGE_ID $env:PACKAGE_VERSION $env:MERGE_SHA
    if ($env:GITHUB_REPOSITORY -cne $orchestrator -or $env:GITHUB_REF -cne 'refs/heads/main' -or
        $env:GITHUB_EVENT_NAME -cne 'workflow_dispatch' -or $env:GITHUB_RUN_ATTEMPT -ne '1') {
        throw 'Only a new dispatch of FullKit main is eligible.'
    }

    if ($env:OPERATION -ceq 'prepare') {
        if ($env:SOURCE_RUN -or $env:PACKAGE_HASH -or $env:SYMBOL_HASH) { throw 'Preparation does not accept artifacts.' }
        return
    }
    if ($env:OPERATION -cne 'publish') { throw 'Invalid operation.' }
    Assert-PublicationInputs
}

function Assert-PublicationInputs {
    if ($env:SOURCE_RUN -notmatch '\A[1-9][0-9]{0,18}\z' -or $env:PACKAGE_HASH -notmatch '\A[a-f0-9]{64}\z') {
        throw 'Publication requires a successful preparation run and the verified SHA-256.'
    }
    if ($catalog[$env:PACKAGE_ID].kind -eq 'analyzer') {
        if ($env:SYMBOL_HASH) { throw 'Analyzer symbols are included in the package.' }
    }
    elseif ($env:SYMBOL_HASH -notmatch '\A[a-f0-9]{64}\z') { throw 'Missing symbol package SHA-256.' }
}

function Assert-MergedRun($Run, $Pulls, [string] $Repository, [string] $Revision) {
    if ($Run.repository.full_name -cne $Repository -or $Run.head_repository.full_name -cne $Repository -or
        $Run.head_branch -cne 'main' -or $Run.head_sha -cne $Revision -or
        $Run.event -cne 'push' -or $Run.path -cne '.github/workflows/ci.yml' -or
        $Run.status -cne 'completed' -or $Run.conclusion -cne 'success') {
        throw "No successful main CI for $Repository at $Revision."
    }
    $merged = @($Pulls | Where-Object {
        $_.merged_at -and $_.base.repo.full_name -ceq $Repository -and
        $_.base.ref -ceq 'main' -and $_.merge_commit_sha -ceq $Revision
    })
    if ($merged.Count -ne 1) { throw "Missing or ambiguous merged pull request for $Repository." }
}

function Assert-CandidateRun($Run, $Artifacts) {
    if ($Run.repository.full_name -cne $orchestrator -or $Run.head_repository.full_name -cne $orchestrator -or
        $Run.event -cne 'workflow_dispatch' -or $Run.head_branch -cne 'main' -or $Run.head_sha -cne $env:GITHUB_SHA -or
        $Run.path -cne '.github/workflows/ci.yml' -or $Run.run_attempt -ne 1 -or
        $Run.status -cne 'completed' -or $Run.conclusion -cne 'success' -or
        [string]$Run.id -cne $env:SOURCE_RUN) {
        throw 'Preparation must have succeeded on the same FullKit main SHA.'
    }
    $name = "candidate-$env:PACKAGE_ID-$env:PACKAGE_VERSION-$env:MERGE_SHA"
    if (@($Artifacts).Count -ne 1 -or $Artifacts[0].name -cne $name -or
        $Artifacts[0].expired -ne $false -or [string]$Artifacts[0].workflow_run.id -cne $env:SOURCE_RUN -or
        [string]$Artifacts[0].id -notmatch '\A[1-9][0-9]*\z') {
        throw 'Expected one unexpired candidate bound to the supplied run and library SHA.'
    }
}

function Assert-Quality($Analysis, $Status, $Measures, [string] $Revision, [double] $Minimum) {
    if ($Analysis.revision -cne $Revision -or $Status.status -cne 'OK') { throw 'Quality gate failed or revision mismatch.' }
    $m = @{}
    foreach ($metric in $Measures) { $m[$metric.metric] = $metric.value }
    foreach ($key in 'security_rating', 'reliability_rating', 'sqale_rating') {
        if ([double]$m[$key] -ne 1) { throw "Rating must be A for $key." }
    }
    $coverage = [double]$m['coverage']
    if (-not $m['coverage'] -or -not [double]::IsFinite($coverage) -or $coverage -gt 100 -or $coverage -lt $Minimum) {
        throw "Coverage below $Minimum, invalid or missing."
    }
    if (-not $m.ContainsKey('vulnerabilities') -or $m['vulnerabilities'] -ne '0') { throw 'Review security findings first.' }
}

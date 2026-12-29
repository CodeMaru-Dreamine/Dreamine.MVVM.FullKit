# Pester runs in a separate step with synthetic event fields, no publishing identity.
Describe 'Single-package release contract' {
    BeforeAll {
        $lib = Join-Path $PSScriptRoot '../../20_SOURCES/100. Library'
        $policy = Get-Content "$PSScriptRoot/packages.json" -Raw | ConvertFrom-Json -AsHashtable
        $package = 'Dreamine.MVVM.Interfaces'
        $version = $policy[$package].version
        $kit = 'CodeMaru-Dreamine/Dreamine.MVVM.FullKit'
        $library = 'CodeMaru-Dreamine/Dreamine.MVVM.Core'
    }

    It 'rejects unauthorized dispatches, mismatched artifacts and inadequate quality' {
        $result = & "$PSScriptRoot/Test-Policy.ps1"
        $result[-1] | Should -BeExactly 'POLICY_OK 28 invalid release cases rejected'
        @($result | Where-Object { $_ -like 'BLOCKED *' }).Count | Should -Be 28
    }

    Context 'REST eligibility with synthetic responses' -Tag 'Rest' {
        BeforeAll {
            function Get-RepositoryFixture([uri] $RequestUri) {
                $path = $RequestUri.AbsolutePath
                $repo = if ($path.StartsWith("/repos/$kit/")) { $kit } else { $library }
                $sha = if ($repo -eq $kit) { $env:GITHUB_SHA } else { $env:MERGE_SHA }
                $origin = @{ full_name = $repo }
                $run = @{ id = 123; repository = $origin; head_repository = $origin
                    head_branch = 'main'; head_sha = $sha; path = '.github/workflows/ci.yml'
                    run_attempt = 1; status = 'completed'; conclusion = 'success'; event = 'push' }
                if ($path -like '*/branches/main') {
                    return @{ commit = @{ sha = $(if ($endpoint.current) { $sha } else { 'b' * 40 }) } }
                }
                if ($path -like '*/ci.yml/runs') {
                    $RequestUri | Should -BeLike "*branch=main&event=push&head_sha=$sha&per_page=1"
                    return @{ workflow_runs = @($run) }
                }
                if ($path -like "*/commits/$sha/pulls") {
                    return @{ merged_at = '2026-01-01'; merge_commit_sha = $sha; base = @{ repo = $origin; ref = 'main' } }
                }
                if ($path -like '*/actions/runs/123') {
                    $run.event = 'workflow_dispatch'
                    return $run
                }
                throw 'Unexpected GitHub request'
            }

            function Get-DependencyFixture([string] $RequestPath, [bool] $Available) {
                foreach ($pair in $policy[$env:PACKAGE_ID].dependencies.GetEnumerator()) {
                    if ($RequestPath -eq "/v3-flatcontainer/$($pair.Key)/index.json" -and $Available) {
                        return @{ versions = @($pair.Value) }
                    }
                }
                return @{ versions = @() }
            }
        }

        BeforeEach {
            $env:GH_TOKEN = $null
            $env:GITHUB_REPOSITORY = $kit
            $env:GITHUB_REF = 'refs/heads/main'
            $env:GITHUB_EVENT_NAME = 'workflow_dispatch'
            $env:GITHUB_RUN_ATTEMPT = '1'
            $env:GITHUB_SHA = 'c' * 40
            $env:MERGE_SHA = 'a' * 40
            $env:PACKAGE_ID = 'Dreamine.MVVM.Core'
            $env:PACKAGE_VERSION = $policy[$env:PACKAGE_ID].version
            $env:OPERATION = 'prepare'
            $env:SOURCE_RUN = $env:PACKAGE_HASH = $env:SYMBOL_HASH = ''
            $env:GITHUB_OUTPUT = Join-Path $TestDrive ([guid]::NewGuid().ToString())
            $endpoint = @{ owner = 'minsujang'; available = $true; current = $true; indexed = $false; calls = 0 }
            Mock -CommandName Invoke-RestMethod -MockWith {
                $endpoint.calls++
                $path = $Uri.AbsolutePath
                switch -Wildcard ($path) {
                    '/repos/*/actions/runs/123/artifacts' {
                        return @{ artifacts = @(@{ id = 789; expired = $false; workflow_run = @{ id = 123 }
                            name = "candidate-$env:PACKAGE_ID-$env:PACKAGE_VERSION-$env:MERGE_SHA" }) }
                    }
                    '/repos/*' { return Get-RepositoryFixture $Uri }
                    '/api/project_analyses/search' { return @{ analyses = @(@{ revision = $env:MERGE_SHA }) } }
                    '/api/qualitygates/project_status' { return @{ projectStatus = @{ status = 'OK' } } }
                    '/api/measures/component' {
                        return @{ component = @{ measures = @(
                            foreach ($key in 'security_rating','reliability_rating','sqale_rating') {
                                @{ metric = $key; value = '1.0' }
                            }
                            @{ metric = 'coverage'; value = '97.3' }
                            @{ metric = 'vulnerabilities'; value = '0' }
                        ) } }
                    }
                    '/v3-flatcontainer/dreamine.mvvm.core/index.json' {
                        $stable = $policy[$env:PACKAGE_ID].baseline
                        if ($endpoint.indexed) { return @{ versions = @($stable, $env:PACKAGE_VERSION) } }
                        return @{ versions = @('0.1.0', $stable, '9.9.9-preview.1') }
                    }
                    '/v3-flatcontainer/*' { return Get-DependencyFixture $path $endpoint.available }
                    '/query' {
                        return @{ data = @(@{ id = $env:PACKAGE_ID; version = $policy[$env:PACKAGE_ID].baseline
                            owners = @($endpoint.owner) }) }
                    }
                    default { throw 'Unexpected release endpoint' }
                }
            }
        }

        It 'prepares only the selected directory when both merged jobs and all dependencies match' {
            & "$PSScriptRoot/Confirm-Release.ps1"
            @(Get-Content $env:GITHUB_OUTPUT) | Should -Be @('directory=Core')
            $endpoint.calls | Should -Be 13
        }

        It 'links a single candidate to the expected preparation run without publishing' {
            $env:OPERATION = 'publish'
            $env:SOURCE_RUN = '123'
            $env:PACKAGE_HASH = '9' * 64
            $env:SYMBOL_HASH = 'e' * 64
            & "$PSScriptRoot/Confirm-Release.ps1"
            @(Get-Content $env:GITHUB_OUTPUT) | Should -Be @('artifact=789', 'directory=Core')
        }

        It 'blocks <condition> before emitting an action output' -ForEach @(
            @{ condition = 'moved main'; flag = 'current'; value = $false; reason = '*main moved*' }
            @{ condition = 'wrong owner'; flag = 'owner'; value = 'other'; reason = '*owner not found*' }
            @{ condition = 'missing dependency'; flag = 'available'; value = $false; reason = '*Missing public dependency*' }
            @{ condition = 'duplicate version'; flag = 'indexed'; value = $true; reason = '*Version already exists*' }
        ) {
            $endpoint[$flag] = $value
            { & "$PSScriptRoot/Confirm-Release.ps1" } | Should -Throw -ExpectedMessage $reason
            Test-Path $env:GITHUB_OUTPUT | Should -BeFalse
        }
    }

    It 'preserves absent, empty and set process variables after SDK selection fails' -Tag 'Cache' {
        function Get-MismatchedSdkVersion { '0.0.0' }
        $oldPackages = $env:NUGET_PACKAGES
        $oldCache = $env:NUGET_HTTP_CACHE_PATH
        $oldScratch = $env:NUGET_SCRATCH
        $oldHome = $env:DOTNET_CLI_HOME
        $location = $PWD.Path
        try {
            $env:NUGET_PACKAGES = $null
            $env:NUGET_HTTP_CACHE_PATH = ''
            $empty = $env:NUGET_HTTP_CACHE_PATH
            $env:NUGET_SCRATCH = "$TestDrive/prior"
            $env:DOTNET_CLI_HOME = $null
            $probe = @{
                Package = $package; Version = $version; Sdk = 10
                Work = "$TestDrive/failed consumer"; DotNet = 'Get-MismatchedSdkVersion'
            }
            { & "$PSScriptRoot/Test-Consumer.ps1" @probe } | Should -Throw '*SDK 10 was not selected*'
            $env:NUGET_PACKAGES | Should -BeExactly $null
            $env:NUGET_HTTP_CACHE_PATH | Should -BeExactly $empty
            $env:NUGET_SCRATCH | Should -BeExactly "$TestDrive/prior"
            $env:DOTNET_CLI_HOME | Should -BeExactly $null
            $PWD.Path | Should -BeExactly $location
        }
        finally {
            $env:NUGET_PACKAGES = $oldPackages
            $env:NUGET_HTTP_CACHE_PATH = $oldCache
            $env:NUGET_SCRATCH = $oldScratch
            $env:DOTNET_CLI_HOME = $oldHome
        }
    }

    It 'builds an isolated restore plan for each listed package and restores state after a restore error' {
        function Invoke-RejectedRestore {
            if ($args[0] -ceq '--version') {
                dotnet --version
                return
            }
            $args[0] | Should -BeExactly 'restore'
            $args[1] | Should -BeExactly 'app/Consumer.csproj'
            $args | Should -Contain '--configfile'
            $args | Should -Contain '--no-http-cache'
            throw 'Intentional restore failure.'
        }

        $base = $PWD.Path
        $oldCache = $env:NUGET_PACKAGES
        $feed = New-Item -ItemType Directory "$TestDrive/feeds & archives"
        foreach ($id in $policy.Keys) {
            $entry = $policy[$id]
            $work = "$TestDrive/plan/$id"
            $options = @{
                Package = $id; Version = $entry.version; Sdk = 10; Feed = $feed.FullName
                Work = $work; DotNet = 'Invoke-RejectedRestore'
            }
            { & "$PSScriptRoot/Test-Consumer.ps1" @options } | Should -Throw '*Intentional restore failure*'
            $PWD.Path | Should -BeExactly $base
            $env:NUGET_PACKAGES | Should -BeExactly $oldCache
            $project = [xml](Get-Content -LiteralPath "$work/app/Consumer.csproj" -Raw)
            $refs = @($project.Project.ItemGroup.PackageReference)
            $selected = @($refs | Where-Object Include -CEQ $id)
            $selected.Count | Should -Be 1
            $selected[0].Version | Should -BeExactly "[$($entry.version)]"
            $config = [xml](Get-Content -LiteralPath "$work/NuGet.Config" -Raw)
            $config.configuration.packageSources.add[0].value | Should -BeExactly $feed.FullName
            $settings = $project.Project.PropertyGroup
            $app = Get-Content -LiteralPath "$work/app/Program.cs" -Raw
            $app.Contains($id) | Should -BeTrue
            switch ($entry.kind) {
                'portable' {
                    $settings.TargetFrameworks | Should -BeExactly 'net10.0;netstandard2.1'
                    $refs.Count | Should -Be 1
                }
                'desktop' {
                    $settings.TargetFrameworks | Should -BeExactly 'net10.0-windows'
                    $settings.UseWPF | Should -BeExactly 'true'
                    $refs.Count | Should -Be 1
                }
                'analyzer' {
                    $settings.TargetFrameworks | Should -BeExactly 'net10.0'
                    $refs.Count | Should -Be 3
                    $refs.Include | Should -Contain 'Dreamine.MVVM.Attributes'
                    $refs.Include | Should -Contain 'Dreamine.MVVM.ViewModels'
                    $app | Should -Match 'DreamineProperty'
                    $app | Should -Match 'probe\.Score'
                }
            }
        }
    }

    It 'uses the selected central package versions without overwriting an existing parent' {
        $root = New-Item -ItemType Directory "$TestDrive/central/Interfaces"
        $file = "$root/Directory.Packages.props"
        '<Project><PropertyGroup><ManagePackageVersionsCentrally>true</ManagePackageVersionsCentrally></PropertyGroup></Project>' |
            Set-Content -LiteralPath $file
        $parent = "$TestDrive/central/Directory.Packages.props"
        $checkout = "$PSScriptRoot/Checkout-Dependencies.ps1"
        & $checkout -Source $root.FullName -Package $package
        $hash = (Get-FileHash -LiteralPath $file).Hash
        (Get-FileHash -LiteralPath $parent).Hash | Should -BeExactly $hash
        '<Project/>' | Set-Content -LiteralPath $file
        & $checkout -Source $root.FullName -Package $package
        (Get-FileHash -LiteralPath $parent).Hash | Should -BeExactly $hash
    }

    It 'resolves an exact public sibling and rejects a second checkout in that directory' {
        $source = New-Item -ItemType Directory "$TestDrive/src/Hybrid.Wpf"
        $config = New-Item -ItemType Directory "$source/.github"
        $revision = git -C "$lib/Hybrid" rev-parse HEAD
        $revision | Should -Match '^[0-9a-f]{40}$'
        @{ Hybrid = $revision } | ConvertTo-Json | Set-Content "$config/dependencies.json"
        $checkout = "$PSScriptRoot/Checkout-Dependencies.ps1"
        & $checkout -Source $source -Package Dreamine.Hybrid.Wpf
        git -C "$TestDrive/src/Hybrid" rev-parse HEAD | Should -BeExactly $revision
        { & $checkout -Source $source -Package Dreamine.Hybrid.Wpf } | Should -Throw '*Existing checkout*'
        @{ Hybrid = 'main' } | ConvertTo-Json | Set-Content "$config/dependencies.json"
        { & $checkout -Source $source -Package Dreamine.Hybrid.Wpf } | Should -Throw '*Missing pinned revision*'
        '{}' | Set-Content "$config/dependencies.json"
        { & $checkout -Source $source -Package Dreamine.Hybrid.Wpf } | Should -Throw '*sibling dependency lock*'
    }

    It 'packs a disposable Interfaces fixture, validates its API, runs a clean consumer and detects tampering' {
        $env:OPERATION = 'prepare'
        $root = "$TestDrive/fixture/Interfaces"
        $feed = "$TestDrive/feed"
        $revision = git -C "$lib/Interfaces" rev-parse HEAD
        git clone --quiet --no-hardlinks --no-checkout "$lib/Interfaces" $root
        $LASTEXITCODE | Should -Be 0
        git -C $root checkout --quiet --detach $revision
        $LASTEXITCODE | Should -Be 0
        git -C $root remote set-url origin "https://github.com/CodeMaru-Dreamine/$package.git"
        $LASTEXITCODE | Should -Be 0
        # The superproject can still point at a net8-only release. Build the real
        # checked-out contracts with test-only packaging metadata, never upload this feed.
        $project = "$root/$package.csproj"
        $xml = [xml](Get-Content $project -Raw)
        $properties = $xml.CreateElement('PropertyGroup')
        if ($xml.Project.PropertyGroup.TargetFramework) {
            $target = $xml.SelectSingleNode('/Project/PropertyGroup/TargetFramework')
            $target.ParentNode.RemoveChild($target) | Out-Null
        }
        $overrides = @{
            Version = $version; TargetFrameworks = 'net8.0;netstandard2.1'; LangVersion = '12'
            GenerateDocumentationFile = 'true'; IncludeSymbols = 'true'; SymbolPackageFormat = 'snupkg'
        }
        foreach ($key in $overrides.Keys) {
            $element = $xml.CreateElement($key)
            $element.InnerText = $overrides[$key]
            $properties.AppendChild($element) | Out-Null
        }
        $xml.Project.AppendChild($properties) | Out-Null
        $xml.Save($project)
        & "$PSScriptRoot/Checkout-Dependencies.ps1" -Package $package -Source $root
        $argsForPack = @{ Source = $root; Package = $package; Folder = $feed; Version = $version; Revision = $revision }
        $pack = "$PSScriptRoot/Pack-Candidate.ps1"
        & $pack @argsForPack
        "$feed.validated" | Should -Exist
        { & $pack @argsForPack } | Should -Throw '*output must be fresh*'
        $argsForPack.Revision = '0' * 40
        { & $pack @argsForPack } | Should -Throw '*Build revision changed*'
        $consumer = "$PSScriptRoot/Test-Consumer.ps1"
        $work = "$TestDrive/consumer"
        $originalCache = $env:NUGET_PACKAGES
        $output = & $consumer -Package $package -Version $version -Feed $feed -Work $work -Sdk 10
        $output | Should -Contain "CONSUMER_OK $package $version net10.0"
        $env:NUGET_PACKAGES | Should -BeExactly $originalCache
        { & $consumer -Package $package -Version $version -Work $work -Sdk 10 } | Should -Throw '*empty consumer*'
        $env:OPERATION = 'publish'
        $env:PACKAGE_HASH = (Get-FileHash "$feed/$package.$version.nupkg").Hash
        $env:SYMBOL_HASH = (Get-FileHash "$feed/$package.$version.snupkg").Hash
        $inspect = "$PSScriptRoot/Confirm-Contents.ps1"
        & $inspect $feed $package $version $revision
        # Modify fresh local copies of the actual package and symbols. Check each reason independently.
        $env:OPERATION = 'prepare'
        foreach ($case in 'unexpected', 'privacy', 'floor', 'symbols') {
            $copy = "$TestDrive/check-$case"
            Copy-Item -LiteralPath $feed -Destination $copy -Recurse
            $extension = if ($case -eq 'symbols') { 'snupkg' } else { 'nupkg' }
            $archive = [IO.Compression.ZipFile]::Open("$copy/$package.$version.$extension", 'Update')
            try {
                if ($case -eq 'unexpected') {
                    [void]$archive.CreateEntry('unlisted.txt')
                    $reason = '*Unapproved payload*'
                }
                elseif ($case -eq 'privacy') {
                    $writer = [IO.StreamWriter]::new($archive.GetEntry('README.md').Open())
                    try { $writer.Write('/home/example/localfile') } finally { $writer.Dispose() }
                    $reason = '*personal path*'
                }
                else {
                    $entry = $archive.GetEntry("$package.nuspec")
                    $reader = [IO.StreamReader]::new($entry.Open())
                    try { $data = [xml]$reader.ReadToEnd() } finally { $reader.Dispose() }
                    $metadata = $data.package.metadata
                    if ($case -eq 'symbols') {
                        $metadata.repository.commit = '0' * 40
                        $reason = '*Mismatched symbols*'
                    }
                    else {
                        $group = @($metadata.dependencies.group)[0]
                        $item = $data.CreateElement('dependency', $group.NamespaceURI)
                        $item.SetAttribute('id', 'Unexpected.Dependency')
                        $item.SetAttribute('version', '1.0.0')
                        [void]$group.AppendChild($item)
                        $reason = '*Unexpected dependency floor*'
                    }
                    $stream = $entry.Open()
                    try {
                        $stream.SetLength(0)
                        $data.Save($stream)
                    }
                    finally { $stream.Dispose() }
                }
            }
            finally { $archive.Dispose() }
            { & $inspect $copy $package $version $revision } | Should -Throw $reason
        }
        $env:OPERATION = 'publish'
        $env:PACKAGE_HASH = '0' * 64
        { & $inspect $feed $package $version $revision } | Should -Throw '*checksum mismatch*'
        { & $inspect $feed $package $version ('a' * 40) } | Should -Throw '*source revision*'
        'unapproved' | Set-Content "$feed/other.txt"
        { & $inspect $feed $package $version $revision } | Should -Throw '*Unexpected package files*'
    }
}

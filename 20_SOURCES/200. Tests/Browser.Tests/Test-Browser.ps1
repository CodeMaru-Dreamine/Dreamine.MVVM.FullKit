# Run in a new, offline browser profile. No Node package, driver or live stream is needed.
$ErrorActionPreference = 'Stop'
$chrome = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe") |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $chrome) { throw 'Chrome or Edge required for browser regression tests.' }
$page = [Uri]::new((Join-Path $PSScriptRoot 'Playback.test.html'))
$failed = 0
foreach ($mode in 'web','desktop') {
    $browserProfile = [IO.Directory]::CreateTempSubdirectory('dreamine-browser-')
    try {
        $uri = $page.AbsoluteUri + '?' + $mode
        $start = [Diagnostics.ProcessStartInfo]::new($chrome)
        $start.UseShellExecute = $false
        foreach ($name in @($start.Environment.Keys)) {
            if ($name -match '(?i)(token|secret|password|credential|api_?key)') {
                $null = $start.Environment.Remove($name)
            }
        }
        $start.WindowStyle = 'Hidden'
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        foreach ($arg in '--headless','--disable-gpu','--disable-background-networking','--no-first-run',
                "--user-data-dir=$($browserProfile.FullName)",'--virtual-time-budget=12000','--dump-dom',$uri) {
            $start.ArgumentList.Add($arg)
        }
        $process = [Diagnostics.Process]::Start($start)
        try {
            $output = $process.StandardOutput.ReadToEndAsync()
            $diagnostics = $process.StandardError.ReadToEndAsync()
            if (-not $process.WaitForExit(60000)) {
                $process.Kill($true)
                $null = $process.WaitForExit(5000)
                throw "Browser timeout for $mode."
            }
            $html = $output.GetAwaiter().GetResult()
            $null = $diagnostics.GetAwaiter().GetResult()
            if ($process.ExitCode -or $html -notmatch '<output id="results">([^<]+)</output>') {
                throw "Missing browser result for $mode."
            }
        } finally {
            $process.Dispose()
        }
        $result = [Net.WebUtility]::HtmlDecode($Matches[1]) | ConvertFrom-Json
        if ($result.fatal) { throw $result.fatal }
        $expected = if ($mode -eq 'web') { 15 } else { 14 }
        if ($result.report.Count -ne $expected) { throw "Incomplete test suite for $mode." }
        foreach ($row in $result.report) {
            $row | ConvertTo-Json -Compress
            if ($row.pass -isnot [bool] -or -not $row.pass) { $failed++ }
        }
        if ($result.errors) { Write-Warning "$mode reported $($result.errors) browser error(s)." }
        if ($result.errors -and -not $failed) { throw "Unexpected browser errors for $mode." }
    } finally {
        $folder = (Resolve-Path -LiteralPath $browserProfile.FullName).Path
        if ($folder -eq $browserProfile.FullName -and
            -not (Get-Item -LiteralPath $folder).LinkType -and
            (Split-Path $folder -Parent) -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
            (Split-Path $folder -Leaf) -like 'dreamine-browser-*') {
            Remove-Item -LiteralPath $folder -Recurse -Force
        }
    }
}
if ($failed) { throw "$failed browser regression test(s) failed." }

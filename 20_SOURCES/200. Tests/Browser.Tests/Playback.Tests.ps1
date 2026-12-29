Describe 'Playback recovery and crop overlay' {
    It 'recovers both players and renders the crop grid in an offline browser' {
        $rows = @(& "$PSScriptRoot/Test-Browser.ps1" | ConvertFrom-Json)
        $expected = @('deferred', 'suspend', 'paused', 'low', 'fallback', 'retry',
            'manifest', 'level', 'fragment', 'visibility', 'play-policy',
            'destroy-before-replay', 'failed-restart')
        foreach ($app in 'DreamineVMS.Web', 'DreamineVMS') {
            $expectedEvent = if ($app -eq 'DreamineVMS.Web') { 'stalled' } else { 'waiting' }
            $outcomes = @($rows | Where-Object app -EQ $app)
            $outcomes.Count | Should -Be ($expected.Count + 1)
            Compare-Object ($expected + $expectedEvent) $outcomes.name | Should -BeNullOrEmpty
        }
        $grid = @($rows | Where-Object app -EQ 'WeddingPlatform.Web')
        $grid.Count | Should -Be 1
        $grid[0].name | Should -Be 'crop-grid'
        $grid[0].layers | Should -Be 2
        foreach ($row in $rows) {
            $row.pass | Should -BeTrue -Because "$($row.app) $($row.name) must pass"
        }
    }
}

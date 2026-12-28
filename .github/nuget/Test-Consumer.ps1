param(
    [Parameter(Mandatory)][string] $Package,
    [Parameter(Mandatory)][string] $Version,
    [Parameter(Mandatory)][string] $Work,
    [Parameter(Mandatory)][ValidateSet(8, 9, 10)][int] $Sdk,
    [string] $Feed,
    [string] $DotNet = 'dotnet'
)
. "$PSScriptRoot/Policy.ps1"
$rule = $catalog[$Package]
if (-not $rule -or $rule.version -cne $Version) { throw 'Unknown candidate.' }
if (Test-Path -LiteralPath $Work) { throw 'Use an empty consumer directory.' }
$homePath = (New-Item -ItemType Directory -Path $Work).FullName
if ($Feed) { $Feed = (Resolve-Path -LiteralPath $Feed).Path }
$versions = @{ 8 = '8.0.428'; 9 = '9.0.315'; 10 = '10.0.405' }
$state = @{}
foreach ($key in 'NUGET_PACKAGES', 'NUGET_HTTP_CACHE_PATH', 'NUGET_SCRATCH', 'DOTNET_CLI_HOME') {
    $state[$key] = [Environment]::GetEnvironmentVariable($key)
    [Environment]::SetEnvironmentVariable($key, "$homePath/$key", 'Process')
}

function Invoke-ConsumerBuild {
    & $DotNet @args
    if ($LASTEXITCODE) { throw "Consumer command failed with code $LASTEXITCODE." }
}

Push-Location $homePath
try {
    @{ sdk = @{ version = $versions[$Sdk]; rollForward = 'disable'; allowPrerelease = $false } } |
        ConvertTo-Json | Set-Content global.json
    $actual = & $DotNet --version
    if ($LASTEXITCODE -or $actual -cne $versions[$Sdk]) { throw "SDK $Sdk was not selected." }
    $runtime = "net$Sdk.0"
    $extra = ''
    $head = ''
    $tail = ''
    $useWpf = ''
    $targets = $runtime
    if ($rule.kind -eq 'portable') { $targets += ';netstandard2.1' }
    if ($rule.kind -eq 'desktop') {
        $runtime += '-windows'
        $targets = $runtime
        $useWpf = '<UseWPF>true</UseWPF>'
    }
    if ($rule.kind -eq 'analyzer') {
        $extra = '<PackageReference Include="Dreamine.MVVM.Attributes" Version="[1.0.7]" />
                  <PackageReference Include="Dreamine.MVVM.ViewModels" Version="[1.0.5]" />'
        $head = ': Dreamine.MVVM.ViewModels.ViewModelBase'
        $tail = '[Dreamine.MVVM.Attributes.DreamineProperty] private int _score;'
    }
    $body = switch ($rule.directory) {
        'Interfaces' {
            $tail = 'private sealed class Signal : Dreamine.MVVM.Interfaces.Events.IEventBase { }'
            'Dreamine.MVVM.Interfaces.Events.IEventBase signal = new Signal();
             if (signal.GetType() != typeof(Signal)) throw new InvalidOperationException();'
        }
        'ViewModels' {
            'int value = 0;
             var command = new Dreamine.MVVM.ViewModels.RelayCommand<int>(n => value += n, n => n > 0);
             command.Execute(-1);
             command.Execute(7);
             if (value != 7) throw new InvalidOperationException();'
        }
        'Locators' {
            'var views = Dreamine.MVVM.Locators.ViewNamingConvention.GetViewTypeNameCandidates("Demo.ViewModels.OrderViewModel");
             if (views.Length == 0) throw new InvalidOperationException();'
        }
        'Core' {
            'var one = new object();
             Dreamine.MVVM.Core.DMContainer.RegisterSingleton<object>(one);
             if (!ReferenceEquals(one, Dreamine.MVVM.Core.DMContainer.Resolve<object>())) throw new InvalidOperationException();
             Dreamine.MVVM.Core.DMContainer.Reset();'
        }
        'Generators' {
            'var probe = new Probe();
             int hits = 0;
             probe.PropertyChanged += (_, e) => { if (e.PropertyName == nameof(Score)) hits++; };
             probe.Score = 7;
             if (probe.Score != 7 || hits != 1) throw new InvalidOperationException();'
        }
        'Hybrid.Wpf' {
            'Action<Microsoft.Extensions.Hosting.IHost> start =
                 Dreamine.Hybrid.Wpf.Hosting.DreamineWpfHostExtensions.RunDreamineWpfApp<System.Windows.Application>;
             if (start.Method.DeclaringType != typeof(Dreamine.Hybrid.Wpf.Hosting.DreamineWpfHostExtensions))
                 throw new InvalidOperationException();'
        }
        'UI.Wpf.Controls' {
            'var vm = new object();
             Dreamine.UI.Wpf.Controls.ViewRegion.ViewSwitcher.RegisterViewModel("Probe", vm);
             if (!Dreamine.UI.Wpf.Controls.ViewRegion.ViewSwitcher.UnregisterViewModel("Probe", vm))
                 throw new InvalidOperationException();'
        }
        default { throw 'No appropriate smoke test.' }
    }

    $local = if ($Feed) {
        '<add key="candidate" value="' + [Security.SecurityElement]::Escape($Feed) + '"/>'
    }
    "<configuration><packageSources><clear/>$local<add key='nuget.org' value='https://api.nuget.org/v3/index.json'/></packageSources></configuration>" |
        Set-Content NuGet.Config
    # Keep NuGet caches and generated sources out of the project's default items.
    New-Item -ItemType Directory app | Out-Null
    @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFrameworks>$targets</TargetFrameworks>
    <OutputType Condition="'`$(TargetFramework)' == '$runtime'">Exe</OutputType>
    $useWpf
    <Nullable>enable</Nullable>
    <EmitCompilerGeneratedFiles>true</EmitCompilerGeneratedFiles>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="$Package" Version="[$Version]" />
    $extra
  </ItemGroup>
</Project>
"@ | Set-Content app/Consumer.csproj
    @"
using System;
internal partial class Probe $head
{
    $tail
    [STAThread]
    private static void Main()
    {
        $body
        Console.WriteLine("CONSUMER_OK $Package $Version $runtime");
    }
}
"@ | Set-Content app/Program.cs
    $noCache = if ($Sdk -eq 8) { '--no-cache' } else { '--no-http-cache' }
    Invoke-ConsumerBuild restore app/Consumer.csproj --configfile NuGet.Config $noCache
    Invoke-ConsumerBuild build app/Consumer.csproj --no-restore -c Release -warnaserror
    Invoke-ConsumerBuild run --project app/Consumer.csproj --no-build -c Release -f $runtime
    $assets = Get-Content app/obj/project.assets.json -Raw | ConvertFrom-Json -AsHashtable
    if (-not $assets.libraries.Contains("$Package/$Version") -or
        ($assets.libraries.Values | Where-Object { $_.type -eq 'project' })) { throw 'Unexpected restore graph.' }
    if ($Feed) {
        $leaf = "$Package.$Version.nupkg"
        $cached = Join-Path $env:NUGET_PACKAGES "$Package/$Version/$leaf".ToLowerInvariant()
        if ((Get-FileHash -LiteralPath "$Feed/$leaf").Hash -ne (Get-FileHash -LiteralPath $cached).Hash) {
            throw 'The consumed package was not the validated artifact.'
        }
    }
}
finally {
    Pop-Location
    foreach ($key in $state.Keys) {
        # Passing PowerShell $null to a .NET string parameter can leave an empty variable.
        if ($null -eq $state[$key]) {
            [Environment]::SetEnvironmentVariable($key, [NullString]::Value, 'Process')
        }
        else {
            [Environment]::SetEnvironmentVariable($key, $state[$key], 'Process')
        }
    }
}

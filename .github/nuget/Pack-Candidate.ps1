param(
    [Parameter(Mandatory)][string] $Source,
    [Parameter(Mandatory)][string] $Folder,
    [Parameter(Mandatory)][string] $Package,
    [Parameter(Mandatory)][string] $Version,
    [Parameter(Mandatory)][string] $Revision
)
. "$PSScriptRoot/Policy.ps1"
Assert-Selection $Package $Version $Revision
$rule = $catalog[$Package]
$project = Join-Path $Source "$Package.csproj"
$commit = git -C $Source rev-parse HEAD
if ($LASTEXITCODE -or $commit -cne $Revision) { throw 'Build revision changed.' }
if ((dotnet --version) -cne '10.0.405') { throw 'Build using stable .NET SDK 10.0.405.' }
if (Test-Path -LiteralPath $Folder) { throw 'Package output must be fresh.' }
$folderPath = (New-Item -ItemType Directory -Path $Folder).FullName
$common = @('-p:GeneratePackageOnBuild=false', '-p:ContinuousIntegrationBuild=true', '-m:1')
if ($rule.kind -ne 'analyzer') {
    # Do not pass a global baseline version to referenced projects.
    $guard = "$folderPath.validation.targets"
    @"
<Project>
  <PropertyGroup Condition="'`$(MSBuildProjectName)' == '$Package'">
    <EnablePackageValidation>true</EnablePackageValidation>
    <PackageValidationBaselineVersion>$($rule.baseline)</PackageValidationBaselineVersion>
  </PropertyGroup>
  <Target Name="RequireValidatedBaseline" AfterTargets="RunPackageValidation"
          Condition="'`$(MSBuildProjectName)' == '$Package'">
    <Error Condition="!Exists('`$(PackageValidationBaselinePath)')" Text="No baseline package." />
    <Touch Files="$folderPath.validated" AlwaysCreate="true" />
  </Target>
</Project>
"@ | Set-Content -LiteralPath $guard
    if (Test-Path -LiteralPath "$folderPath.validated") { throw 'Stale validation marker.' }
    $common += "-p:CustomAfterMicrosoftCommonTargets=$guard"
    $common += "-p:CustomAfterMicrosoftCommonCrossTargetingTargets=$guard"
}
dotnet restore $project @common
if ($LASTEXITCODE) { throw 'Package restore failed.' }
dotnet build $project -c Release --no-restore @common
if ($LASTEXITCODE) { throw 'Multi-target build failed.' }
dotnet pack $project -c Release --no-restore --no-build --output $folderPath @common
if ($LASTEXITCODE) { throw 'Pack or API check failed.' }
if ($rule.kind -ne 'analyzer' -and -not (Test-Path -LiteralPath "$folderPath.validated")) {
    throw 'Package validation did not execute.'
}
& "$PSScriptRoot/Confirm-Contents.ps1" -Folder $folderPath -Package $Package -Version $Version -Revision $Revision

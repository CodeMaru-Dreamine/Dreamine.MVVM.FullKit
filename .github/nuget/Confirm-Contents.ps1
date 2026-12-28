param(
    [Parameter(Mandatory)][string] $Folder,
    [Parameter(Mandatory)][string] $Package,
    [Parameter(Mandatory)][string] $Version,
    [Parameter(Mandatory)][string] $Revision
)
. "$PSScriptRoot/Policy.ps1"
Assert-Selection $Package $Version $Revision
$rule = $catalog[$Package]
$prefix = "$Package.$Version"
$expected = @("$prefix.nupkg")
if ($rule.kind -ne 'analyzer') { $expected += "$prefix.snupkg" }
$files = @(Get-ChildItem -LiteralPath $Folder -Force)
if ($files.Count -ne $expected.Count -or ($files | Where-Object { $_.PSIsContainer -or $_.LinkType -or [array]::IndexOf($expected, $_.Name) -lt 0 })) {
    throw 'Unexpected package files.'
}

function Get-AssetText($Entry) {
    $reader = [IO.StreamReader]::new($Entry.Open())
    try { $reader.ReadToEnd() } finally { $reader.Dispose() }
}

function Assert-PackageMetadata($Metadata) {
    if ($Metadata.id -cne $Package -or $Metadata.version -cne $Version -or
        $Metadata.repository.url -cne "https://github.com/$publisher/$Package" -or
        $Metadata.repository.commit -cne $Revision -or $Metadata.license.InnerText -cne 'MIT' -or
        $Metadata.readme -cne 'README.md' -or $Metadata.icon -cne 'icon.png') {
        throw 'Unexpected package metadata or source revision.'
    }
    $groups = @($Metadata.dependencies.group)
    $frameworks = switch ($rule.kind) {
        'portable' { 'net8.0'; '.NETStandard2.1' }
        'desktop' { 'net8.0-windows7.0' }
        'analyzer' { '.NETStandard2.0' }
    }
    if ($groups.Count -ne @($frameworks).Count -or $Metadata.dependencies.dependency) { throw 'Unexpected dependency groups.' }
    foreach ($tfm in $frameworks) {
        $matching = @($groups | Where-Object targetFramework -CEQ $tfm)
        if ($matching.Count -ne 1) { throw "Missing or duplicate $tfm group." }
        $declared = @($matching[0].dependency | Where-Object { $_ })
        $wanted = @($rule.dependencies.Keys | ForEach-Object { "$_@$($rule.dependencies[$_])" })
        $actual = @($declared | ForEach-Object { "$($_.id)@$($_.version)" })
        if ($actual.Count -ne $wanted.Count -or ($wanted | Where-Object { [array]::IndexOf($actual, $_) -lt 0 })) {
            throw "Unexpected dependency floor for $tfm."
        }
    }
}

$paths = switch ($rule.kind) {
    'portable' { 'lib/net8.0'; 'lib/netstandard2.1' }
    'desktop' { 'lib/net8.0-windows7.0' }
    'analyzer' { 'analyzers/dotnet/cs' }
}
foreach ($file in $files) {
    $symbol = $file.Extension -ceq '.snupkg'
    $assets = @("$Package.nuspec", '_rels/.rels', '[Content_Types].xml')
    if (-not $symbol) { $assets += @('README.md', 'icon.png') }
    foreach ($path in $paths) {
        if (-not $symbol) { $assets += @("$path/$Package.dll", "$path/$Package.xml") }
        if ($symbol -or $rule.kind -eq 'analyzer') { $assets += "$path/$Package.pdb" }
    }
    $zip = [IO.Compression.ZipFile]::OpenRead($file.FullName)
    try {
        $names = @($zip.Entries.FullName)
        if (($names | Sort-Object -Unique).Count -ne $names.Count) { throw 'Duplicate entries.' }
        foreach ($asset in $assets) {
            if ([array]::IndexOf($names, $asset) -lt 0 -or $zip.GetEntry($asset).Length -eq 0) { throw "Missing or empty $asset." }
        }
        foreach ($entry in $zip.Entries) {
            if ([array]::IndexOf($assets, $entry.FullName) -lt 0 -and
                -not [regex]::IsMatch($entry.FullName, '\A(package/services/metadata/core-properties/nuget\.psmdcp|README_(ko|KO)\.md)\z')) {
                throw 'Unapproved payload.'
            }
            if ($entry.Length -gt 16MB) { throw 'Unexpected asset size.' }
            $text = Get-AssetText $entry
            if ($text -match '(?i)[a-z]:[\\/](users|work|dreaminesafep01)[\\/]|/home/[a-z0-9._-]+/|-----BEGIN [A-Z ]*PRIVATE KEY-----|gh[pousr]_[a-zA-Z0-9]{30,}|oy2[a-z0-9]{40,}') {
                throw 'Potential personal path or secret. Review the local package.'
            }
        }
        $xml = [xml](Get-AssetText $zip.GetEntry("$Package.nuspec"))
        if ($symbol) {
            if ($xml.package.metadata.id -cne $Package -or $xml.package.metadata.version -cne $Version -or
                $xml.package.metadata.repository.commit -cne $Revision) { throw 'Mismatched symbols.' }
        }
        else { Assert-PackageMetadata $xml.package.metadata }
    }
    finally { $zip.Dispose() }
    $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
    "$hash  $($file.Name)"
    if ($env:OPERATION -ceq 'publish') {
        $approved = if ($symbol) { $env:SYMBOL_HASH } else { $env:PACKAGE_HASH }
        if ($approved -ne $hash) { throw 'Candidate checksum mismatch.' }
    }
}

# Imitates the parts of Chocolatey-AU 1.0.0's Update-Package that update.ps1 relies on, in the same
# order: au_GetLatest, the version comparison, au_BeforeUpdate, au_SearchReplace, then saving the
# in-memory nuspec over the file. Called from a module, as the real one is, so update.ps1's global
# au_ functions see the same scopes they would under AU.

function Update-Package {
    [CmdletBinding()]
    param (
        [ValidateSet('all', '32', '64', 'none')]
        [string] $ChecksumFor = 'all',

        [switch] $NoCheckChocoVersion,

        [switch] $Force
    )

    $global:StubAUCall = $PSBoundParameters

    $path = (Get-Location).ProviderPath
    $name = Split-Path -Path $path -Leaf
    $nuspecPath = Join-Path $path "$name.nuspec"
    $nuspecXml = New-Object -TypeName System.Xml.XmlDocument
    $nuspecXml.Load($nuspecPath)
    $package = [pscustomobject] @{ Name = $name; Path = $path; NuspecXml = $nuspecXml; Updated = $false }

    $global:Latest = @{ PackageName = $name }
    $latest = au_GetLatest
    foreach ($key in $latest.Keys) {
        $global:Latest[$key] = $latest[$key]
    }

    if ([version] $global:Latest.Version -le [version] $nuspecXml.package.metadata.version -and -not $Force) {
        return $package
    }

    au_BeforeUpdate $package
    $replacements = au_SearchReplace
    if ($replacements.Count) {
        throw 'The stub does not apply au_SearchReplace patterns.'
    }

    $nuspecXml.package.metadata.version = [string] $global:Latest.Version
    $nuspecXml.Save($nuspecPath)
    $package.Updated = $true
    $package
}

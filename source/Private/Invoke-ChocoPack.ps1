function Invoke-ChocoPack {
    <#
    .SYNOPSIS
        Packs a package folder's nuspec into a .nupkg and returns it.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param (
        # The .nuspec to pack
        [Parameter(Mandatory)]
        [string] $NuspecPath,

        # The folder to write the .nupkg to
        [Parameter(Mandatory)]
        [string] $OutputPath
    )

    $nuspec = [xml] [System.IO.File]::ReadAllText($NuspecPath)
    $id = $nuspec.package.metadata.id
    $version = $nuspec.package.metadata.version

    $null = Invoke-Choco -ArgumentList 'pack', $NuspecPath, '--out', $OutputPath

    $nupkg = Join-Path $OutputPath "$id.$version.nupkg"
    if (-not (Test-Path -LiteralPath $nupkg)) {
        throw "choco pack reported success but $nupkg was not written."
    }
    Get-Item -LiteralPath $nupkg
}

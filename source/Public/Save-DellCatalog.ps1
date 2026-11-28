function Save-DellCatalog {
    <#
    .SYNOPSIS
        Downloads, verifies and extracts Dell's driver pack catalog.

    .DESCRIPTION
        Downloads DriverPackCatalog.cab over HTTPS, refuses it unless it carries a valid Dell
        Authenticode signature, and extracts DriverPackCatalog.xml. A copy younger than -MaxAge
        is reused, so a pipeline of commands downloads the 3 MB catalog once.

    .EXAMPLE
        Save-DellCatalog

        Returns the cached catalog XML, downloading a fresh one when the cache is a day old.

    .EXAMPLE
        Save-DellCatalog -Path D:\DellCache -Force

        Downloads the catalog into D:\DellCache even if a recent copy is there.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.FileInfo])]
    param (
        # The catalog to download
        [uri] $Uri = $script:DriverPackCatalogUri,

        # The folder to keep the catalog in
        [string] $Path = $script:CacheRoot,

        # How old a cached catalog may be before it is downloaded again
        [timespan] $MaxAge = (New-TimeSpan -Days 1),

        # Download even if a recent copy is cached
        [switch] $Force
    )

    $cabName = Split-Path -Path $Uri.AbsolutePath -Leaf
    $cabPath = Join-Path $Path $cabName
    $xmlFolder = Join-Path $Path ([System.IO.Path]::GetFileNameWithoutExtension($cabName))
    $xmlPath = Join-Path $xmlFolder ([System.IO.Path]::ChangeExtension($cabName, '.xml'))

    $cached = Get-Item -LiteralPath $xmlPath -ErrorAction SilentlyContinue
    if (-not $Force -and $cached -and ((Get-Date) - $cached.LastWriteTime) -lt $MaxAge) {
        Write-Verbose "Using the cached catalog at $xmlPath"
        return $cached
    }

    if (-not $PSCmdlet.ShouldProcess($Uri, "Download the catalog to $Path")) {
        return
    }

    $null = New-Item -Path $Path -ItemType Directory -Force
    $partial = "$cabPath.partial"
    Invoke-DellDownload -Uri $Uri -OutFile $partial

    try {
        # Before expanding: never read an XML Dell did not sign
        Assert-DellSignature -Path $partial
    }
    catch {
        Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        throw
    }
    Move-Item -LiteralPath $partial -Destination $cabPath -Force

    # A fresh folder: expand.exe writes nothing when the target already holds a same-named file
    if (Test-Path -LiteralPath $xmlFolder) {
        Remove-Item -LiteralPath $xmlFolder -Recurse -Force
    }
    $null = New-Item -Path $xmlFolder -ItemType Directory
    Invoke-Expand -Path $cabPath -Destination $xmlFolder

    $xml = Get-Item -LiteralPath $xmlPath -ErrorAction SilentlyContinue
    if (-not $xml) {
        throw "$cabName did not contain $(Split-Path -Path $xmlPath -Leaf)."
    }
    $xml
}

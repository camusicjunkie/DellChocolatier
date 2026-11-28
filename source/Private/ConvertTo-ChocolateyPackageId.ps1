function ConvertTo-ChocolateyPackageId {
    <#
    .SYNOPSIS
        Builds a lowercase, hyphen-separated Chocolatey package ID from words.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        # The parts of the ID, such as dell, Latitude 5550, win11 and driverpack
        [Parameter(Mandatory)]
        [string[]] $Part
    )

    # Chocolatey's naming guidance: lowercase, words separated by hyphens rather than dots
    $id = (($Part -join '-').ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if (-not $id) {
        throw "Cannot build a package ID from '$($Part -join ' ')'."
    }
    $id
}

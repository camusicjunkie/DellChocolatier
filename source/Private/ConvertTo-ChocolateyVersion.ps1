function ConvertTo-ChocolateyVersion {
    <#
    .SYNOPSIS
        Maps a Dell driver pack version to a Chocolatey package version.

    .DESCRIPTION
        Dell versions a pack as vendorVersion plus a revision letter and number, such as 1.0 and
        A13. The revision becomes the next segment, so 1.0 A13 is 1.0.13 and later revisions sort
        higher.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        # The catalog's vendorVersion, such as 1.0
        [Parameter(Mandatory)]
        [string] $VendorVersion,

        # The catalog's dellVersion, such as A13
        [Parameter(Mandatory)]
        [string] $DellVersion
    )

    if ($VendorVersion -notmatch '^\d+(\.\d+){0,2}$') {
        throw "Cannot map vendorVersion '$VendorVersion' to a package version."
    }
    if ($DellVersion -notmatch '^[A-Za-z](\d+)$') {
        throw "Cannot map dellVersion '$DellVersion' to a package version."
    }
    $revision = [int] $Matches[1]

    $segments = @($VendorVersion -split '\.')
    if ($segments.Count -eq 1) {
        $segments += '0'
    }

    (@($segments | ForEach-Object { [int] $_ }) + $revision) -join '.'
}

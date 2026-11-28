function Assert-FileHash {
    <#
    .SYNOPSIS
        Throws unless a file's SHA256 matches the expected hash.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        # The file to check
        [Parameter(Mandatory)]
        [string] $Path,

        # The SHA256 the Dell catalog lists for it
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Sha256
    )

    # Fail closed: a pack with no published hash cannot be verified, so it is not trusted
    if (-not $Sha256) {
        throw "No SHA256 to verify $Path against."
    }

    $actual = (Get-FileHash -Path $Path -Algorithm SHA256).Hash
    if ($actual -ne $Sha256) {
        throw "SHA256 mismatch for ${Path}: expected $Sha256, got $actual."
    }
}

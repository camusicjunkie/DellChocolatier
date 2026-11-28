function Assert-DellSignature {
    <#
    .SYNOPSIS
        Throws unless a file carries a valid Authenticode signature from Dell.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        # The signed .cab or .exe
        [Parameter(Mandatory)]
        [string] $Path
    )

    $signature = Get-AuthenticodeSignature -FilePath $Path

    if ($signature.Status -ne 'Valid') {
        throw "$Path is not validly signed: $($signature.Status). $($signature.StatusMessage)"
    }

    $subject = $signature.SignerCertificate.Subject
    if ($subject -notmatch $script:DellSignerPattern) {
        throw "$Path is signed, but not by Dell: $subject"
    }
}

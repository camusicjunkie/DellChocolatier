function Invoke-DellPackExtract {
    <#
    .SYNOPSIS
        Extracts a Dell driver pack EXE without installing anything.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param (
        # The driver pack .exe, already checked for Dell's signature
        [Parameter(Mandatory)]
        [string] $Path,

        # The folder to extract into
        [Parameter(Mandatory)]
        [string] $Destination
    )

    # Pack EXEs are Dell Update Packages: /s is silent and /e extracts instead of installing
    $processParams = @{
        FilePath     = $Path
        ArgumentList = "/s /e=`"$Destination`""
        Wait         = $true
        PassThru     = $true
        NoNewWindow  = $true
    }
    (Start-Process @processParams).ExitCode
}

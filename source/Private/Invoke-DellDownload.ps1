function Invoke-DellDownload {
    <#
    .SYNOPSIS
        Downloads a file over HTTPS, retrying transient failures.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        # The file to download; must be https
        [Parameter(Mandatory)]
        [uri] $Uri,

        # Where to save it
        [Parameter(Mandatory)]
        [string] $OutFile,

        # Attempts before giving up
        [ValidateRange(1, 10)]
        [int] $RetryCount = 3
    )

    if ($Uri.Scheme -ne 'https') {
        throw "Refusing to download over $($Uri.Scheme): $Uri"
    }

    # Windows PowerShell 5.1 may not offer TLS 1.2 by default, which downloads.dell.com requires
    if ($PSVersionTable.PSEdition -ne 'Core') {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor
            [System.Net.SecurityProtocolType]::Tls12
    }

    # The progress bar slows Invoke-WebRequest on 5.1 by an order of magnitude on multi-GB packs
    $ProgressPreference = 'SilentlyContinue'

    $requestParams = @{
        Uri             = $Uri
        OutFile         = $OutFile
        UseBasicParsing = $true
        ErrorAction     = 'Stop'
    }

    for ($attempt = 1; $attempt -le $RetryCount; $attempt++) {
        try {
            Invoke-WebRequest @requestParams
            return
        }
        catch {
            if ($attempt -eq $RetryCount) {
                throw "Download of $Uri failed after $RetryCount attempt(s): $($_.Exception.Message)"
            }
            Write-Verbose "Attempt $attempt to download $Uri failed, retrying: $($_.Exception.Message)"
            Start-Sleep -Seconds ([math]::Pow(2, $attempt))
        }
    }
}

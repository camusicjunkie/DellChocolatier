function Invoke-DellDownload {
    <#
    .SYNOPSIS
        Downloads a file over HTTPS with BITS, or resumable HTTP where BITS is unavailable.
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

        # HTTP attempts before giving up, each resuming where the last stopped
        [ValidateRange(1, 10)]
        [int] $RetryCount = 3
    )

    if ($Uri.Scheme -ne 'https') {
        throw "Refusing to download over $($Uri.Scheme): $Uri"
    }

    try {
        Invoke-BitsDownload -Uri $Uri -OutFile $OutFile
        return
    }
    catch [System.NotSupportedException] {
        # Only when BITS cannot run here; a download BITS tried and failed is not retried over HTTP
        Write-Verbose "Downloading over HTTP instead of BITS: $($_.Exception.Message)"
    }

    # Windows PowerShell 5.1 may not offer TLS 1.2 by default, which downloads.dell.com requires
    if ($PSVersionTable.PSEdition -ne 'Core') {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor
            [System.Net.SecurityProtocolType]::Tls12
    }

    for ($attempt = 1; $attempt -le $RetryCount; $attempt++) {
        try {
            Invoke-HttpDownload -Uri $Uri -OutFile $OutFile
            return
        }
        catch {
            if ($attempt -eq $RetryCount) {
                throw "Download of $Uri failed after $RetryCount attempt(s): $($_.Exception.Message)"
            }
            Write-Verbose "Attempt $attempt to download $Uri failed, resuming: $($_.Exception.Message)"
            Start-Sleep -Seconds ([math]::Pow(2, $attempt))
        }
    }
}

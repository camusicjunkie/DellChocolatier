function Invoke-BitsDownload {
    <#
    .SYNOPSIS
        Downloads a file with BITS, showing progress and resuming an interrupted transfer.

    .DESCRIPTION
        BITS rides out dropped connections and network changes, and resumes with range requests
        rather than starting over. The transfer is found again by its destination, so a run
        interrupted with Ctrl+C leaves it suspended and the next run for the same file picks it up.

        Throws NotSupportedException when BITS cannot be used here (no BitsTransfer module, or a
        session BITS refuses, such as a remote one), so the caller can fall back to plain HTTP.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        # The file to download
        [Parameter(Mandatory)]
        [uri] $Uri,

        # Where to save it; written only once the transfer completes
        [Parameter(Mandatory)]
        [string] $OutFile,

        # How long the transfer may go without receiving data before it is abandoned
        [timespan] $StallTimeout = (New-TimeSpan -Minutes 15)
    )

    if (-not (Get-Command -Name Start-BitsTransfer -ErrorAction SilentlyContinue)) {
        throw (New-Object -TypeName System.NotSupportedException -ArgumentList 'The BitsTransfer module is not available.')
    }

    $leaf = Split-Path -Path $OutFile -Leaf
    $activity = "Downloading $leaf"

    $job = Get-BitsTransfer -ErrorAction SilentlyContinue |
        Where-Object { $_.Description -eq $OutFile -and @($_.FileList.RemoteName) -contains $Uri.AbsoluteUri } |
        Select-Object -First 1
    if ($job -and $job.JobState -in 'Error', 'Cancelled') {
        Remove-BitsTransfer -BitsJob $job
        $job = $null
    }

    if ($job) {
        Write-Verbose "Resuming the BITS transfer of $leaf at $([math]::Round($job.BytesTransferred / 1MB)) MB"
    }
    else {
        if (Test-Path -LiteralPath $OutFile) {
            Remove-Item -LiteralPath $OutFile -Force
        }
        $bitsParams = @{
            Source        = $Uri.AbsoluteUri
            Destination   = $OutFile
            DisplayName   = "DellChocolatier: $leaf"
            # How the next run finds this transfer to resume it
            Description   = $OutFile
            Priority      = 'Foreground'
            Asynchronous  = $true
            # BITS retries transient failures itself; give up well before its 14-day default
            RetryInterval = 60
            RetryTimeout  = 600
            ErrorAction   = 'Stop'
        }
        try {
            $job = Start-BitsTransfer @bitsParams
        }
        catch {
            throw (New-Object -TypeName System.NotSupportedException -ArgumentList "BITS could not start the transfer: $($_.Exception.Message)", $_.Exception)
        }
        Write-Verbose "Downloading $leaf with BITS"
    }

    $finished = $false
    try {
        $lastBytes = -1
        $lastChange = Get-Date
        while ($true) {
            $job = Get-BitsTransfer -JobId $job.JobId -ErrorAction Stop

            switch ($job.JobState) {
                'Transferred' {
                    # Renames BITS's temporary file to $OutFile
                    Complete-BitsTransfer -BitsJob $job
                    $finished = $true
                    return
                }
                { $_ -in 'Error', 'Cancelled' } {
                    $reason = "$($job.ErrorCondition): $("$($job.ErrorDescription)".Trim())"
                    Remove-BitsTransfer -BitsJob $job
                    $finished = $true
                    throw "BITS could not download ${Uri}: $reason"
                }
                'Suspended' {
                    $null = Resume-BitsTransfer -BitsJob $job -Asynchronous
                }
            }

            if ($job.BytesTransferred -ne $lastBytes) {
                $lastBytes = $job.BytesTransferred
                $lastChange = Get-Date
            }
            elseif ((Get-Date) - $lastChange -gt $StallTimeout) {
                Remove-BitsTransfer -BitsJob $job
                $finished = $true
                throw "BITS received nothing for $leaf in $([int] $StallTimeout.TotalMinutes) minutes ($($job.JobState)); abandoned the transfer."
            }

            # BytesTotal is UInt64.MaxValue until the server has reported the size
            $progressParams = @{ Activity = $activity; Status = "$($job.JobState): $([math]::Round($job.BytesTransferred / 1MB)) MB" }
            if ($job.BytesTotal -gt 0 -and $job.BytesTotal -lt [uint64]::MaxValue) {
                $progressParams.Status += " of $([math]::Round($job.BytesTotal / 1MB)) MB"
                $progressParams.PercentComplete = [int] (100 * $job.BytesTransferred / $job.BytesTotal)
            }
            Write-Progress @progressParams

            Start-Sleep -Seconds 1
        }
    }
    finally {
        Write-Progress -Activity $activity -Completed
        if (-not $finished -and $job) {
            # Interrupted, by Ctrl+C or an error: keep what has downloaded so the next run resumes it
            $null = Suspend-BitsTransfer -BitsJob $job -ErrorAction SilentlyContinue
        }
    }
}

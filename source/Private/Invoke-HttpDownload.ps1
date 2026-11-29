function Invoke-HttpDownload {
    <#
    .SYNOPSIS
        Downloads a file over HTTP, resuming from whatever part of it is already on disk.

    .DESCRIPTION
        The fallback for where BITS cannot be used. Asks for only the missing bytes with a Range
        request, so a retry after a dropped connection continues rather than starts over, and
        times out a connection that stops sending rather than waiting on it forever.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        # The file to download
        [Parameter(Mandatory)]
        [uri] $Uri,

        # Where to save it; an existing partial copy is continued
        [Parameter(Mandatory)]
        [string] $OutFile,

        # How long to wait to connect, and for each read, before giving up
        [ValidateRange(1, 3600)]
        [int] $TimeoutSeconds = 60
    )

    $leaf = Split-Path -Path $OutFile -Leaf
    $activity = "Downloading $leaf"

    $existing = [long] 0
    if (Test-Path -LiteralPath $OutFile) {
        $existing = (Get-Item -LiteralPath $OutFile).Length
    }

    # HttpWebRequest rather than Invoke-WebRequest: it has a read timeout and range requests on
    # both engines, and no progress bar to slow Windows PowerShell down
    $request = [System.Net.HttpWebRequest]::Create($Uri)
    $request.Timeout = $TimeoutSeconds * 1000
    $request.ReadWriteTimeout = $TimeoutSeconds * 1000
    if ($existing -gt 0) {
        $request.AddRange($existing)
    }

    try {
        $response = $request.GetResponse()
    }
    catch [System.Net.WebException] {
        $status = $_.Exception.Response.StatusCode
        if ($existing -gt 0 -and [int] $status -eq 416) {
            # The partial copy is no prefix of the file; start over on the next attempt
            Remove-Item -LiteralPath $OutFile -Force
        }
        throw
    }

    $file = $null
    $stream = $null
    try {
        # A server that ignores the range sends the whole file, which replaces the partial copy
        $resuming = $existing -gt 0 -and $response.StatusCode -eq [System.Net.HttpStatusCode]::PartialContent
        if ($resuming) {
            Write-Verbose "Resuming $leaf at $([math]::Round($existing / 1MB)) MB"
            $mode = [System.IO.FileMode]::Append
            $done = $existing
        }
        else {
            $mode = [System.IO.FileMode]::Create
            $done = [long] 0
        }
        $total = $done + $response.ContentLength

        $file = New-Object -TypeName System.IO.FileStream -ArgumentList $OutFile, $mode, ([System.IO.FileAccess]::Write), ([System.IO.FileShare]::Read)
        $stream = $response.GetResponseStream()
        $buffer = New-Object -TypeName byte[] -ArgumentList (1MB)
        $lastProgress = [datetime]::MinValue

        while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $file.Write($buffer, 0, $read)
            $done += $read

            # Once a second: per read would cost more than the download
            if (((Get-Date) - $lastProgress).TotalSeconds -ge 1) {
                $lastProgress = Get-Date
                $progressParams = @{ Activity = $activity; Status = "$([math]::Round($done / 1MB)) MB" }
                if ($response.ContentLength -gt 0) {
                    $progressParams.Status += " of $([math]::Round($total / 1MB)) MB"
                    $progressParams.PercentComplete = [int] (100 * $done / $total)
                }
                Write-Progress @progressParams
            }
        }

        if ($response.ContentLength -gt 0 -and $done -lt $total) {
            throw "The connection closed after $done of $total bytes of $leaf."
        }
    }
    finally {
        Write-Progress -Activity $activity -Completed
        if ($stream) { $stream.Dispose() }
        if ($file) { $file.Dispose() }
        $response.Dispose()
    }
}

function Invoke-Expand {
    <#
    .SYNOPSIS
        Extracts every file from a cabinet with Windows' expand.exe.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        # The .cab to extract
        [Parameter(Mandatory)]
        [string] $Path,

        # An existing folder to extract into, separate from the cab's own
        [Parameter(Mandatory)]
        [string] $Destination
    )

    # By full path: an expand on PATH may be another tool, such as Git for Windows' coreutils
    $expand = Join-Path $env:SystemRoot 'System32\expand.exe'
    $output = & $expand $Path -F:* $Destination 2>&1

    if ($LASTEXITCODE -ne 0) {
        throw "expand.exe exited with code $LASTEXITCODE extracting ${Path}: $($output -join ' ')"
    }

    # Some expand.exe builds name a single-file cab's output after the cab, so DriverPackCatalog.cab
    # yields driverpackcatalog.cab rather than DriverPackCatalog.xml. Restore the name it lists.
    $cabName = Split-Path -Path $Path -Leaf
    $misnamed = Join-Path $Destination $cabName
    if (Test-Path -LiteralPath $misnamed -PathType Leaf) {
        $listed = @(& $expand -D $Path 2>&1 | ForEach-Object {
                if ("$_" -match '\.cab:\s+(?<file>.+?)\s*$') { $Matches.file }
            })
        if ($listed.Count -eq 1 -and $listed[0] -ne $cabName) {
            Move-Item -LiteralPath $misnamed -Destination (Join-Path $Destination $listed[0]) -Force
        }
    }
}

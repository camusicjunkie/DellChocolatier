function Invoke-Choco {
    <#
    .SYNOPSIS
        Runs choco.exe and throws when it fails.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        # The arguments, one per element; PowerShell quotes each, so none needs hand-quoting
        [Parameter(Mandatory)]
        [string[]] $ArgumentList
    )

    $choco = Get-Command -Name choco -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $choco) {
        throw 'choco.exe was not found on PATH. Install Chocolatey CLI: https://chocolatey.org/install'
    }

    $output = & $choco.Source @ArgumentList --no-progress --limit-output 2>&1

    # Only the command name in the message: the arguments may include an API key
    if ($LASTEXITCODE -ne 0) {
        throw "choco $($ArgumentList[0]) exited with code ${LASTEXITCODE}: $($output -join [Environment]::NewLine)"
    }
    $output | ForEach-Object { "$_" }
}

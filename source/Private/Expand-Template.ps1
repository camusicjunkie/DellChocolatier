function Expand-Template {
    <#
    .SYNOPSIS
        Writes a copy of one of the module's templates with its {{Token}}s replaced.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param (
        # The template, relative to the module's templates folder
        [Parameter(Mandatory)]
        [string] $Name,

        # Where to write the result
        [Parameter(Mandatory)]
        [string] $Destination,

        # Token name to value; values are inserted as given, so escape them for the target format
        [Parameter(Mandatory)]
        [hashtable] $Token
    )

    $content = [System.IO.File]::ReadAllText((Join-Path $script:TemplateRoot $Name))
    foreach ($key in $Token.Keys) {
        # String.Replace is literal, so values containing $ or regex syntax go in unchanged
        $content = $content.Replace("{{$key}}", [string] $Token[$key])
    }

    $leftover = [regex]::Matches($content, '\{\{(\w+)\}\}') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
    if ($leftover) {
        throw "Template $Name has no value for: $($leftover -join ', ')"
    }

    $parent = Split-Path -Path $Destination -Parent
    if (-not (Test-Path -LiteralPath $parent)) {
        $null = New-Item -Path $parent -ItemType Directory -Force
    }

    # With a BOM, so Windows PowerShell 5.1 reads the install scripts as UTF-8 rather than ANSI
    [System.IO.File]::WriteAllText($Destination, $content, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true))
}

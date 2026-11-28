function Import-DellCatalogXml {
    <#
    .SYNOPSIS
        Loads a Dell catalog XML file.
    #>
    [CmdletBinding()]
    [OutputType([xml])]
    param (
        # The extracted catalog .xml
        [Parameter(Mandatory)]
        [string] $Path
    )

    # Load reads the encoding from the BOM; Get-Content would mangle the UTF-16 catalogs
    $xml = New-Object -TypeName System.Xml.XmlDocument
    $xml.Load((Resolve-Path -LiteralPath $Path).ProviderPath)
    $xml
}

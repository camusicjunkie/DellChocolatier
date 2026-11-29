function ConvertTo-DellDriverPack {
    <#
    .SYNOPSIS
        Turns a DriverPackage catalog element into a DellChocolatier.DriverPack object.
    #>
    [CmdletBinding()]
    [OutputType('DellChocolatier.DriverPack')]
    param (
        # A DriverPackage element from DriverPackCatalog.xml
        [Parameter(Mandatory)]
        [System.Xml.XmlElement] $Node,

        # The manifest's baseLocation host, such as downloads.dell.com
        [Parameter(Mandatory)]
        [string] $BaseLocation
    )

    # Every element is in the catalog's default namespace, so match on local names
    $os = $Node.SelectSingleNode("*[local-name()='SupportedOperatingSystems']/*[local-name()='OperatingSystem']")
    $models = @($Node.SelectNodes("*[local-name()='SupportedSystems']/*[local-name()='Brand']/*[local-name()='Model']"))
    $sha256 = $Node.SelectSingleNode("*[local-name()='Cryptography']/*[local-name()='Hash'][@algorithm='SHA256']")
    $info = $Node.SelectSingleNode("*[local-name()='ImportantInfo']")

    $released = [datetime]::MinValue
    $null = [datetime]::TryParse($Node.GetAttribute('dateTime'), [cultureinfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::None, [ref] $released)

    $path = $Node.GetAttribute('path')
    $fileName = Split-Path -Path $path -Leaf

    # 66 catalog paths contain spaces; the catalog's protocol list still says HTTP, so ignore it
    $uri = 'https://{0}/{1}' -f $BaseLocation.Trim('/'), (($path -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/')

    # Worked out ahead of the hashtable: Windows PowerShell 5.1 cannot parse an if with no else as a value
    $infoUri = $null
    if ($info -and $info.GetAttribute('URL')) {
        $infoUri = $info.GetAttribute('URL') -replace '^http://', 'https://'
    }
    $osCode = $null
    $osArch = $null
    if ($os) {
        $osCode = $os.GetAttribute('osCode')
        $osArch = $os.GetAttribute('osArch')
    }
    $sha256Value = $null
    if ($sha256) {
        $sha256Value = $sha256.InnerText.Trim()
    }
    # On the pack so Chocolatey-AU's update.ps1 can compare it with the nuspec before downloading
    $packageVersion = $null
    try {
        $packageVersion = ConvertTo-ChocolateyVersion -VendorVersion $Node.GetAttribute('vendorVersion') -DellVersion $Node.GetAttribute('dellVersion')
    }
    catch {
        Write-Verbose "No package version for $($Node.GetAttribute('path')): $($_.Exception.Message)"
    }

    [pscustomobject] @{
        PSTypeName      = 'DellChocolatier.DriverPack'
        Name            = $fileName
        ReleaseId       = $Node.GetAttribute('releaseID')
        Type            = $Node.GetAttribute('type')
        Format          = $Node.GetAttribute('format')
        OperatingSystem = $osCode
        Architecture    = $osArch
        SystemId        = [string[]] @($models | ForEach-Object { $_.GetAttribute('systemID') } | Select-Object -Unique)
        Model           = [string[]] @($models | ForEach-Object { $_.GetAttribute('name') } | Select-Object -Unique)
        VendorVersion   = $Node.GetAttribute('vendorVersion')
        DellVersion     = $Node.GetAttribute('dellVersion')
        PackageVersion  = $packageVersion
        Released        = $released
        Size            = [long] $Node.GetAttribute('size')
        Sha256          = $sha256Value
        Uri             = [uri] $uri
        InfoUri         = $infoUri
    }
}

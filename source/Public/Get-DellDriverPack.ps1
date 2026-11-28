function Get-DellDriverPack {
    <#
    .SYNOPSIS
        Finds driver packs in Dell's driver pack catalog.

    .DESCRIPTION
        Reads DriverPackCatalog.xml (downloading it with Save-DellCatalog unless -CatalogPath is
        given) and returns one DellChocolatier.DriverPack per matching pack, with its download
        URI and the SHA256 Dell publishes for it.

        Filter by -SystemId wherever possible. It is the four-character SystemSKUNumber that
        Get-DellSystem reports, and it binds from the pipeline. -Model matches the catalog's
        model names, which are ambiguous across generations, so a model match may return packs
        for more than one machine.

        The catalog has no Windows feature-update granularity: a Windows11 pack is for every
        Windows 11 release.

    .EXAMPLE
        Get-DellSystem | Get-DellDriverPack -Latest

        The newest pack for the local computer's systemID, Windows release and architecture.

    .EXAMPLE
        Get-DellDriverPack -SystemId 0CB9 -OperatingSystem Windows11

        Every Windows 11 pack for systemID 0CB9 (a Latitude 5550).

    .EXAMPLE
        Get-DellDriverPack -Model 'Latitude 55*' -OperatingSystem Windows11 -Architecture x64 |
            Format-Table Model, SystemId, DellVersion, Released

        Browses by model name.

    .EXAMPLE
        Get-DellDriverPack -OperatingSystem winpe11x

        The WinPE 11 driver pack, which is not tied to any one model.
    #>
    [CmdletBinding(DefaultParameterSetName = 'All')]
    [OutputType('DellChocolatier.DriverPack')]
    param (
        # The four-character systemIDs (SystemSKUNumber) to find packs for
        [Parameter(ParameterSetName = 'SystemId', Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^[0-9A-Fa-f]{4}$')]
        [string[]] $SystemId,

        # Model names to find packs for; wildcards allowed
        [Parameter(ParameterSetName = 'Model', Mandatory)]
        [SupportsWildcards()]
        [string[]] $Model,

        # The catalog's osCode values to include
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('Windows11', 'Windows10', 'Windows8.1', 'Windows8', 'Windows7', 'Vista', 'XP',
            'winpe11x', 'winpe10x', 'winpe5x', 'winpe4x', 'winpe3x')]
        [string[]] $OperatingSystem,

        # The architectures to include
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('x64', 'x86', 'ARM64')]
        [string[]] $Architecture,

        # Only the newest pack for each operating system and architecture
        [switch] $Latest,

        # An extracted DriverPackCatalog.xml; downloaded and cached when not given
        [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
        [string] $CatalogPath
    )

    begin {
        if (-not $CatalogPath) {
            $CatalogPath = (Save-DellCatalog -WhatIf:$false -Confirm:$false).FullName
        }

        $catalog = Import-DellCatalogXml -Path $CatalogPath
        $manifest = $catalog.DocumentElement
        $baseLocation = $manifest.GetAttribute('baseLocation')

        # Parse once for every pipeline input; the catalog holds over a thousand packs
        $allPacks = @(foreach ($node in $manifest.SelectNodes("*[local-name()='DriverPackage']")) {
                ConvertTo-DellDriverPack -Node $node -BaseLocation $baseLocation
            })
        Write-Verbose "Read $($allPacks.Count) driver packs from catalog version $($manifest.GetAttribute('version'))"
    }

    process {
        $packs = $allPacks
        if ($OperatingSystem) {
            $packs = @($packs | Where-Object { $OperatingSystem -contains $_.OperatingSystem })
        }
        if ($Architecture) {
            $packs = @($packs | Where-Object { $Architecture -contains $_.Architecture })
        }

        if ($PSCmdlet.ParameterSetName -eq 'SystemId') {
            $found = foreach ($id in $SystemId) {
                # Exact, not -match: a pattern match on a four-character ID lets 0CB match 0CB9
                $forId = @($packs | Where-Object { $_.SystemId -contains $id })
                if (-not $forId) {
                    Write-Warning "No driver pack matches systemID $id with the given filters."
                }
                if ($Latest) {
                    # Per requested ID: a newer pack may list more systemIDs than the one it replaced
                    $forId = $forId | Group-Object -Property OperatingSystem, Architecture | ForEach-Object {
                        $_.Group | Sort-Object -Property Released -Descending | Select-Object -First 1
                    }
                }
                $forId
            }
            # A pack shared by two of the requested IDs is returned once
            return $found | Group-Object -Property { $_.Uri.AbsoluteUri } | ForEach-Object { $_.Group[0] }
        }

        if ($PSCmdlet.ParameterSetName -eq 'Model') {
            $packs = @($packs | Where-Object {
                    $packModels = $_.Model
                    $Model | Where-Object { $packModels -like $_ }
                })
        }

        if ($Latest) {
            $packs = @($packs | Group-Object -Property { $_.SystemId -join ',' }, OperatingSystem, Architecture | ForEach-Object {
                    $_.Group | Sort-Object -Property Released -Descending | Select-Object -First 1
                })
        }
        $packs
    }
}

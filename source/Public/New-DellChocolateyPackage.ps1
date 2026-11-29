function New-DellChocolateyPackage {
    <#
    .SYNOPSIS
        Builds a Chocolatey package that installs a Dell driver pack.

    .DESCRIPTION
        Renders a package folder (nuspec, chocolateyInstall.ps1, chocolateyUninstall.ps1) for
        each driver pack from Get-DellDriverPack. The install script:

        - refuses to run unless the computer's SystemSKUNumber is one of the pack's systemIDs;
        - gets the pack from -BaseUrl with Chocolatey's SHA256 check, or from inside the package
          with -Embed, checking the same hash;
        - extracts it and stages each INF with pnputil /add-driver /install, treating "no
          matching device" (259) as success;
        - never restarts the computer, but exits 3010 when a restart is needed.

        Package IDs follow Chocolatey's naming guidance, such as
        dell-latitude-5550-win11-driverpack. Versions come from Dell's, so 1.0 A13 becomes
        1.0.13 and each Dell revision upgrades the last.

        Driver packs are Dell's software and run to several gigabytes: publish the packages to
        an internal feed, never the community repository.

        With -AutoUpdate, the package folder also gets a Chocolatey-AU update.ps1. Each run looks
        up the newest pack for the package's systemID, Windows release and architecture; when
        Dell has released a newer one, it downloads and verifies that pack, renders the package
        afresh and packs it. A package that downloads its pack from -BaseUrl needs -PackPath: the
        folder behind -BaseUrl (a file share your web server or feed serves, say), where the
        verified pack is saved before the package that points at it is built.

    .EXAMPLE
        Get-DellDriverPack -SystemId 0CB9 -OperatingSystem Windows11 -Latest |
            New-DellChocolateyPackage -BaseUrl https://proget.example.com/endpoints/dell/content -OutputPath D:\Packages -Pack

        Builds and packs a package that downloads the pack from an internal asset feed. Upload
        the pack file there under its catalog name first.

    .EXAMPLE
        Get-DellDriverPack -SystemId 0CB9 -OperatingSystem Windows11 -Latest |
            Save-DellDriverPack -Path D:\DriverPacks |
            New-DellChocolateyPackage -Embed -OutputPath D:\Packages -Pack

        Builds a self-contained package with the verified pack inside it.

    .EXAMPLE
        Get-DellDriverPack -SystemId 0CB9 -OperatingSystem Windows11 -Latest |
            Save-DellDriverPack -Path \\files\dell-packs |
            New-DellChocolateyPackage -BaseUrl https://files.example.com/dell-packs -OutputPath D:\au-packages -AutoUpdate -PackPath \\files\dell-packs

        Builds a package Chocolatey-AU keeps current. Later, from D:\au-packages:

        $env:au_PushUrl = 'https://proget.example.com/nuget/choco/'
        Update-AUPackages -Options ([ordered] @{ Push = $true; NoCheckChocoVersion = $true })
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Url')]
    [OutputType([System.IO.DirectoryInfo], [System.IO.FileInfo])]
    param (
        # Packs from Get-DellDriverPack, or from Save-DellDriverPack with -Embed
        [Parameter(Mandatory, ValueFromPipeline)]
        [PSTypeName('DellChocolatier.DriverPack')]
        [psobject[]] $InputObject,

        # The URL of the internal folder holding the pack files, each under its catalog name
        [Parameter(Mandatory, ParameterSetName = 'Url')]
        [ValidateScript({ $_.IsAbsoluteUri -and $_.Scheme -in 'http', 'https' })]
        [uri] $BaseUrl,

        # Put the pack inside the package; the pack must come from Save-DellDriverPack
        [Parameter(Mandatory, ParameterSetName = 'Embed')]
        [switch] $Embed,

        # The folder to create each package folder (and .nupkg) in
        [Parameter(Mandatory)]
        [string] $OutputPath,

        # Override the package ID; for a single pack
        [ValidatePattern('^[a-z0-9][a-z0-9.-]*$')]
        [string] $PackageId,

        # Override the package version derived from Dell's
        [ValidatePattern('^\d+(\.\d+){1,3}$')]
        [string] $Version,

        # The nuspec's authors: who made the software
        [string] $Author = 'Dell Technologies',

        # The nuspec's owners: who maintains the package
        [string] $Owner = $env:USERNAME,

        # Also run choco pack and return the .nupkg
        [switch] $Pack,

        # Also write a Chocolatey-AU update.ps1 that moves the package to Dell's newer packs
        [switch] $AutoUpdate,

        # With -AutoUpdate: the folder update.ps1 saves verified packs to; the folder behind -BaseUrl
        [string] $PackPath,

        # Replace an existing package folder
        [switch] $Force
    )

    begin {
        if ($BaseUrl -and $BaseUrl.Scheme -ne 'https') {
            Write-Warning "$BaseUrl is not HTTPS. Chocolatey still verifies the SHA256, but use HTTPS where the feed supports it."
        }
        # Otherwise an update would build a package pointing at a pack that is not on the feed
        if ($AutoUpdate -and $BaseUrl -and -not $PackPath) {
            throw '-AutoUpdate with -BaseUrl needs -PackPath: the folder behind -BaseUrl, where update.ps1 saves each new pack.'
        }
        $seen = 0
    }

    process {
        foreach ($driverPack in $InputObject) {
            $seen++
            try {
                if ($PackageId -and $seen -gt 1) {
                    throw '-PackageId names one package, but more than one pack was given.'
                }
                if ($Embed -and -not ($driverPack.PSObject.Properties['Path'] -and (Test-Path -LiteralPath $driverPack.Path))) {
                    throw '-Embed needs the downloaded pack: pipe it through Save-DellDriverPack first.'
                }
                if ($AutoUpdate -and -not $driverPack.SystemId) {
                    throw '-AutoUpdate tracks a pack by systemID, and this pack lists none (WinPE packs do not).'
                }

                $osSlug = $driverPack.OperatingSystem -replace '^Windows', 'win'
                $idParts = @('dell') + @($driverPack.Model | Select-Object -First 1) + $osSlug
                if ($driverPack.Architecture -and $driverPack.Architecture -ne 'x64') {
                    $idParts += $driverPack.Architecture
                }
                $id = if ($PackageId) { $PackageId } else { ConvertTo-ChocolateyPackageId -Part ($idParts + 'driverpack') }
                $packageVersion = if ($Version) { $Version } else { ConvertTo-ChocolateyVersion -VendorVersion $driverPack.VendorVersion -DellVersion $driverPack.DellVersion }

                $packageDir = Join-Path $OutputPath $id
                if ((Test-Path -LiteralPath $packageDir) -and -not $Force) {
                    throw "$packageDir already exists; use -Force to replace it."
                }
                if (-not $PSCmdlet.ShouldProcess($packageDir, "Create package $id $packageVersion")) {
                    continue
                }
                if (Test-Path -LiteralPath $packageDir) {
                    Remove-Item -LiteralPath $packageDir -Recurse -Force
                }
                $toolsDir = Join-Path $packageDir 'tools'
                $null = New-Item -Path $toolsDir -ItemType Directory -Force

                $models = if ($driverPack.Model) { $driverPack.Model -join ', ' } else { 'any model (WinPE)' }
                $released = $driverPack.Released.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
                $description = (
                    "Drivers for Dell $models on $($driverPack.OperatingSystem) $($driverPack.Architecture), " +
                    "from Dell driver pack $($driverPack.Name) ($($driverPack.DellVersion), released $released).`n`n" +
                    "Installs only on systemID $($driverPack.SystemId -join ', '). Stages every driver with pnputil; " +
                    'never restarts the computer, but exits 3010 when a restart is needed. Uninstalling leaves the drivers in place.'
                )

                $nuspecParams = @{
                    Name        = 'package.nuspec'
                    Destination = Join-Path $packageDir "$id.nuspec"
                    Token       = @{
                        Id           = $id
                        Version      = $packageVersion
                        Title        = [System.Security.SecurityElement]::Escape("Dell $models drivers ($($driverPack.OperatingSystem) $($driverPack.Architecture))")
                        Authors      = [System.Security.SecurityElement]::Escape($Author)
                        Owners       = [System.Security.SecurityElement]::Escape($Owner)
                        ProjectUrl   = [System.Security.SecurityElement]::Escape($(if ($driverPack.InfoUri) { $driverPack.InfoUri } else { 'https://www.dell.com/support' }))
                        Tags         = [System.Security.SecurityElement]::Escape((@('dell', 'drivers', 'driverpack', $osSlug.ToLowerInvariant()) + @($driverPack.SystemId)) -join ' ')
                        Summary      = [System.Security.SecurityElement]::Escape("Dell driver pack $($driverPack.Name)")
                        Description  = [System.Security.SecurityElement]::Escape($description)
                        ReleaseNotes = [System.Security.SecurityElement]::Escape("Dell release $($driverPack.ReleaseId), $($driverPack.DellVersion).")
                        Dependencies = ''
                    }
                }
                Expand-Template @nuspecParams

                $url = if ($Embed) { '' } else { '{0}/{1}' -f $BaseUrl.AbsoluteUri.TrimEnd('/'), [uri]::EscapeDataString($driverPack.Name) }
                $installParams = @{
                    Name        = 'driverpack\chocolateyInstall.ps1'
                    Destination = Join-Path $toolsDir 'chocolateyInstall.ps1'
                    # Each lands in a single-quoted string in the script
                    Token       = @{
                        PackName  = $driverPack.Name -replace "'", "''"
                        ReleaseId = $driverPack.ReleaseId -replace "'", "''"
                        SystemIds = ($driverPack.SystemId -join ',') -replace "'", "''"
                        Format    = $driverPack.Format -replace "'", "''"
                        Sha256    = $driverPack.Sha256 -replace "'", "''"
                        Url       = $url -replace "'", "''"
                    }
                }
                Expand-Template @installParams
                Expand-Template -Name 'driverpack\chocolateyUninstall.ps1' -Destination (Join-Path $toolsDir 'chocolateyUninstall.ps1') -Token @{}

                if ($Embed) {
                    Copy-Item -LiteralPath $driverPack.Path -Destination (Join-Path $toolsDir $driverPack.Name)
                }

                if ($AutoUpdate) {
                    $baseUrlText = ''
                    if ($BaseUrl) {
                        $baseUrlText = $BaseUrl.AbsoluteUri
                    }
                    # Beside the nuspec, not in tools, so it is not packed into the .nupkg
                    $updateParams = @{
                        Name        = 'driverpack\update.ps1'
                        Destination = Join-Path $packageDir 'update.ps1'
                        # update.ps1 looks up the newest pack for the first systemID on each run
                        Token       = @{
                            SystemId        = @($driverPack.SystemId)[0] -replace "'", "''"
                            OperatingSystem = $driverPack.OperatingSystem -replace "'", "''"
                            Architecture    = $driverPack.Architecture -replace "'", "''"
                            BaseUrl         = $baseUrlText -replace "'", "''"
                            PackPath        = $PackPath -replace "'", "''"
                            Author          = $Author -replace "'", "''"
                            Owner           = $Owner -replace "'", "''"
                        }
                    }
                    Expand-Template @updateParams
                }

                if ($Pack) {
                    Invoke-ChocoPack -NuspecPath (Join-Path $packageDir "$id.nuspec") -OutputPath $OutputPath
                }
                else {
                    Get-Item -LiteralPath $packageDir
                }
            }
            catch {
                Write-Error -Message "Could not build a package for $($driverPack.Name): $($_.Exception.Message)" -TargetObject $driverPack
            }
        }
    }
}

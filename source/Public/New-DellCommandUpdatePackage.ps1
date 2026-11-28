function New-DellCommandUpdatePackage {
    <#
    .SYNOPSIS
        Builds a Chocolatey package that applies Dell's updates with Dell Command | Update.

    .DESCRIPTION
        The alternative to driver pack packages: rather than carrying a fixed set of drivers, the
        package runs dcu-cli /applyUpdates on the computer, which picks the updates Dell
        currently lists for that model. It depends on a Dell Command | Update package, runs
        silently with -reboot=disable, and exits 3010 when a restart is needed rather than
        restarting.

        Choose this for a fleet that can reach Dell (or a DCU catalog mirror) and should stay
        current. Choose New-DellChocolateyPackage for a pinned, tested set of drivers.

    .EXAMPLE
        New-DellCommandUpdatePackage -OutputPath D:\Packages -Pack

        Builds dell-command-update-drivers 1.0.0, which applies driver updates.

    .EXAMPLE
        New-DellCommandUpdatePackage -UpdateType driver, bios -PackageId dell-updates -Version 1.1.0 -OutputPath D:\Packages

        Applies driver and BIOS updates.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.DirectoryInfo], [System.IO.FileInfo])]
    param (
        # The folder to create the package folder (and .nupkg) in
        [Parameter(Mandatory)]
        [string] $OutputPath,

        # The kinds of update to apply
        [ValidateSet('driver', 'bios', 'firmware', 'application', 'others', 'utility')]
        [string[]] $UpdateType = 'driver',

        # The package ID
        [ValidatePattern('^[a-z0-9][a-z0-9.-]*$')]
        [string] $PackageId = 'dell-command-update-drivers',

        # The package version
        [ValidatePattern('^\d+(\.\d+){1,3}$')]
        [string] $Version = '1.0.0',

        # The package that installs Dell Command | Update, which this one depends on
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9.-]*$')]
        [string] $DependencyId = 'dellcommandupdate',

        # The nuspec's owners: who maintains the package
        [string] $Owner = $env:USERNAME,

        # Also run choco pack and return the .nupkg
        [switch] $Pack,

        # Replace an existing package folder
        [switch] $Force
    )

    $packageDir = Join-Path $OutputPath $PackageId
    if ((Test-Path -LiteralPath $packageDir) -and -not $Force) {
        throw "$packageDir already exists; use -Force to replace it."
    }
    if (-not $PSCmdlet.ShouldProcess($packageDir, "Create package $PackageId $Version")) {
        return
    }
    if (Test-Path -LiteralPath $packageDir) {
        Remove-Item -LiteralPath $packageDir -Recurse -Force
    }
    $toolsDir = Join-Path $packageDir 'tools'
    $null = New-Item -Path $toolsDir -ItemType Directory -Force

    $types = $UpdateType -join ','
    $nuspecParams = @{
        Name        = 'package.nuspec'
        Destination = Join-Path $packageDir "$PackageId.nuspec"
        Token       = @{
            Id           = $PackageId
            Version      = $Version
            Title        = "Dell Command | Update: apply $types updates"
            Authors      = 'Dell Technologies'
            Owners       = [System.Security.SecurityElement]::Escape($Owner)
            ProjectUrl   = 'https://www.dell.com/support/product-details/en-us/product/command-update/docs'
            Tags         = 'dell drivers dcu command-update'
            Summary      = "Applies Dell's current $types updates with dcu-cli."
            Description  = "Runs dcu-cli /applyUpdates -updateType=$types silently. Never restarts the computer, but exits 3010 when a restart is needed."
            ReleaseNotes = ''
            Dependencies = "    <dependencies>`n      <dependency id=`"$DependencyId`" />`n    </dependencies>"
        }
    }
    Expand-Template @nuspecParams
    Expand-Template -Name 'dcu\chocolateyInstall.ps1' -Destination (Join-Path $toolsDir 'chocolateyInstall.ps1') -Token @{ UpdateType = $types }
    Expand-Template -Name 'dcu\chocolateyUninstall.ps1' -Destination (Join-Path $toolsDir 'chocolateyUninstall.ps1') -Token @{}

    if ($Pack) {
        Invoke-ChocoPack -NuspecPath (Join-Path $packageDir "$PackageId.nuspec") -OutputPath $OutputPath
    }
    else {
        Get-Item -LiteralPath $packageDir
    }
}

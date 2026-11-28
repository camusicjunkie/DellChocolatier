function Get-DellSystem {
    <#
    .SYNOPSIS
        Identifies a Dell computer the way the Dell catalogs do.

    .DESCRIPTION
        Returns the computer's SystemSKUNumber, which is the four-character systemID the Dell
        catalogs key every driver pack on, with its model, Windows release and processor
        architecture. Pipe it to Get-DellDriverPack to find the packs for that exact machine:
        model names are ambiguous across generations (a Latitude 5550 from 2024 shares its name
        with a 2015 E5550 pack), the systemID is not.

    .EXAMPLE
        Get-DellSystem

        Describes the local computer.

    .EXAMPLE
        Get-DellSystem | Get-DellDriverPack -Latest

        Finds the newest driver pack for the local computer's model, Windows release and
        architecture.

    .EXAMPLE
        $session = New-CimSession -ComputerName PC042
        Get-DellSystem -CimSession $session

        Describes a remote computer.
    #>
    [CmdletBinding()]
    [OutputType('DellChocolatier.System')]
    param (
        # Sessions to remote computers; the local computer when not given
        [Parameter(ValueFromPipeline)]
        [Microsoft.Management.Infrastructure.CimSession[]] $CimSession
    )

    process {
        # A null session is the local computer; assigned directly, as output would unroll it to nothing
        $targets = @($CimSession)
        if (-not $CimSession) {
            $targets = @($null)
        }

        foreach ($session in $targets) {
            $cimParams = @{ ErrorAction = 'Stop' }
            if ($session) {
                $cimParams.CimSession = $session
            }

            try {
                $computer = Get-CimInstance @cimParams -ClassName Win32_ComputerSystem
                $os = Get-CimInstance @cimParams -ClassName Win32_OperatingSystem
                $processor = Get-CimInstance @cimParams -ClassName Win32_Processor | Select-Object -First 1

                $sku = "$($computer.SystemSKUNumber)".Trim()
                if (-not $sku) {
                    # Some older models leave SystemSKUNumber empty but report it through WMI's BIOS data
                    $sku = "$((Get-CimInstance @cimParams -Namespace root/wmi -ClassName MS_SystemInformation).SystemSKU)".Trim()
                }

                if ($computer.Manufacturer -notmatch 'Dell') {
                    Write-Warning "$($computer.Name) is made by '$($computer.Manufacturer)', not Dell; no Dell pack will match it."
                }

                # Windows 11 kept major version 10; the build number is what tells them apart
                $osCode = if ([int] $os.BuildNumber -ge 22000) { 'Windows11' } else { 'Windows10' }

                # Win32_Processor reports the hardware, which stays right under x64 emulation on ARM
                $architecture = switch ($processor.Architecture) {
                    0 { 'x86' }
                    9 { 'x64' }
                    12 { 'ARM64' }
                    default { "Unknown ($_)" }
                }

                [pscustomobject] @{
                    PSTypeName      = 'DellChocolatier.System'
                    ComputerName    = $computer.Name
                    Manufacturer    = $computer.Manufacturer
                    Model           = $computer.Model
                    SystemId        = $sku
                    OperatingSystem = $osCode
                    Architecture    = $architecture
                    OSBuild         = [int] $os.BuildNumber
                }
            }
            catch {
                $target = if ($session) { $session.ComputerName } else { 'localhost' }
                Write-Error -Message "Could not identify ${target}: $($_.Exception.Message)" -TargetObject $target
            }
        }
    }
}

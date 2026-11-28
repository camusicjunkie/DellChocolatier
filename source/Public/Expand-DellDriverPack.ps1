function Expand-DellDriverPack {
    <#
    .SYNOPSIS
        Extracts the drivers from a downloaded driver pack.

    .DESCRIPTION
        Extracts a .cab pack with expand.exe, or an .exe pack (what Dell ships for most current
        models) with its own /s /e= switches after checking it carries a valid Dell signature.
        Throws if the result holds no .inf files. Returns the folder holding the drivers.

    .EXAMPLE
        Get-DellDriverPack -SystemId 0CB9 -OperatingSystem Windows11 -Latest |
            Save-DellDriverPack -Path D:\DriverPacks |
            Expand-DellDriverPack

        Downloads the pack and extracts it beside the download.

    .EXAMPLE
        Expand-DellDriverPack -Path D:\DriverPacks\Latitude-5550-H0JF6_Win11_1.0_A13.exe -Destination D:\Drivers\0CB9

        Extracts an existing pack into a chosen folder.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.DirectoryInfo])]
    param (
        # The pack file; Save-DellDriverPack's Path property binds here
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
        [string] $Path,

        # The folder to extract into; beside the pack, named after it, when not given
        [string] $Destination,

        # Extract into -Destination even if it is not empty
        [switch] $Force
    )

    process {
        $file = Get-Item -LiteralPath $Path
        $target = if ($Destination) { $Destination } else { Join-Path $file.DirectoryName $file.BaseName }

        if ((Test-Path -LiteralPath $target) -and (Get-ChildItem -LiteralPath $target -Force | Select-Object -First 1) -and -not $Force) {
            Write-Error -Message "$target is not empty; use -Force to extract into it anyway." -TargetObject $Path
            return
        }

        if (-not $PSCmdlet.ShouldProcess($file.FullName, "Extract to $target")) {
            return
        }

        try {
            $null = New-Item -Path $target -ItemType Directory -Force

            switch ($file.Extension) {
                '.cab' {
                    Invoke-Expand -Path $file.FullName -Destination $target
                }
                '.exe' {
                    # This runs the EXE, so its origin matters more than for a cab
                    Assert-DellSignature -Path $file.FullName
                    $exitCode = Invoke-DellPackExtract -Path $file.FullName -Destination $target
                    # 2 is a DUP's reboot-required code; extraction never needs one, but it is not a failure
                    if ($exitCode -notin 0, 2) {
                        throw "$($file.Name) exited with code $exitCode while extracting."
                    }
                }
                default {
                    throw "$($file.Name) is not a .cab or .exe driver pack."
                }
            }

            if (-not (Get-ChildItem -LiteralPath $target -Filter '*.inf' -Recurse -File | Select-Object -First 1)) {
                throw "Extracting $($file.Name) produced no .inf files in $target."
            }
            Get-Item -LiteralPath $target
        }
        catch {
            Write-Error -Message "Could not extract $($file.Name): $($_.Exception.Message)" -TargetObject $Path
        }
    }
}

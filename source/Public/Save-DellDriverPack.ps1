function Save-DellDriverPack {
    <#
    .SYNOPSIS
        Downloads driver packs and verifies them against the catalog's SHA256.

    .DESCRIPTION
        Downloads each pack from Get-DellDriverPack over HTTPS to a .partial file, and keeps it
        only if its SHA256 matches the one Dell publishes in the catalog. A pack already in -Path
        is checked the same way and downloaded again only if it does not match, so an interrupted
        or tampered download is never reused.

        Returns the pack with a Path property naming the verified file, ready for
        Expand-DellDriverPack or New-DellChocolateyPackage -Embed. Packs run to several
        gigabytes; use -WhatIf to see what would be downloaded.

        Downloads go through BITS, with a progress bar. BITS rides out dropped connections and
        resumes rather than restarting, and a download stopped with Ctrl+C is left suspended:
        running the same command again picks it up where it stopped. Where BITS cannot run, such
        as a remote session, a plain HTTP download takes over, resuming from the .partial file on
        each retry.

    .EXAMPLE
        Get-DellSystem | Get-DellDriverPack -Latest | Save-DellDriverPack -Path D:\DriverPacks

        Downloads and verifies the newest pack for the local computer.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('DellChocolatier.DriverPack')]
    param (
        # Packs from Get-DellDriverPack
        [Parameter(Mandatory, ValueFromPipeline)]
        [PSTypeName('DellChocolatier.DriverPack')]
        [psobject[]] $InputObject,

        # The folder to download into
        [Parameter(Mandatory)]
        [string] $Path,

        # Download even if a verified copy is already in -Path
        [switch] $Force
    )

    begin {
        if (-not (Test-Path -LiteralPath $Path)) {
            $null = New-Item -Path $Path -ItemType Directory -Force -WhatIf:$false
        }
    }

    process {
        foreach ($pack in $InputObject) {
            $file = Join-Path $Path $pack.Name

            try {
                $verified = $false
                if (-not $Force -and (Test-Path -LiteralPath $file)) {
                    try {
                        Assert-FileHash -Path $file -Sha256 $pack.Sha256
                        $verified = $true
                        Write-Verbose "$file is already downloaded and matches the catalog"
                    }
                    catch {
                        Write-Verbose "Downloading $($pack.Name) again: $($_.Exception.Message)"
                    }
                }

                if (-not $verified) {
                    $size = if ($pack.Size -ge 1GB) { '{0:N1} GB' -f ($pack.Size / 1GB) } else { '{0:N0} MB' -f ($pack.Size / 1MB) }
                    if (-not $PSCmdlet.ShouldProcess($pack.Uri, "Download $size to $Path")) {
                        continue
                    }

                    $partial = "$file.partial"
                    Invoke-DellDownload -Uri $pack.Uri -OutFile $partial
                    try {
                        Assert-FileHash -Path $partial -Sha256 $pack.Sha256
                    }
                    catch {
                        Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
                        throw
                    }
                    Move-Item -LiteralPath $partial -Destination $file -Force
                }

                $pack | Add-Member -NotePropertyName Path -NotePropertyValue $file -Force -PassThru
            }
            catch {
                Write-Error -Message "Could not save $($pack.Name): $($_.Exception.Message)" -TargetObject $pack
            }
        }
    }
}

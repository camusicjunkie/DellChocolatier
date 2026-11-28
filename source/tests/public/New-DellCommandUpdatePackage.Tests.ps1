Describe 'New-DellCommandUpdatePackage: Unit' -Tag Unit {
    BeforeEach {
        $out = Join-Path $TestDrive ([guid]::NewGuid())
    }

    It 'Builds a package that depends on Dell Command | Update' {
        $folder = New-DellCommandUpdatePackage -OutputPath $out
        $nuspec = [xml] (Get-Content -LiteralPath (Join-Path $folder.FullName 'dell-command-update-drivers.nuspec') -Raw)

        $nuspec.package.metadata.id | Should -Be 'dell-command-update-drivers'
        $nuspec.package.metadata.dependencies.dependency.id | Should -Be 'dellcommandupdate'
    }

    It 'Applies the requested update types without letting DCU restart the computer' {
        $folder = New-DellCommandUpdatePackage -OutputPath $out -UpdateType driver, bios
        $install = Get-Content -LiteralPath (Join-Path $folder.FullName 'tools\chocolateyInstall.ps1') -Raw

        $install | Should -Match ([regex]::Escape("`$updateType = 'driver,bios'"))
        $install | Should -Match '-reboot=disable'
        $install | Should -Not -Match '-reboot=enable'
    }

    It 'Writes an install script that parses' {
        $folder = New-DellCommandUpdatePackage -OutputPath $out
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $folder.FullName 'tools\chocolateyInstall.ps1'), [ref] $null, [ref] $errors)
        $errors | Should -BeNullOrEmpty
    }

    It 'Rejects an update type DCU does not know' {
        { New-DellCommandUpdatePackage -OutputPath $out -UpdateType drivers } | Should -Throw
    }
}

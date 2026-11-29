Describe 'New-DellChocolateyPackage -AutoUpdate: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
        $catalog = Join-Path $PSScriptRoot '..\fixtures\DriverPackCatalog.xml'
        $baseUrl = 'https://files.example.com/dell-packs/'

        # update.ps1 imports both modules by name: the stub Chocolatey-AU, and the module under test
        $originalModulePath = $env:PSModulePath
        $builtRoot = Split-Path -Parent (Split-Path -Parent (Get-Module -Name DellChocolatier).ModuleBase)
        $env:PSModulePath = (Join-Path $PSScriptRoot '..\stubs'), $builtRoot, $env:PSModulePath -join [System.IO.Path]::PathSeparator

        # update.ps1 runs Get-DellDriverPack with no -CatalogPath, so hand it the fixture
        Mock @module Save-DellCatalog { Get-Item -LiteralPath $catalog }.GetNewClosure()
        Mock @module Invoke-DellDownload { [System.IO.File]::WriteAllText($OutFile, 'pack') }
        # The fixture's hashes are fake
        Mock @module Assert-FileHash { }

        function Get-FixturePack {
            param ($ReleaseId)
            Get-DellDriverPack -CatalogPath $catalog -SystemId 0CB9 -OperatingSystem Windows11 | Where-Object ReleaseId -eq $ReleaseId
        }
    }

    AfterAll {
        $env:PSModulePath = $originalModulePath
        Remove-Module -Name Chocolatey-AU -Force -ErrorAction SilentlyContinue
        Remove-Item -Path Function:\au_GetLatest, Function:\au_SearchReplace, Function:\au_BeforeUpdate, Function:\au_PublishDellPack -ErrorAction SilentlyContinue
        Remove-Variable -Name StubAUCall, Latest -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $out = Join-Path $TestDrive ([guid]::NewGuid())
        $packPath = Join-Path $TestDrive "packs-$([guid]::NewGuid())"
        Remove-Item -Path Function:\au_PublishDellPack -ErrorAction SilentlyContinue
    }

    It 'Writes update.ps1 beside the nuspec, where it is not packed' {
        $folder = Get-FixturePack -ReleaseId H0JF6 | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -AutoUpdate -PackPath $packPath
        $update = Join-Path $folder.FullName 'update.ps1'

        $update | Should -Exist
        Join-Path $folder.FullName 'tools\update.ps1' | Should -Not -Exist
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($update, [ref] $null, [ref] $errors)
        $errors | Should -BeNullOrEmpty
        Get-Content -LiteralPath $update -Raw | Should -Not -Match '\{\{\w+\}\}'
    }

    It 'Tracks the pack''s first systemID, Windows release and architecture' {
        $folder = Get-FixturePack -ReleaseId H0JF6 | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -AutoUpdate -PackPath $packPath
        $content = Get-Content -LiteralPath (Join-Path $folder.FullName 'update.ps1') -Raw

        $content | Should -Match ([regex]::Escape("`$systemId = '0CB9'"))
        $content | Should -Match ([regex]::Escape("`$operatingSystem = 'Windows11'"))
        $content | Should -Match ([regex]::Escape("`$architecture = 'x64'"))
    }

    It 'Refuses -AutoUpdate with -BaseUrl but no -PackPath' {
        { Get-FixturePack -ReleaseId H0JF6 | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -AutoUpdate } |
            Should -Throw '*-PackPath*'
    }

    It 'Refuses -AutoUpdate for a WinPE pack, which has no systemID to track' {
        Get-DellDriverPack -CatalogPath $catalog -OperatingSystem winpe11x |
            New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -AutoUpdate -PackPath $packPath -ErrorVariable errors -ErrorAction SilentlyContinue |
            Should -BeNullOrEmpty
        $errors[0] | Should -Match 'systemID'
    }

    Context 'Running update.ps1' {
        BeforeEach {
            # Built from the superseded A12 pack, so the catalog's A13 is an update
            $folder = Get-FixturePack -ReleaseId X1Y2Z | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -AutoUpdate -PackPath $packPath
            Push-Location -LiteralPath $folder.FullName
        }

        AfterEach {
            Pop-Location
        }

        It 'Moves the package to the newest pack' {
            $result = & .\update.ps1

            $result.Updated | Should -BeTrue
            $nuspec = [xml] (Get-Content -LiteralPath "$($folder.Name).nuspec" -Raw)
            $nuspec.package.metadata.version | Should -Be '1.0.13'
            $nuspec.package.metadata.releaseNotes | Should -Match 'H0JF6'
            $nuspec.package.metadata.description | Should -Match '0CB9, 0CBC'

            $install = Get-Content -LiteralPath 'tools\chocolateyInstall.ps1' -Raw
            $install | Should -Match ([regex]::Escape("`$packName = 'Latitude-5550-H0JF6_Win11_1.0_A13.exe'"))
            $install | Should -Match ([regex]::Escape("`$systemIds = '0CB9,0CBC' -split ','"))
            $install | Should -Match ([regex]::Escape("'$('A' * 64)'"))
        }

        It 'Saves the new pack to -PackPath before building the package that points at it' {
            $null = & .\update.ps1

            Join-Path $packPath 'Latitude-5550-H0JF6_Win11_1.0_A13.exe' | Should -Exist
            Should -Invoke @module Assert-FileHash -ParameterFilter { $Path -like '*H0JF6*' }
        }

        It 'Hands the saved pack to au_PublishDellPack when one is defined' {
            function global:au_PublishDellPack ($DriverPack) { $global:PublishedPack = $DriverPack }

            $null = & .\update.ps1

            $global:PublishedPack.ReleaseId | Should -Be 'H0JF6'
            $global:PublishedPack.Path | Should -Exist
            Remove-Variable -Name PublishedPack -Scope Global
        }

        It 'Turns off AU''s checksum download and community-feed check' {
            $null = & .\update.ps1

            $global:StubAUCall.ChecksumFor | Should -Be 'none'
            $global:StubAUCall.NoCheckChocoVersion | Should -BeTrue
        }

        It 'Leaves an up-to-date package alone' {
            $null = & .\update.ps1
            $second = & .\update.ps1

            $second.Updated | Should -BeFalse
            Should -Invoke @module Invoke-DellDownload -Times 1 -Exactly
        }

        It 'Keeps update.ps1 after updating' {
            $null = & .\update.ps1
            'update.ps1' | Should -Exist
        }
    }

    It 'Replaces the embedded pack rather than shipping both revisions' {
        $old = Get-FixturePack -ReleaseId X1Y2Z
        $oldFile = Join-Path $TestDrive $old.Name
        Set-Content -Path $oldFile -Value 'old pack'
        $folder = $old | Add-Member -NotePropertyName Path -NotePropertyValue $oldFile -PassThru -Force |
            New-DellChocolateyPackage -Embed -OutputPath $out -AutoUpdate

        Push-Location -LiteralPath $folder.FullName
        try {
            $null = & .\update.ps1
            (Get-ChildItem -LiteralPath 'tools' -Filter '*.exe').Name | Should -Be 'Latitude-5550-H0JF6_Win11_1.0_A13.exe'
            Get-Content -LiteralPath 'tools\chocolateyInstall.ps1' -Raw | Should -Match ([regex]::Escape("`$packUrl = ''"))
        }
        finally {
            Pop-Location
        }
    }
}

Describe 'New-DellChocolateyPackage: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
        $catalog = Join-Path $PSScriptRoot '..\fixtures\DriverPackCatalog.xml'
        $baseUrl = 'https://proget.example.com/endpoints/dell/content/'

        function Get-ParseError {
            param ($Path)
            $errors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref] $null, [ref] $errors)
            $errors
        }
    }

    BeforeEach {
        $out = Join-Path $TestDrive ([guid]::NewGuid())
        Mock @module Invoke-Choco { throw 'Invoke-Choco called without a mock' }
    }

    Context 'From a URL' {
        BeforeEach {
            $pack = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC
            $folder = $pack | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out
            $nuspec = [xml] (Get-Content -LiteralPath (Join-Path $folder.FullName "$($folder.Name).nuspec") -Raw)
            $install = Join-Path $folder.FullName 'tools\chocolateyInstall.ps1'
        }

        It 'Names the package after the model and Windows release, with hyphens' {
            $folder.Name | Should -Be 'dell-latitude-5550-win11-driverpack'
            $nuspec.package.metadata.id | Should -Be 'dell-latitude-5550-win11-driverpack'
        }

        It 'Versions the package from Dell''s revision' {
            $nuspec.package.metadata.version | Should -Be '1.0.13'
        }

        It 'Writes an install script that parses' {
            Get-ParseError -Path $install | Should -BeNullOrEmpty
        }

        It 'Guards the install on the pack''s systemIDs' {
            Get-Content -LiteralPath $install -Raw | Should -Match ([regex]::Escape("`$systemIds = '0CB9,0CBC' -split ','"))
        }

        It 'Downloads from the internal URL with a SHA256 checksum' {
            $content = Get-Content -LiteralPath $install -Raw
            $content | Should -Match ([regex]::Escape("'https://proget.example.com/endpoints/dell/content/Latitude-5550-H0JF6_Win11_1.0_A13.exe'"))
            $content | Should -Match ([regex]::Escape("'$('A' * 64)'"))
            $content | Should -Match "ChecksumType64 = 'sha256'"
        }

        It 'Leaves no template token unfilled' {
            Get-ChildItem -LiteralPath $folder.FullName -Recurse -File | Get-Content -Raw | Should -Not -Match '\{\{\w+\}\}'
        }

        It 'Writes the install script as UTF-8 with a BOM, for Windows PowerShell' {
            $bytes = [System.IO.File]::ReadAllBytes($install)
            $bytes[0..2] | Should -Be 0xEF, 0xBB, 0xBF
        }

        It 'Never restarts the computer from the install script' {
            Get-Content -LiteralPath $install -Raw | Should -Not -Match 'Restart-Computer|shutdown'
        }
    }

    It 'Escapes the pack file name into the URL' {
        $folder = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CB9 -OperatingSystem Windows10 |
            New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out

        Get-Content -LiteralPath (Join-Path $folder.FullName 'tools\chocolateyInstall.ps1') -Raw |
            Should -Match ([regex]::Escape('/Latitude%205550%20Win10%20A05.CAB'))
    }

    It 'Adds the architecture to the ID when it is not x64' {
        (Get-DellDriverPack -CatalogPath $catalog -SystemId 0D01 | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out).Name |
            Should -Be 'dell-latitude-7455-win11-arm64-driverpack'
    }

    It 'Names a WinPE package for its WinPE release' {
        (Get-DellDriverPack -CatalogPath $catalog -OperatingSystem winpe11x | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out).Name |
            Should -Be 'dell-winpe11x-driverpack'
    }

    It 'Embeds a downloaded pack and leaves the URL empty' {
        $packFile = Join-Path $TestDrive 'Latitude-5550-H0JF6_Win11_1.0_A13.exe'
        Set-Content -Path $packFile -Value 'pack'
        $pack = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC | Add-Member -NotePropertyName Path -NotePropertyValue $packFile -PassThru

        $folder = $pack | New-DellChocolateyPackage -Embed -OutputPath $out

        Test-Path -LiteralPath (Join-Path $folder.FullName 'tools\Latitude-5550-H0JF6_Win11_1.0_A13.exe') | Should -BeTrue
        Get-Content -LiteralPath (Join-Path $folder.FullName 'tools\chocolateyInstall.ps1') -Raw | Should -Match ([regex]::Escape("`$packUrl = ''"))
    }

    It 'Refuses -Embed for a pack that was not downloaded' {
        Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC | New-DellChocolateyPackage -Embed -OutputPath $out -ErrorVariable errors -ErrorAction SilentlyContinue |
            Should -BeNullOrEmpty
        $errors[0] | Should -Match 'Save-DellDriverPack'
    }

    It 'Will not replace an existing package folder without -Force' {
        $pack = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC
        $null = $pack | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out

        $pack | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $pack | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -Force | Should -Not -BeNullOrEmpty
    }

    It 'Honours -PackageId and -Version' {
        $folder = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC |
            New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -PackageId 'dell-l5550' -Version '2.0.0'

        $folder.Name | Should -Be 'dell-l5550'
        ([xml] (Get-Content -LiteralPath (Join-Path $folder.FullName 'dell-l5550.nuspec') -Raw)).package.metadata.version | Should -Be '2.0.0'
    }

    It 'Packs with choco and returns the .nupkg with -Pack' {
        Mock @module Invoke-Choco { Set-Content -Path (Join-Path $ArgumentList[3] 'dell-latitude-5550-win11-driverpack.1.0.13.nupkg') -Value '' }

        $nupkg = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -Pack

        $nupkg.Name | Should -Be 'dell-latitude-5550-win11-driverpack.1.0.13.nupkg'
        Should -Invoke @module Invoke-Choco -Times 1 -Exactly -ParameterFilter { $ArgumentList[0] -eq 'pack' }
    }

    It 'Writes nothing with -WhatIf' {
        Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC | New-DellChocolateyPackage -BaseUrl $baseUrl -OutputPath $out -WhatIf
        Test-Path -LiteralPath $out | Should -BeFalse
    }
}

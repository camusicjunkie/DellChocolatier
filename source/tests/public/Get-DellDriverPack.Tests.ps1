Describe 'Get-DellDriverPack: Unit' -Tag Unit {
    BeforeAll {
        $catalog = Join-Path $PSScriptRoot '..\fixtures\DriverPackCatalog.xml'
        $module = @{ ModuleName = 'DellChocolatier' }
        # A forgotten -CatalogPath must not reach Dell
        Mock @module Save-DellCatalog { throw 'Save-DellCatalog called without a mock' }
    }

    It 'Reads every pack in the catalog' {
        @(Get-DellDriverPack -CatalogPath $catalog).Count | Should -Be 6
    }

    It 'Finds packs by exact systemID, never by a model name shared across generations' {
        $packs = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CB9

        $packs.ReleaseId | Sort-Object | Should -Be 'H0JF6', 'W10AB', 'X1Y2Z'
        $packs.ReleaseId | Should -Not -Contain '1WRN9'
    }

    It 'Matches a model name across generations, which is why systemID is preferred' {
        (Get-DellDriverPack -CatalogPath $catalog -Model 'Latitude 5550').ReleaseId | Should -Contain '1WRN9'
    }

    It 'Accepts wildcards in -Model' {
        (Get-DellDriverPack -CatalogPath $catalog -Model 'Latitude 74*').ReleaseId | Should -Be 'ARM01'
    }

    It 'Rejects a systemID that is not four hex digits' {
        { Get-DellDriverPack -CatalogPath $catalog -SystemId 0CB } | Should -Throw
    }

    It 'Returns only the newest pack per operating system and architecture with -Latest' {
        $packs = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CB9 -Latest

        $packs.ReleaseId | Sort-Object | Should -Be 'H0JF6', 'W10AB'
    }

    It 'Filters by operating system and architecture' {
        (Get-DellDriverPack -CatalogPath $catalog -OperatingSystem Windows11 -Architecture ARM64).ReleaseId | Should -Be 'ARM01'
    }

    It 'Binds SystemId, OperatingSystem and Architecture from the pipeline' {
        $system = [pscustomobject] @{ SystemId = '0CBC'; OperatingSystem = 'Windows11'; Architecture = 'x64'; Model = 'Latitude 5550' }

        ($system | Get-DellDriverPack -CatalogPath $catalog -Latest).ReleaseId | Should -Be 'H0JF6'
    }

    It 'Returns a pack shared by two requested systemIDs once' {
        @(Get-DellDriverPack -CatalogPath $catalog -SystemId 0CB9, 0CBC -OperatingSystem Windows11 -Latest).Count | Should -Be 1
    }

    It 'Warns when no pack matches a systemID' {
        $packs = Get-DellDriverPack -CatalogPath $catalog -SystemId FFFF -WarningVariable warnings -WarningAction SilentlyContinue

        $packs | Should -BeNullOrEmpty
        $warnings | Should -Match 'FFFF'
    }

    Context 'A parsed pack' {
        BeforeAll {
            $pack = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CBC
            $spaced = Get-DellDriverPack -CatalogPath $catalog -SystemId 0CB9 -OperatingSystem Windows10
            $winpe = Get-DellDriverPack -CatalogPath $catalog -OperatingSystem winpe11x
        }

        It 'Is a DellChocolatier.DriverPack' {
            $pack.PSObject.TypeNames | Should -Contain 'DellChocolatier.DriverPack'
        }

        It 'Lists every systemID and model it supports' {
            $pack.SystemId | Should -Be '0CB9', '0CBC'
            $pack.Model | Should -Be 'Latitude 5550'
        }

        It 'Carries the SHA256 Dell published' {
            $pack.Sha256 | Should -Be ('A' * 64)
        }

        It 'Downloads over HTTPS even though the catalog advertises HTTP' {
            $pack.Uri.AbsoluteUri | Should -Be 'https://downloads.dell.com/FOLDER14993579M/1/Latitude-5550-H0JF6_Win11_1.0_A13.exe'
            $pack.InfoUri | Should -Match '^https://'
        }

        It 'Escapes spaces in the download path' {
            $spaced.Uri.AbsoluteUri | Should -Be 'https://downloads.dell.com/FOLDER12000000M/1/Latitude%205550%20Win10%20A05.CAB'
            $spaced.Name | Should -Be 'Latitude 5550 Win10 A05.CAB'
        }

        It 'Reads the format, versions and release date' {
            $pack.Format | Should -Be 'exe'
            $pack.VendorVersion | Should -Be '1.0'
            $pack.DellVersion | Should -Be 'A13'
            $pack.PackageVersion | Should -Be '1.0.13'
            $pack.Released | Should -Be ([datetime] '2026-11-06T00:05:09')
            $pack.Size | Should -Be 3861066952
        }

        It 'Leaves a WinPE pack with no systems' {
            $winpe.Type | Should -Be 'winpe'
            $winpe.SystemId | Should -BeNullOrEmpty
            $winpe.Model | Should -BeNullOrEmpty
        }
    }
}

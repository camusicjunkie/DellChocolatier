Describe 'Save-DellCatalog: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
    }

    BeforeEach {
        $cache = Join-Path $TestDrive ([guid]::NewGuid())
        Mock @module Invoke-DellDownload { Set-Content -Path $OutFile -Value 'cab' }
        Mock @module Assert-DellSignature { }
        Mock @module Invoke-Expand { Set-Content -Path (Join-Path $Destination 'DriverPackCatalog.xml') -Value '<x/>' }
    }

    It 'Downloads, verifies and extracts the catalog' {
        $xml = Save-DellCatalog -Path $cache

        $xml.FullName | Should -Be (Join-Path $cache 'DriverPackCatalog\DriverPackCatalog.xml')
        Should -Invoke @module Invoke-DellDownload -Times 1 -Exactly -ParameterFilter { $Uri.Scheme -eq 'https' }
        Should -Invoke @module Assert-DellSignature -Times 1 -Exactly
        Should -Invoke @module Invoke-Expand -Times 1 -Exactly
    }

    It 'Reuses a cached catalog younger than -MaxAge' {
        $null = Save-DellCatalog -Path $cache
        $null = Save-DellCatalog -Path $cache

        Should -Invoke @module Invoke-DellDownload -Times 1 -Exactly
    }

    It 'Downloads again with -Force' {
        $null = Save-DellCatalog -Path $cache
        $null = Save-DellCatalog -Path $cache -Force

        Should -Invoke @module Invoke-DellDownload -Times 2 -Exactly
    }

    It 'Refuses an unsigned catalog without extracting it' {
        Mock @module Assert-DellSignature { throw 'not signed' }

        { Save-DellCatalog -Path $cache } | Should -Throw '*not signed*'
        Should -Invoke @module Invoke-Expand -Times 0 -Exactly
        Get-ChildItem -Path $cache -Recurse -File | Should -BeNullOrEmpty
    }

    It 'Throws when the cab holds no catalog XML' {
        Mock @module Invoke-Expand { }
        { Save-DellCatalog -Path $cache } | Should -Throw '*did not contain*'
    }

    It 'Downloads nothing with -WhatIf' {
        Save-DellCatalog -Path $cache -WhatIf | Should -BeNullOrEmpty
        Should -Invoke @module Invoke-DellDownload -Times 0 -Exactly
    }
}

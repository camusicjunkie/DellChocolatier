Describe 'Save-DellDriverPack: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }

        function New-FakePack {
            param ($Content = 'driver pack bytes')
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($Content)
            $sha = [System.Security.Cryptography.SHA256]::Create()
            [pscustomobject] @{
                PSTypeName = 'DellChocolatier.DriverPack'
                Name       = 'Pack A13.exe'
                Uri        = [uri] 'https://downloads.dell.com/F/1/Pack%20A13.exe'
                Size       = [long] $bytes.Length
                Sha256     = -join ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('X2') })
            }
        }
    }

    BeforeEach {
        $dest = Join-Path $TestDrive ([guid]::NewGuid())
        # Writes what a real download would, without the trailing newline Set-Content adds
        Mock @module Invoke-DellDownload { [System.IO.File]::WriteAllText($OutFile, 'driver pack bytes') }
    }

    It 'Downloads a pack, verifies it and returns it with its Path' {
        $saved = New-FakePack | Save-DellDriverPack -Path $dest

        $saved.Path | Should -Be (Join-Path $dest 'Pack A13.exe')
        Test-Path -LiteralPath $saved.Path | Should -BeTrue
        Test-Path -LiteralPath "$($saved.Path).partial" | Should -BeFalse
    }

    It 'Discards a download whose hash does not match the catalog' {
        Mock @module Invoke-DellDownload { [System.IO.File]::WriteAllText($OutFile, 'tampered') }

        $saved = New-FakePack | Save-DellDriverPack -Path $dest -ErrorVariable errors -ErrorAction SilentlyContinue

        $saved | Should -BeNullOrEmpty
        $errors[0] | Should -Match 'SHA256 mismatch'
        Get-ChildItem -LiteralPath $dest -File | Should -BeNullOrEmpty
    }

    It 'Reuses a verified copy without downloading it again' {
        $null = New-FakePack | Save-DellDriverPack -Path $dest
        $null = New-FakePack | Save-DellDriverPack -Path $dest

        Should -Invoke @module Invoke-DellDownload -Times 1 -Exactly
    }

    It 'Downloads again over a copy that does not match' {
        $null = New-Item -Path $dest -ItemType Directory
        [System.IO.File]::WriteAllText((Join-Path $dest 'Pack A13.exe'), 'truncated')

        $saved = New-FakePack | Save-DellDriverPack -Path $dest

        Should -Invoke @module Invoke-DellDownload -Times 1 -Exactly
        [System.IO.File]::ReadAllText($saved.Path) | Should -Be 'driver pack bytes'
    }

    It 'Refuses a pack with no published hash' {
        $pack = New-FakePack
        $pack.Sha256 = $null

        $pack | Save-DellDriverPack -Path $dest -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'Downloads nothing with -WhatIf' {
        New-FakePack | Save-DellDriverPack -Path $dest -WhatIf | Should -BeNullOrEmpty
        Should -Invoke @module Invoke-DellDownload -Times 0 -Exactly
    }
}

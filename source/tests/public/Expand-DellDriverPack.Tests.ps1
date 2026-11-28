Describe 'Expand-DellDriverPack: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
    }

    BeforeEach {
        $root = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -Path $root -ItemType Directory
        $cab = Join-Path $root 'Pack A05.cab'
        $exe = Join-Path $root 'Pack-A13.exe'
        Set-Content -Path $cab, $exe -Value 'pack'

        $writeInf = { $null = New-Item -Path (Join-Path $Destination 'net\x64') -ItemType Directory -Force; Set-Content -Path (Join-Path $Destination 'net\x64\net.inf') -Value '' }
        Mock @module Invoke-Expand $writeInf
        Mock @module Invoke-DellPackExtract { & $writeInf; 0 }.GetNewClosure()
        Mock @module Assert-DellSignature { }
    }

    It 'Extracts a cab with expand.exe beside the pack' {
        $folder = Expand-DellDriverPack -Path $cab

        $folder.FullName | Should -Be (Join-Path $root 'Pack A05')
        Should -Invoke @module Invoke-Expand -Times 1 -Exactly
        Should -Invoke @module Invoke-DellPackExtract -Times 0 -Exactly
    }

    It 'Checks an exe for Dell''s signature before running it' {
        $null = Expand-DellDriverPack -Path $exe -Destination (Join-Path $root 'out')

        Should -Invoke @module Assert-DellSignature -Times 1 -Exactly -ParameterFilter { $Path -eq $exe }
        Should -Invoke @module Invoke-DellPackExtract -Times 1 -Exactly
    }

    It 'Never runs an exe that is not signed by Dell' {
        Mock @module Assert-DellSignature { throw 'signed, but not by Dell' }

        Expand-DellDriverPack -Path $exe -ErrorVariable errors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $errors[0] | Should -Match 'not by Dell'
        Should -Invoke @module Invoke-DellPackExtract -Times 0 -Exactly
    }

    It 'Fails when the exe exits with <Code>' -TestCases @(@{ Code = 1 }, @{ Code = 1223 }) {
        Mock @module Invoke-DellPackExtract { $Code }.GetNewClosure()

        Expand-DellDriverPack -Path $exe -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'Fails when extraction yields no .inf files' {
        Mock @module Invoke-Expand { }

        Expand-DellDriverPack -Path $cab -ErrorVariable errors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $errors[0] | Should -Match 'no \.inf'
    }

    It 'Will not extract into a folder that is not empty without -Force' {
        $out = Join-Path $root 'out'
        $null = New-Item -Path $out -ItemType Directory
        Set-Content -Path (Join-Path $out 'old.txt') -Value ''

        Expand-DellDriverPack -Path $cab -Destination $out -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        Expand-DellDriverPack -Path $cab -Destination $out -Force | Should -Not -BeNullOrEmpty
    }

    It 'Binds Path from Save-DellDriverPack output' {
        ([pscustomobject] @{ Path = $cab } | Expand-DellDriverPack).Name | Should -Be 'Pack A05'
    }
}

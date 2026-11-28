Describe 'Assert-FileHash: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
        $file = Join-Path $TestDrive 'pack.exe'
        [System.IO.File]::WriteAllText($file, 'abc')
        # SHA256 of the three bytes 'abc'
        $abc = 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD'
    }

    It 'Passes a matching hash, in either case' {
        InModuleScope @module -Parameters @{ File = $file; Hash = $abc.ToLowerInvariant() } {
            param ($File, $Hash)
            Assert-FileHash -Path $File -Sha256 $Hash
        }
    }

    It 'Throws on a mismatch' {
        { InModuleScope @module -Parameters @{ File = $file } { param ($File) Assert-FileHash -Path $File -Sha256 ('0' * 64) } } |
            Should -Throw '*mismatch*'
    }

    It 'Throws when there is no hash to check' {
        { InModuleScope @module -Parameters @{ File = $file } { param ($File) Assert-FileHash -Path $File -Sha256 '' } } |
            Should -Throw '*No SHA256*'
    }
}

Describe 'Assert-DellSignature: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }

        function Set-FakeSignature {
            param ($Status = 'Valid', $Subject)
            Mock @module Get-AuthenticodeSignature {
                [pscustomobject] @{
                    Status            = $Status
                    StatusMessage     = 'fake'
                    SignerCertificate = [pscustomobject] @{ Subject = $Subject }
                }
            }.GetNewClosure()
        }
    }

    It 'Accepts a valid signature from <Subject>' -TestCases @(
        @{ Subject = 'CN=Dell Technologies Inc., OU=DUP Client Creation Service, O=Dell Technologies Inc., L=Round Rock, S=Texas, C=US' }
        @{ Subject = 'CN=Dell Inc, O=Dell Inc, L=Round Rock, S=Texas, C=US' }
    ) {
        Set-FakeSignature -Subject $Subject
        InModuleScope @module { Assert-DellSignature -Path 'C:\pack.exe' }
    }

    It 'Rejects a signature that is <Status>' -TestCases @(@{ Status = 'NotSigned' }, @{ Status = 'HashMismatch' }) {
        Set-FakeSignature -Status $Status -Subject 'CN=Dell Inc, O=Dell Inc'
        { InModuleScope @module { Assert-DellSignature -Path 'C:\pack.exe' } } | Should -Throw '*not validly signed*'
    }

    It 'Rejects a valid signature from someone else, even one naming Dell elsewhere' {
        Set-FakeSignature -Subject 'CN=Dell Inc Drivers, O=Contoso Ltd, C=US'
        { InModuleScope @module { Assert-DellSignature -Path 'C:\pack.exe' } } | Should -Throw '*not by Dell*'
    }
}

Describe 'Invoke-DellDownload: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
    }

    BeforeEach {
        Mock @module Invoke-WebRequest { }
        Mock @module Start-Sleep { }
    }

    It 'Refuses a plain HTTP URL' {
        { InModuleScope @module { Invoke-DellDownload -Uri 'http://downloads.dell.com/catalog/DriverPackCatalog.cab' -OutFile 'x' } } |
            Should -Throw '*Refusing*'
        Should -Invoke @module Invoke-WebRequest -Times 0 -Exactly
    }

    It 'Retries a failed download before giving up' {
        Mock @module Invoke-WebRequest { throw 'timeout' }

        { InModuleScope @module { Invoke-DellDownload -Uri 'https://downloads.dell.com/x.cab' -OutFile 'x' -RetryCount 3 } } |
            Should -Throw '*after 3 attempt*'
        Should -Invoke @module Invoke-WebRequest -Times 3 -Exactly
    }

    It 'Stops retrying once a download succeeds' {
        InModuleScope @module { Invoke-DellDownload -Uri 'https://downloads.dell.com/x.cab' -OutFile 'x' }
        Should -Invoke @module Invoke-WebRequest -Times 1 -Exactly
    }
}

Describe 'Expand-Template: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
    }

    It 'Inserts values literally, including $ and regex syntax' {
        $dest = Join-Path $TestDrive 'uninstall.ps1'
        InModuleScope @module -Parameters @{ Dest = $dest } {
            param ($Dest)
            Expand-Template -Name 'dcu\chocolateyInstall.ps1' -Destination $Dest -Token @{ UpdateType = '$1 \d+ $(x)' }
        }
        Get-Content -LiteralPath $dest -Raw | Should -Match ([regex]::Escape("'`$1 \d+ `$(x)'"))
    }

    It 'Throws when a token has no value' {
        { InModuleScope @module { Expand-Template -Name 'dcu\chocolateyInstall.ps1' -Destination (Join-Path $TestDrive 'x.ps1') -Token @{} } } |
            Should -Throw '*UpdateType*'
    }
}

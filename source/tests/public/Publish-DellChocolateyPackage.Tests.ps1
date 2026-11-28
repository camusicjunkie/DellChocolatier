Describe 'Publish-DellChocolateyPackage: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
        $source = 'https://proget.example.com/nuget/choco/'
    }

    BeforeEach {
        $nupkg = Join-Path $TestDrive 'dell-latitude-5550-win11-driverpack.1.0.13.nupkg'
        Set-Content -Path $nupkg -Value ''
        Mock @module Invoke-Choco { }
    }

    It 'Pushes to the given source' {
        $result = Publish-DellChocolateyPackage -Path $nupkg -Source $source

        $result.Status | Should -Be 'Pushed'
        Should -Invoke @module Invoke-Choco -Times 1 -Exactly -ParameterFilter {
            $ArgumentList[0] -eq 'push' -and $ArgumentList[1] -eq $nupkg -and $ArgumentList[3] -eq $source -and $ArgumentList -notcontains '--api-key'
        }
    }

    It 'Passes the API key when given' {
        $key = ConvertTo-SecureString -String 'secret' -AsPlainText -Force
        $null = Publish-DellChocolateyPackage -Path $nupkg -Source $source -ApiKey $key

        Should -Invoke @module Invoke-Choco -ParameterFilter { $ArgumentList[-2] -eq '--api-key' -and $ArgumentList[-1] -eq 'secret' }
    }

    It 'Binds FullName from Get-ChildItem' {
        (Get-Item -LiteralPath $nupkg | Publish-DellChocolateyPackage -Source $source).Status | Should -Be 'Pushed'
    }

    It 'Reports a failed push and carries on' {
        Mock @module Invoke-Choco { throw 'choco push exited with code 1' } -ParameterFilter { $ArgumentList[1] -like '*bad*' }
        $bad = Join-Path $TestDrive 'bad.1.0.0.nupkg'
        Set-Content -Path $bad -Value ''

        $results = Publish-DellChocolateyPackage -Path $bad, $nupkg -Source $source -WarningAction SilentlyContinue

        $results.Status | Should -Be 'Failed', 'Pushed'
        $results[0].Message | Should -Match 'exited with code 1'
    }

    It 'Reports a missing package as failed' {
        (Publish-DellChocolateyPackage -Path (Join-Path $TestDrive 'missing.nupkg') -Source $source -WarningAction SilentlyContinue).Status |
            Should -Be 'Failed'
    }

    It 'Pushes nothing with -WhatIf' {
        Publish-DellChocolateyPackage -Path $nupkg -Source $source -WhatIf | Should -BeNullOrEmpty
        Should -Invoke @module Invoke-Choco -Times 0 -Exactly
    }
}

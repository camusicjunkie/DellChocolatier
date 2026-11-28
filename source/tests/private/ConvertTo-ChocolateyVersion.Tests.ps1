Describe 'ConvertTo-ChocolateyVersion: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
    }

    It 'Maps <VendorVersion> <DellVersion> to <Expected>' -TestCases @(
        @{ VendorVersion = '1.0'; DellVersion = 'A13'; Expected = '1.0.13' }
        @{ VendorVersion = '1.0'; DellVersion = 'A00'; Expected = '1.0.0' }
        @{ VendorVersion = '1.0'; DellVersion = 'A07'; Expected = '1.0.7' }
        @{ VendorVersion = '2'; DellVersion = 'X01'; Expected = '2.0.1' }
        @{ VendorVersion = '1.2.3'; DellVersion = 'A10'; Expected = '1.2.3.10' }
    ) {
        InModuleScope @module -Parameters $_ {
            param ($VendorVersion, $DellVersion)
            ConvertTo-ChocolateyVersion -VendorVersion $VendorVersion -DellVersion $DellVersion
        } | Should -Be $Expected
    }

    It 'Sorts later Dell revisions higher' {
        InModuleScope @module {
            [version] (ConvertTo-ChocolateyVersion -VendorVersion '1.0' -DellVersion 'A10') -gt
                [version] (ConvertTo-ChocolateyVersion -VendorVersion '1.0' -DellVersion 'A09')
        } | Should -BeTrue
    }

    It 'Rejects <DellVersion>' -TestCases @(@{ DellVersion = '13' }, @{ DellVersion = 'A' }, @{ DellVersion = 'A1b' }) {
        { InModuleScope @module -Parameters $_ { param ($DellVersion) ConvertTo-ChocolateyVersion -VendorVersion '1.0' -DellVersion $DellVersion } } |
            Should -Throw
    }
}

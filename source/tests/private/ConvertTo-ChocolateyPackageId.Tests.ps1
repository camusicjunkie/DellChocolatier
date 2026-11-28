Describe 'ConvertTo-ChocolateyPackageId: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
    }

    It 'Builds <Expected>' -TestCases @(
        @{ Part = 'dell', 'Latitude 5550', 'win11', 'driverpack'; Expected = 'dell-latitude-5550-win11-driverpack' }
        @{ Part = 'dell', 'Precision 3581 / 3590', 'win10'; Expected = 'dell-precision-3581-3590-win10' }
        @{ Part = 'dell', 'win8.1'; Expected = 'dell-win8-1' }
        @{ Part = '  Dell ', '--Pro--'; Expected = 'dell-pro' }
    ) {
        InModuleScope @module -Parameters $_ {
            param ($Part)
            ConvertTo-ChocolateyPackageId -Part $Part
        } | Should -Be $Expected
    }

    It 'Rejects parts with no letters or digits' {
        { InModuleScope @module { ConvertTo-ChocolateyPackageId -Part '--', ' ' } } | Should -Throw
    }
}

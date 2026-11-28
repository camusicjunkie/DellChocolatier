Describe 'Get-DellSystem: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }

        function Set-FakeCim {
            param ($Sku = '0CB9', $Build = 26100, $Arch = 9, $Manufacturer = 'Dell Inc.', $WmiSku = $null)
            Mock @module Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' } {
                [pscustomobject] @{ Name = 'PC042'; Manufacturer = $Manufacturer; Model = 'Latitude 5550'; SystemSKUNumber = $Sku }
            }.GetNewClosure()
            Mock @module Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' } {
                [pscustomobject] @{ BuildNumber = "$Build" }
            }.GetNewClosure()
            Mock @module Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Processor' } {
                [pscustomobject] @{ Architecture = $Arch }
            }.GetNewClosure()
            Mock @module Get-CimInstance -ParameterFilter { $ClassName -eq 'MS_SystemInformation' } {
                [pscustomobject] @{ SystemSKU = $WmiSku }
            }.GetNewClosure()
        }
    }

    It 'Reports the SystemSKUNumber as the systemID' {
        Set-FakeCim
        $system = Get-DellSystem

        $system.SystemId | Should -Be '0CB9'
        $system.Model | Should -Be 'Latitude 5550'
        $system.PSObject.TypeNames | Should -Contain 'DellChocolatier.System'
    }

    It 'Reports build <Build> as <Expected>' -TestCases @(
        @{ Build = 19045; Expected = 'Windows10' }
        @{ Build = 22000; Expected = 'Windows11' }
        @{ Build = 26100; Expected = 'Windows11' }
    ) {
        Set-FakeCim -Build $Build
        (Get-DellSystem).OperatingSystem | Should -Be $Expected
    }

    It 'Reports processor architecture <Arch> as <Expected>' -TestCases @(
        @{ Arch = 0; Expected = 'x86' }
        @{ Arch = 9; Expected = 'x64' }
        @{ Arch = 12; Expected = 'ARM64' }
    ) {
        Set-FakeCim -Arch $Arch
        (Get-DellSystem).Architecture | Should -Be $Expected
    }

    It 'Falls back to MS_SystemInformation when SystemSKUNumber is empty' {
        Set-FakeCim -Sku '' -WmiSku '0646'
        (Get-DellSystem).SystemId | Should -Be '0646'
    }

    It 'Warns about a computer not made by Dell' {
        Set-FakeCim -Manufacturer 'Contoso'
        $null = Get-DellSystem -WarningVariable warnings -WarningAction SilentlyContinue
        $warnings | Should -Match 'not Dell'
    }

    It 'Writes an error rather than throwing when CIM fails' {
        Mock @module Get-CimInstance { throw 'Access denied' }
        $result = Get-DellSystem -ErrorVariable errors -ErrorAction SilentlyContinue

        $result | Should -BeNullOrEmpty
        $errors[0] | Should -Match 'Access denied'
    }
}

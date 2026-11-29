Describe 'DellChocolatier module: Unit' -Tag Unit {
    BeforeAll {
        $sourceRoot = Split-Path -Parent $PSScriptRoot
        $publicNames = @(Get-ChildItem -Path (Join-Path $sourceRoot 'Public') -Filter '*.ps1' -File | ForEach-Object BaseName)
        $moduleInfo = Get-Module -Name DellChocolatier
    }

    It 'Exports exactly the Public functions' {
        @($moduleInfo.ExportedFunctions.Keys | Sort-Object) | Should -Be @($publicNames | Sort-Object)
    }

    It 'Ships every template with the built module' {
        foreach ($template in 'package.nuspec', 'driverpack\chocolateyInstall.ps1', 'driverpack\chocolateyUninstall.ps1',
            'driverpack\update.ps1', 'dcu\chocolateyInstall.ps1', 'dcu\chocolateyUninstall.ps1') {
            Join-Path $moduleInfo.ModuleBase "templates\$template" | Should -Exist
        }
    }

    It 'Gives every exported function help with an example' {
        foreach ($name in $publicNames) {
            $help = Get-Help -Name $name -Full
            $help.Synopsis | Should -Not -BeNullOrEmpty -Because "$name needs a synopsis"
            $help.Examples | Should -Not -BeNullOrEmpty -Because "$name needs an example"
        }
    }
}

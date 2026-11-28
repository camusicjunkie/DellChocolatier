@{
    RootModule        = 'DellChocolatier.psm1'

    # Replaced at build time with the version GitVersion derives
    ModuleVersion     = '0.0.0'

    GUID              = '6c6b06f1-2985-4afd-99b5-55f3b390c5da'
    Author            = 'John Steele'
    CompanyName       = 'Unknown'
    Copyright         = '(c) 2026 John Steele. All rights reserved.'
    Description       = 'Turns Dell driver packs into Chocolatey packages: finds the right pack by SystemSKU in the Dell catalog, verifies its hash and signature, and renders install-ready packages for internal feeds.'
    PowerShellVersion = '5.1'

    # Always empty in source; Build-Module fills these in from source/Public
    FunctionsToExport = @()
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData       = @{
        PSData = @{
            Tags         = 'Dell', 'Drivers', 'Chocolatey', 'DriverPack', 'Deployment', 'Windows'
            LicenseUri   = 'https://github.com/camusicjunkie/DellChocolatier/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/camusicjunkie/DellChocolatier'
            ReleaseNotes = 'https://github.com/camusicjunkie/DellChocolatier/releases'
        }
    }
}

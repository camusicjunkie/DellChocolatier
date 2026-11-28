@{
    PSDependOptions  = @{
        AddToPath = $True
        Target    = 'build/modules'
        Tags      = 'Build'
    }

    # Pinned, so a new release of a build tool cannot change a build of the same commit
    ModuleBuilder    = '3.2.18'
    InvokeBuild      = '5.14.23'
    Pester           = '6.2.0'
    PSScriptAnalyzer = '1.25.0'
}

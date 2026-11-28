@{
    ModuleManifest  = 'DellChocolatier.psd1'
    OutputDirectory = '../build'
    # templates holds the nuspec and install scripts the New-*Package functions render
    CopyPaths       = '../README.md', '../LICENSE', 'templates'
    Prefix          = 'prefix.ps1'
}

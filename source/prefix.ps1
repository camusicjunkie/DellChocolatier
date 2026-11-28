# Runs once when the module loads, ahead of every function. Module-wide script-scope data
# (constants, imported .psd1 data, argument completers) goes here.

# HTTPS only: http:// is a 301 to https, and ftp.dell.com no longer resolves
$script:DriverPackCatalogUri = 'https://downloads.dell.com/catalog/DriverPackCatalog.cab'

# Dell signs its catalogs and pack EXEs as Dell Inc (older) or Dell Technologies Inc (current)
$script:DellSignerPattern = '\bO="?Dell (Technologies )?Inc\b'

$script:CacheRoot = Join-Path ([System.IO.Path]::GetTempPath()) 'DellChocolatier'

# ModuleBuilder inlines this file into the built psm1, so $PSScriptRoot is the built module folder
$script:TemplateRoot = Join-Path $PSScriptRoot 'templates'

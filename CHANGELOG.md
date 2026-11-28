# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- `Get-DellSystem`, `Save-DellCatalog`, `Get-DellDriverPack`, `Save-DellDriverPack`,
  `Expand-DellDriverPack`, `New-DellChocolateyPackage`, `New-DellCommandUpdatePackage` and
  `Publish-DellChocolateyPackage`.
- Driver pack and Dell Command | Update package templates, with systemID guards, SHA256 checksums,
  per-INF pnputil staging and exit code 3010 in place of restarts.
- PSScriptAnalyzer settings with Windows PowerShell 5.1 compatibility rules, and pinned build
  dependencies.

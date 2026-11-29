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
- `New-DellChocolateyPackage -AutoUpdate` writes a Chocolatey-AU `update.ps1` that moves the
  package to Dell's newer packs, saving each verified pack to `-PackPath` (and to an optional
  `au_PublishDellPack` hook) before building the package that points at it.
- Downloads go through BITS, with a progress bar, resumption of interrupted transfers (including after Ctrl+C) and a stall timeout. Where BITS cannot run, a resumable HTTP download with read timeouts takes over.
- A `PackageVersion` property on `Get-DellDriverPack` output: the version a package of that pack gets.

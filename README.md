# DellChocolatier

A chocolatier turns raw chocolate into finished pieces; this module turns Dell driver packs into
Chocolatey packages. It finds the right pack for a machine in Dell's driver pack catalog, verifies
it against the hash and signature Dell publishes, and renders a package whose install script
stages the drivers safely and reports, rather than takes, the restart.

```powershell
Get-DellSystem |
    Get-DellDriverPack -Latest |
    New-DellChocolateyPackage -BaseUrl https://proget.example.com/endpoints/dell/content -OutputPath D:\Packages -Pack |
    Publish-DellChocolateyPackage -Source https://proget.example.com/nuget/choco/
```

## Installation

After the first release:

```powershell
Install-Module -Name DellChocolatier -Scope CurrentUser
```

Until then, build it from source (see [Building](#building)) and import
`build/DellChocolatier/<version>/DellChocolatier.psd1`. Windows only, on Windows PowerShell 5.1 or
PowerShell 7. Packing and pushing need [Chocolatey CLI](https://chocolatey.org/install) 2.x.

## Commands

| Command | What it does |
| --- | --- |
| `Get-DellSystem` | Reads a computer's SystemSKUNumber (Dell's systemID), model, Windows release and architecture, locally or over a CIM session |
| `Save-DellCatalog` | Downloads `DriverPackCatalog.cab` over HTTPS, refuses it unless Dell signed it, extracts and caches the XML |
| `Get-DellDriverPack` | Finds packs by systemID (or model name), operating system and architecture; `-Latest` keeps the newest |
| `Save-DellDriverPack` | Downloads packs with BITS (progress, resume after Ctrl+C or a dropped connection) and keeps them only if their SHA256 matches the catalog; re-verifies copies already on disk |
| `Expand-DellDriverPack` | Extracts a `.cab` pack with `expand.exe`, or a Dell-signed `.exe` pack with `/s /e=`, and checks INFs came out |
| `New-DellChocolateyPackage` | Renders and optionally packs a package per driver pack, downloading from an internal URL or with the pack embedded |
| `New-DellCommandUpdatePackage` | Renders a package that runs Dell Command \| Update's `dcu-cli /applyUpdates` instead of a fixed pack |
| `Publish-DellChocolateyPackage` | Runs `choco push` to a feed, one result row per package |

Every command that downloads, writes or runs something supports `-WhatIf`. `Get-Help <command> -Full`
has examples for each.

## What a driver pack package does

`New-DellChocolateyPackage` names the package after Chocolatey's conventions
(`dell-latitude-5550-win11-driverpack`) and versions it from Dell's (`1.0` `A13` becomes `1.0.13`),
so each Dell revision upgrades the last. Its install script:

1. **Refuses the wrong machine.** It throws unless the computer's SystemSKUNumber is one of the
   pack's systemIDs. Model names are not enough: Dell's catalog lists a 2015 "Latitude 5550"
   (systemID `0646`) and the 2024 one (`0CB9`, `0CBC`) under the same name.
2. **Gets the pack with its hash checked.** From `-BaseUrl` with `Get-ChocolateyWebFile` and
   `ChecksumType sha256`, or from inside the package with `-Embed`, where the script checks the same
   SHA256 itself.
3. **Extracts and stages the drivers.** It extracts to a short folder under `%SystemDrive%` to stay
   under MAX_PATH, then runs `pnputil /add-driver <inf> /install` one INF at a time. Exit code 259
   (no matching device, or already up to date) counts as success. A failing INF is a warning; only
   every INF failing fails the package.
4. **Reports the restart.** pnputil's 3010 or 1641 makes the package exit 3010. It never restarts the
   computer: the management agent (Chocolatey Central Management, Intune, your RMM) decides when.

Uninstalling leaves the drivers in place, because removing them could leave devices with no driver.

`New-DellCommandUpdatePackage` is the alternative for machines that can reach Dell: rather than a
pinned set of drivers, it applies whatever Dell currently lists for the model with
`-reboot=disable`, maps DCU's exit codes 1 and 5 to 3010 and 500 (no updates) to success, and
depends on a Dell Command | Update package (`dellcommandupdate` by default).

## Keeping packages current with Chocolatey-AU

`New-DellChocolateyPackage -AutoUpdate` also writes a
[Chocolatey-AU](https://github.com/chocolatey-community/chocolatey-au) `update.ps1` beside the
nuspec. It sits outside `tools`, so it is not packed into the `.nupkg`. Each run looks up the newest
pack for the package's first systemID, Windows release and architecture. When Dell has released a
newer revision, the script:

1. downloads it and checks it against the catalog's SHA256 (`Save-DellDriverPack`);
2. for a `-BaseUrl` package, saves it to `-PackPath`, the folder behind `-BaseUrl`, so it is on
   the feed before the package that points at it. If you define a global `au_PublishDellPack`
   function, the script calls it with the saved pack, so you can upload it anywhere else (a ProGet
   asset directory, Artifactory);
3. renders the package afresh with `New-DellChocolateyPackage`, rather than patching it with
   regexes, and lets AU set the version and run `choco pack`.

```powershell
Install-Module Chocolatey-AU   # on the build server, beside DellChocolatier

# Once per model: start the package from the current pack
Get-DellDriverPack -SystemId 0CB9 -OperatingSystem Windows11 -Latest |
    Save-DellDriverPack -Path \\files\dell-packs |
    New-DellChocolateyPackage -BaseUrl https://files.example.com/dell-packs -OutputPath D:\au-packages `
        -AutoUpdate -PackPath \\files\dell-packs

# On a schedule: update every package and push what changed
Set-Location D:\au-packages
$env:au_PushUrl = 'https://proget.example.com/nuget/choco/'
$env:api_key = '<feed API key>'
Update-AUPackages -Options ([ordered] @{ Push = $true; NoCheckChocoVersion = $true })
```

`update.ps1` calls `Update-Package -ChecksumFor none -NoCheckChocoVersion`. The first is needed
because AU's automatic checksum runs `chocolateyInstall.ps1`, which would download the pack on the
build server and fail its systemID guard there; the SHA256 comes from Dell's catalog instead. The
second is needed because otherwise AU checks the version against the community repository, not
your feed. `-Embed` packages work the same way, with the new pack replacing the old one in
`tools`. If you keep the package folders in git, ignore `*.nupkg` and the embedded `tools/*.exe` and
`tools/*.cab` files.

## Before you rely on it

- **Internal feeds only.** Driver packs are Dell's software and run to several gigabytes. Host the
  pack files and the packages on your own feed (ProGet, Nexus, Artifactory, a file share), never the
  Chocolatey community repository.
- **Upload the pack under its catalog name.** With `-BaseUrl`, the package downloads
  `<BaseUrl>/<pack file name>`. Use `Save-DellDriverPack` to fetch and verify it, then upload that file.
- **No feature-update granularity.** The catalog has one `Windows11` pack per systemID, not one per
  24H2 or 25H2.
- **Two models can map to one ID.** Across the live catalog, one pair of current packs (two
  different Latitude 7350s) would get the same generated ID. Pass `-PackageId` for those.
- **Test a package on one machine first.** The unit tests cover the module and check the generated
  scripts parse, but they do not install drivers on hardware.

## Building

The module source lives in `source/`, one function per file under `Public/` and `Private/`.
ModuleBuilder combines them into a single `.psm1` in `build/DellChocolatier/<version>/` and fills
in the exported functions and aliases from `Public/`. `source/prefix.ps1` runs ahead of every
function when the module loads. Tests are in `source/tests/` and run against the built module, so
what is tested is what ships.

```powershell
# First time: install the build dependencies into build/modules
./build.ps1 -ResolveDependency -Task Noop

# Build at 0.0.0 and run some or all of the tests, without coverage
./build.ps1 -Task QuickTest -TestPath ./source/tests/public
./build.ps1 -Task QuickTest

# Lint, build at the GitVersion version, and run every test with coverage
./build.ps1
```

| Task | What it does |
| --- | --- |
| `.` (default) | `Clean`, `Analyze`, `Build`, `Test` |
| `Analyze` | PSScriptAnalyzer over `source/Public`, `source/Private` and `prefix.ps1`; on PowerShell 7 beside Windows PowerShell, also checks 5.1 can parse every script |
| `Build` | Builds at the version GitVersion derives (needs `gitversion` on `PATH`) |
| `DevBuild` | Builds at `0.0.0`, no GitVersion needed |
| `Test` | Runs every test against the built module, with code coverage and NUnit results in `build/` |
| `QuickTest` | `DevBuild`, then the tests in `-TestPath` (or all of them), without coverage |
| `Defects` | `DevBuild`, then only the tests tagged `KnownDefect` |
| `Publish` | Publishes the built module to the PowerShell Gallery, using `-NuGetApiKey` or `$env:NuGetApiKey` |

The manifest in `source/` keeps `ModuleVersion` at `0.0.0` and its export lists empty; the build
sets both. A test tagged `KnownDefect` describes a defect not yet fixed: it is left out of every
task but `Defects`, so a clean run means no regressions rather than no known problems.

### Releasing

CI (`.github/workflows/ci.yml`) runs `Build` and `Test` on Windows PowerShell 5.1 and PowerShell 7,
and `Analyze` on 7, for every push and pull request to `main`.

To release, tag `main` with the version and push the tag:

```powershell
git tag v0.1.0
git push origin v0.1.0
```

`.github/workflows/release.yml` then builds, tests, checks that the tag matches the version
GitVersion derives, publishes to the PowerShell Gallery, and creates a GitHub release with
generated notes. GitVersion's `next-version` in `GitVersion.yml` sets the version until the first
tag exists.

## Credits

Inspired by the Dell section of Chocolatey's
["Deploy Drivers Dependably"](https://github.com/chocolatey-community/chocolatey-webinars/tree/main/DeployDriversDependably)
webinar, which showed driver packs as Chocolatey packages. This is a clean-room rewrite, built from Dell's
catalog schema and Dell, Microsoft and Chocolatey documentation, and shares no code with the webinar.

## License

[MIT](LICENSE)

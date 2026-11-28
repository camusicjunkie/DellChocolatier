function Publish-DellChocolateyPackage {
    <#
    .SYNOPSIS
        Pushes packages to a Chocolatey feed.

    .DESCRIPTION
        Runs choco push for each .nupkg. Chocolatey CLI 2 has no default push source, so -Source
        is required. Without -ApiKey, choco uses the key stored for that source with
        choco apikey add.

        Returns one row per package with its Status, Pushed or Failed, and carries on past a
        failure.

    .EXAMPLE
        Get-DellDriverPack -SystemId 0CB9 -OperatingSystem Windows11 -Latest |
            New-DellChocolateyPackage -BaseUrl https://proget.example.com/endpoints/dell/content -OutputPath D:\Packages -Pack |
            Publish-DellChocolateyPackage -Source https://proget.example.com/nuget/choco/

        Builds, packs and pushes with the stored API key.

    .EXAMPLE
        $key = Read-Host -AsSecureString -Prompt 'API key'
        Get-ChildItem D:\Packages\*.nupkg | Publish-DellChocolateyPackage -Source https://nexus.example.com/repository/choco/ -ApiKey $key

        Pushes every package with a key typed at the prompt.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param (
        # The .nupkg files
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [string[]] $Path,

        # The feed's push URL
        [Parameter(Mandatory)]
        [ValidateScript({ $_.IsAbsoluteUri })]
        [uri] $Source,

        # The feed's API key; the key stored for -Source when not given
        [securestring] $ApiKey
    )

    begin {
        $keyArgs = @()
        if ($ApiKey) {
            $keyArgs = '--api-key', (New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList 'key', $ApiKey).GetNetworkCredential().Password
        }
    }

    process {
        foreach ($item in $Path) {
            if (-not $PSCmdlet.ShouldProcess($item, "Push to $Source")) {
                continue
            }

            $status = 'Pushed'
            $message = $null
            try {
                if (-not (Test-Path -LiteralPath $item -PathType Leaf)) {
                    throw "$item does not exist."
                }
                $null = Invoke-Choco -ArgumentList (@('push', $item, '--source', $Source.AbsoluteUri) + $keyArgs)
            }
            catch {
                $status = 'Failed'
                $message = $_.Exception.Message
                Write-Warning "Could not push ${item}: $message"
            }

            [pscustomobject] @{
                Path    = $item
                Source  = $Source
                Status  = $status
                Message = $message
            }
        }
    }
}

Describe 'Invoke-DellDownload: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
        $https = 'https://downloads.dell.com/x.cab'
    }

    BeforeEach {
        Mock @module Invoke-BitsDownload { }
        Mock @module Invoke-HttpDownload { }
        Mock @module Start-Sleep { }
    }

    It 'Refuses a plain HTTP URL' {
        { InModuleScope @module { Invoke-DellDownload -Uri 'http://downloads.dell.com/catalog/DriverPackCatalog.cab' -OutFile 'x' } } |
            Should -Throw '*Refusing*'
        Should -Invoke @module Invoke-BitsDownload -Times 0 -Exactly
        Should -Invoke @module Invoke-HttpDownload -Times 0 -Exactly
    }

    It 'Downloads with BITS when it can' {
        InModuleScope @module -Parameters @{ Uri = $https } { param ($Uri) Invoke-DellDownload -Uri $Uri -OutFile 'x' }

        Should -Invoke @module Invoke-BitsDownload -Times 1 -Exactly
        Should -Invoke @module Invoke-HttpDownload -Times 0 -Exactly
    }

    It 'Falls back to HTTP when BITS cannot run here' {
        Mock @module Invoke-BitsDownload { throw (New-Object System.NotSupportedException 'no BITS in a remote session') }

        InModuleScope @module -Parameters @{ Uri = $https } { param ($Uri) Invoke-DellDownload -Uri $Uri -OutFile 'x' }

        Should -Invoke @module Invoke-HttpDownload -Times 1 -Exactly
    }

    It 'Does not retry over HTTP a download BITS tried and failed' {
        Mock @module Invoke-BitsDownload { throw 'BITS could not download: 404' }

        { InModuleScope @module -Parameters @{ Uri = $https } { param ($Uri) Invoke-DellDownload -Uri $Uri -OutFile 'x' } } |
            Should -Throw '*404*'
        Should -Invoke @module Invoke-HttpDownload -Times 0 -Exactly
    }

    It 'Retries a failed HTTP download before giving up' {
        Mock @module Invoke-BitsDownload { throw (New-Object System.NotSupportedException 'no BITS') }
        Mock @module Invoke-HttpDownload { throw 'timeout' }

        { InModuleScope @module -Parameters @{ Uri = $https } { param ($Uri) Invoke-DellDownload -Uri $Uri -OutFile 'x' -RetryCount 3 } } |
            Should -Throw '*after 3 attempt*'
        Should -Invoke @module Invoke-HttpDownload -Times 3 -Exactly
    }
}

Describe 'Invoke-BitsDownload: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
        $uri = 'https://downloads.dell.com/F/1/Pack-A13.exe'

        # A BITS job as Get-BitsTransfer reports it, one state per poll
        function Set-FakeBits {
            param ([string[]] $State, [long[]] $Bytes = @(0), $Existing)

            # Not $bytes: variable names ignore case, so it would be the [long[]] parameter
            $stateQueue = New-Object System.Collections.Queue (, $State)
            $byteQueue = New-Object System.Collections.Queue (, $Bytes)
            $jobId = [guid]::NewGuid()
            $poll = {
                $s = if ($stateQueue.Count -gt 1) { $stateQueue.Dequeue() } else { $stateQueue.Peek() }
                $b = if ($byteQueue.Count -gt 1) { $byteQueue.Dequeue() } else { $byteQueue.Peek() }
                [pscustomobject] @{ JobId = $jobId; JobState = $s; BytesTransferred = [uint64] $b; BytesTotal = [uint64] 100; ErrorCondition = 'Http'; ErrorDescription = 'HTTP status 404 ' }
            }.GetNewClosure()

            Mock @module Get-BitsTransfer $poll -ParameterFilter { $JobId }
            Mock @module Get-BitsTransfer { $Existing }.GetNewClosure() -ParameterFilter { -not $JobId }
            Mock @module Start-BitsTransfer { [pscustomobject] @{ JobId = $jobId } }.GetNewClosure()
            # The fakes are not BitsJob objects, so the mocks must not insist on that type
            $jobParam = @{ RemoveParameterType = 'BitsJob' }
            Mock @module @jobParam Complete-BitsTransfer { Set-Content -Path $global:BitsOutFile -Value 'done' }
            Mock @module @jobParam Remove-BitsTransfer { }
            Mock @module @jobParam Suspend-BitsTransfer { }
            Mock @module @jobParam Resume-BitsTransfer { }
            Mock @module Start-Sleep { }
            Mock @module Write-Progress { }
        }

        function Invoke-Download {
            param ($StallTimeout = (New-TimeSpan -Minutes 15))
            InModuleScope @module -Parameters @{ Uri = $uri; OutFile = $global:BitsOutFile; StallTimeout = $StallTimeout } {
                param ($Uri, $OutFile, $StallTimeout)
                Invoke-BitsDownload -Uri $Uri -OutFile $OutFile -StallTimeout $StallTimeout
            }
        }
    }

    BeforeEach {
        $global:BitsOutFile = Join-Path $TestDrive "$([guid]::NewGuid()).partial"
    }

    AfterAll {
        Remove-Variable -Name BitsOutFile -Scope Global -ErrorAction SilentlyContinue
    }

    It 'Completes the transfer once BITS has it all' {
        Set-FakeBits -State Connecting, Transferring, Transferred -Bytes 0, 50, 100

        Invoke-Download

        $global:BitsOutFile | Should -Exist
        Should -Invoke @module Start-BitsTransfer -Times 1 -Exactly -ParameterFilter {
            $Source -eq $uri -and $Destination -eq $global:BitsOutFile -and $Description -eq $global:BitsOutFile -and $Asynchronous
        }
        Should -Invoke @module Complete-BitsTransfer -Times 1 -Exactly
        Should -Invoke @module Suspend-BitsTransfer -Times 0 -Exactly
    }

    It 'Reports progress as it goes' {
        Set-FakeBits -State Transferring, Transferred -Bytes 50, 100

        Invoke-Download

        Should -Invoke @module Write-Progress -ParameterFilter { $PercentComplete -eq 50 }
    }

    It 'Removes a failed transfer and says why' {
        Set-FakeBits -State Transferring, Error

        { Invoke-Download } | Should -Throw '*HTTP status 404*'
        Should -Invoke @module Remove-BitsTransfer -Times 1 -Exactly
        Should -Invoke @module Complete-BitsTransfer -Times 0 -Exactly
    }

    It 'Resumes an earlier transfer of the same file rather than starting again' {
        $earlier = [pscustomobject] @{
            JobId = [guid]::NewGuid(); JobState = 'Suspended'; BytesTransferred = [uint64] 40
            Description = $global:BitsOutFile; FileList = @([pscustomobject] @{ RemoteName = $uri })
        }
        Set-FakeBits -State Suspended, Transferring, Transferred -Bytes 40, 70, 100 -Existing $earlier

        Invoke-Download

        Should -Invoke @module Start-BitsTransfer -Times 0 -Exactly
        Should -Invoke @module Resume-BitsTransfer -Times 1 -Exactly
        Should -Invoke @module Complete-BitsTransfer -Times 1 -Exactly
    }

    It 'Discards an earlier transfer that had failed' {
        $earlier = [pscustomobject] @{
            JobId = [guid]::NewGuid(); JobState = 'Error'; Description = $global:BitsOutFile
            FileList = @([pscustomobject] @{ RemoteName = $uri })
        }
        Set-FakeBits -State Transferred -Bytes 100 -Existing $earlier

        Invoke-Download

        Should -Invoke @module Remove-BitsTransfer -Times 1 -Exactly
        Should -Invoke @module Start-BitsTransfer -Times 1 -Exactly
    }

    It 'Abandons a transfer that stops receiving data' {
        Set-FakeBits -State Transferring -Bytes 30

        { Invoke-Download -StallTimeout ([timespan]::Zero) } | Should -Throw '*received nothing*'
        Should -Invoke @module Remove-BitsTransfer -Times 1 -Exactly
    }

    It 'Leaves an interrupted transfer suspended, for the next run to resume' {
        Set-FakeBits -State Transferring -Bytes 30
        Mock @module Start-Sleep { throw 'interrupted' }

        { Invoke-Download } | Should -Throw '*interrupted*'
        Should -Invoke @module Suspend-BitsTransfer -Times 1 -Exactly
        Should -Invoke @module Remove-BitsTransfer -Times 0 -Exactly
    }

    It 'Throws NotSupportedException when BITS cannot start a transfer' {
        Set-FakeBits -State Transferred
        Mock @module Start-BitsTransfer { throw 'The operation being requested was not performed because the user has not logged on to the network.' }

        $thrown = $null
        try { Invoke-Download } catch { $thrown = $_.Exception }

        $thrown | Should -BeOfType [System.NotSupportedException]
    }
}

Describe 'Expand-Template: Unit' -Tag Unit {
    BeforeAll {
        $module = @{ ModuleName = 'DellChocolatier' }
    }

    It 'Inserts values literally, including $ and regex syntax' {
        $dest = Join-Path $TestDrive 'uninstall.ps1'
        InModuleScope @module -Parameters @{ Dest = $dest } {
            param ($Dest)
            Expand-Template -Name 'dcu\chocolateyInstall.ps1' -Destination $Dest -Token @{ UpdateType = '$1 \d+ $(x)' }
        }
        Get-Content -LiteralPath $dest -Raw | Should -Match ([regex]::Escape("'`$1 \d+ `$(x)'"))
    }

    It 'Throws when a token has no value' {
        { InModuleScope @module { Expand-Template -Name 'dcu\chocolateyInstall.ps1' -Destination (Join-Path $TestDrive 'x.ps1') -Token @{} } } |
            Should -Throw '*UpdateType*'
    }
}

#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'Invoke-BulkInstall.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:SourcePath = Join-Path -Path $RootPath -ChildPath 'Invoke-BulkInstall.ps1'

        # Run a copy without '#Requires -RunAsAdministrator', so the tests work in a normal session
        $script:ScriptPath = Join-Path -Path $TestDrive -ChildPath 'Invoke-BulkInstall.ps1'
        (Get-Content -Path $SourcePath -Raw) -replace '(?m)^#Requires -RunAsAdministrator\r?\n', '' |
            Set-Content -Path $ScriptPath -Encoding utf8

        # Fake New-*.ps1: like the real ones they end without 'exit' after the install,
        # leaving Install.ps1's exit code in $LASTEXITCODE
        $script:FakeScripts = Join-Path -Path $TestDrive -ChildPath 'Scripts'
        $null = New-Item -Path $FakeScripts -ItemType Directory -Force
        $fakeParams = 'param( [string]$Destination, [switch]$Install )'
        "$fakeParams`nWrite-Host ""alpha to `$Destination install `$Install""`ncmd /c exit 0" |
            Set-Content -Path (Join-Path $FakeScripts 'New-Alpha.ps1')
        "$fakeParams`nWrite-Host 'beta'`ncmd /c exit 3010" |
            Set-Content -Path (Join-Path $FakeScripts 'New-Beta.ps1')
        "$fakeParams`nWrite-Host 'gamma'`nexit 1" |
            Set-Content -Path (Join-Path $FakeScripts 'New-Gamma.ps1')

        $script:SlowScripts = Join-Path -Path $TestDrive -ChildPath 'SlowScripts'
        $null = New-Item -Path $SlowScripts -ItemType Directory -Force
        "$fakeParams`nStart-Sleep -Seconds 120" |
            Set-Content -Path (Join-Path $SlowScripts 'New-Slow.ps1')

        function Get-State {
            param( [string]$Destination )
            Get-Content -Path (Join-Path $Destination '_BulkInstall\State.json') -Raw | ConvertFrom-Json
        }
    }

    BeforeEach {
        $script:TestDir = Join-Path -Path $TestDrive -ChildPath $((New-Guid).Guid)
        Mock Start-Transcript { }
        Mock Stop-Transcript { }
        Mock Register-ScheduledTask { }
        Mock Unregister-ScheduledTask { }
        Mock Restart-Computer { }
        Mock Resolve-DnsName { }
    }

    Context 'Happy Path' {
        BeforeEach {
            & $ScriptPath -Destination $TestDir -ScriptPath $FakeScripts
            $script:exitCode = $LASTEXITCODE
            $script:State = Get-State -Destination $TestDir
        }

        It 'Run every script in name order' {
            $State.Items.Name | Should -Be @('New-Alpha.ps1', 'New-Beta.ps1', 'New-Gamma.ps1')
        }

        It 'Pass -Destination and -Install to the script' {
            Get-Content -Path (Join-Path $TestDir '_BulkInstall\Logs\New-Alpha.log') -Raw |
                Should -Match ([regex]::Escape("alpha to $TestDir install True"))
        }

        It 'Take the exit code of Install.ps1' {
            ($State.Items | Where-Object Name -eq 'New-Beta.ps1').ExitCode | Should -Be 3010
        }

        It 'Mark 0 and 3010 as Success, others as Failed' {
            $State.Items.Status | Should -Be @('Success', 'Success', 'Failed')
        }

        It 'Write a log per script' {
            Join-Path $TestDir '_BulkInstall\Logs\New-Gamma.log' | Should -Exist
        }

        It 'Start the transcript' {
            Should -Invoke Start-Transcript -Times 1 -Exactly -ParameterFilter {
                $Path -eq (Join-Path $TestDir '_BulkInstall\Transcript.log') -and $Append
            }
        }

        It 'Register the resume task and remove it at the end' {
            Should -Invoke Register-ScheduledTask -Times 1 -Exactly -ParameterFilter {
                $TaskName -eq 'GoGrabIt Bulk Install' -and $Action.Arguments -match [regex]::Escape($TestDir)
            }
            Should -Invoke Unregister-ScheduledTask -Times 1 -Exactly
        }

        It 'Do not restart without -RebootOnRequest' {
            Should -Invoke Restart-Computer -Times 0
        }

        It 'Return 1 when a script failed' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Include filter' {
        It 'Run only matching scripts and return 0' {
            & $ScriptPath -Destination $TestDir -ScriptPath $FakeScripts -Include 'New-Alpha.ps1'
            $LASTEXITCODE | Should -Be 0
            (Get-State -Destination $TestDir).Items.Name | Should -Be 'New-Alpha.ps1'
        }
    }

    Context 'Reboot on request' {
        BeforeEach {
            & $ScriptPath -Destination $TestDir -ScriptPath $FakeScripts -RebootOnRequest
            $script:State = Get-State -Destination $TestDir
        }

        It 'Restart after exit code 3010' {
            Should -Invoke Restart-Computer -Times 1 -Exactly
        }

        It 'Keep the remaining scripts pending and the task registered' {
            $State.Items.Status | Should -Be @('Success', 'Success', 'Pending')
            Should -Invoke Unregister-ScheduledTask -Times 0
        }

        It 'Continue with the pending scripts on the next start' {
            & $ScriptPath -Destination $TestDir
            (Get-State -Destination $TestDir).Items.Status | Should -Be @('Success', 'Success', 'Failed')
            Should -Invoke Unregister-ScheduledTask -Times 1 -Exactly
        }
    }

    Context 'Resume after the machine restarted during an install' {
        BeforeEach {
            $null = New-Item -Path (Join-Path $TestDir '_BulkInstall') -ItemType Directory -Force
            [pscustomobject]@{
                'Created' = '2000-01-01T00:00:00'
                'TimeoutMinutes' = 60
                'RebootOnRequest' = $false
                'Items' = @(
                    [pscustomobject]@{ Name = 'New-Alpha.ps1'; Path = (Join-Path $FakeScripts 'New-Alpha.ps1'); Status = 'Running'; ExitCode = $null; Start = '2000-01-01T00:00:00'; End = $null },
                    [pscustomobject]@{ Name = 'New-Beta.ps1'; Path = (Join-Path $FakeScripts 'New-Beta.ps1'); Status = 'Pending'; ExitCode = $null; Start = $null; End = $null }
                )
            } | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $TestDir '_BulkInstall\State.json')

            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
            $script:State = Get-State -Destination $TestDir
        }

        It 'Mark the running script as Rebooted and do not run it again' {
            $State.Items[0].Status | Should -Be 'Rebooted'
            Join-Path $TestDir '_BulkInstall\Logs\New-Alpha.log' | Should -Not -Exist
        }

        It 'Run the pending scripts' {
            $State.Items[1].Status | Should -Be 'Success'
        }

        It 'Wait for the network' {
            Should -Invoke Resolve-DnsName -Times 1 -Exactly
        }

        It 'Return 0' {
            $exitCode | Should -Be 0
        }
    }

    Context 'Script runs too long' {
        It 'Stop it and mark it as Timeout' {
            & $ScriptPath -Destination $TestDir -ScriptPath $SlowScripts -TimeoutMinutes 0.05
            $LASTEXITCODE | Should -Be 1
            (Get-State -Destination $TestDir).Items[0].Status | Should -Be 'Timeout'
        }
    }

    Context 'No scripts found' {
        It 'Return 1' {
            & $ScriptPath -Destination $TestDir -ScriptPath $FakeScripts -Include 'New-Nothing.ps1'
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot register the resume task' {
        It 'Return 1 before running anything' {
            Mock Register-ScheduledTask { throw 'Access is denied' }
            & $ScriptPath -Destination $TestDir -ScriptPath $FakeScripts
            $LASTEXITCODE | Should -Be 1
            (Get-State -Destination $TestDir).Items.Status | Should -Not -Contain 'Success'
        }
    }
}

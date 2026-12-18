#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-PowerAutomateDesktop.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-PowerAutomateDesktop.ps1"

        $script:ProductDir = 'Microsoft\Power Automate Desktop-2.75.152.26342'
    }

    BeforeEach {
        $script:TestDir = Join-Path -Path $TestDrive -ChildPath $((New-Guid).Guid)
        $null = New-Item -Path $TestDir -ItemType Directory -Force

        Mock Invoke-WebRequest {
            param($Uri, $OutFile)
            Set-Content -Path $OutFile -Value 'fake exe content' -Force
        } -ParameterFilter { $OutFile }

        # version resource of the downloaded file
        Mock Get-Item {
            [pscustomobject]@{ VersionInfo = [pscustomobject]@{ ProductVersion = ' 2.75.152.26342 ' } }
        } -ParameterFilter { $Path -like '*Setup.Microsoft.PowerAutomate.exe' }
    }

    Context 'Happy Path' {
        BeforeEach {
            $global:LASTEXITCODE = 0   # the script does not call exit on success
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Download from the permanent link to a temporary folder' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://go.microsoft.com/fwlink/?linkid=2102613' -and $OutFile -notlike "$TestDir*"
            }
        }

        It 'Move the installer to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\Setup.Microsoft.PowerAutomate.exe" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$ProductDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('$PSScriptRoot\Setup.Microsoft.PowerAutomate.exe'))
            $content | Should -Match ([regex]::Escape('-Silent -Install -ACCEPTEULA'))
            $content | Should -Match ([regex]::Escape('Install Power Automate Desktop 2.75.152.26342...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }

        It 'Exit without error' {
            $exitCode | Should -Not -Be 1
        }
    }

    Context 'Call without -Destination' {
        It 'Use $PSScriptRoot as default destination root' {
            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Microsoft') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'Cannot create the temporary folder' {
        It 'Return 1' {
            Mock New-Item { throw 'Access to the path is denied' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot download a file' {
        It 'Return 1' {
            Mock Invoke-WebRequest { throw 'The remote server returned an error: (404) Not Found.' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Version cannot be detected' {
        It 'Return 1 and create no folder' {
            Mock Get-Item {
                [pscustomobject]@{ VersionInfo = [pscustomobject]@{ ProductVersion = '' } }
            } -ParameterFilter { $Path -like '*Setup.Microsoft.PowerAutomate.exe' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
            Join-Path $TestDir 'Microsoft' | Should -Not -Exist
        }
    }

    Context 'Failed to create folder' {
        It 'Return 1' {
            Mock New-Item { throw 'Access to the path is denied' } -ParameterFilter { $Path -like '*Power Automate Desktop*' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot move the installer' {
        It 'Return 1' {
            Mock Move-Item { throw 'The process cannot access the file' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot create install.ps1' {
        It 'Return 1' {
            Mock Out-File { throw 'Access to the path is denied' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }
}

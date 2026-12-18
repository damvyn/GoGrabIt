#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-VcRedist.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-VcRedist.ps1"

        $script:Version = '14.52.37029.0'
        $script:X64Dir = 'Microsoft\Visual C++ Redistributable x64-14.52.37029.0'
        $script:X86Dir = 'Microsoft\Visual C++ Redistributable x86-14.52.37029.0'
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
            $arch = if ($Path -like '*x86*') { 'x86' } else { 'x64' }
            [pscustomobject]@{
                VersionInfo = [pscustomobject]@{
                    FileDescription = "Microsoft Visual C++ v14 Redistributable ($arch) - 14.52.37029 "
                    ProductVersion = ' 14.52.37029.0 '
                }
            }
        } -ParameterFilter { $Path -like '*vc_redist.*.exe' }
    }

    Context 'Happy Path - both architectures by default' {
        BeforeEach {
            $global:LASTEXITCODE = 0   # the script does not call exit on success
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Download both installers from the vc14 link' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://aka.ms/vc14/vc_redist.x64.exe' }
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://aka.ms/vc14/vc_redist.x86.exe' }
        }

        It 'Download to a temporary folder, not to the destination' {
            Should -Invoke Invoke-WebRequest -Times 0 -ParameterFilter { $OutFile -like "$TestDir*" }
        }

        It 'Move each installer to Vendor\Product Arch-Version' {
            Join-Path $TestDir "$X64Dir\vc_redist.x64.exe" | Should -Exist
            Join-Path $TestDir "$X86Dir\vc_redist.x86.exe" | Should -Exist
        }

        It 'Create Install.ps1 for each architecture with its own file' {
            $x64 = Get-Content -Path (Join-Path $TestDir "$X64Dir\Install.ps1") -Raw
            $x86 = Get-Content -Path (Join-Path $TestDir "$X86Dir\Install.ps1") -Raw
            $x64 | Should -Match ([regex]::Escape('$PSScriptRoot\vc_redist.x64.exe'))
            $x86 | Should -Match ([regex]::Escape('$PSScriptRoot\vc_redist.x86.exe'))
            $x64 | Should -Match ([regex]::Escape('Install Visual C++ Redistributable x64 14.52.37029.0...'))
            $x86 | Should -Match ([regex]::Escape('Install Visual C++ Redistributable x86 14.52.37029.0...'))
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$X64Dir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('/install /quiet /norestart'))
            $content | Should -Match ([regex]::Escape('$exitCodes = 0, 3010'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }

        It 'Exit without error' {
            $exitCode | Should -Not -Be 1
        }
    }

    Context 'Selected architecture' {
        It 'Build only x86' {
            & $ScriptPath -Destination $TestDir -Architecture 'x86'
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly
            Join-Path $TestDir $X86Dir | Should -Exist
            Join-Path $TestDir $X64Dir | Should -Not -Exist
        }

        It 'Reject an unknown architecture' {
            { & $ScriptPath -Destination $TestDir -Architecture 'arm64' } | Should -Throw
        }
    }

    Context 'Call without -Destination' {
        It 'Use $PSScriptRoot as default destination root' {
            try {
                & $ScriptPath -Architecture 'x64'
                Join-Path $ScriptDir $X64Dir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Microsoft') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'Download failed for one architecture' {
        BeforeEach {
            Mock Invoke-WebRequest { throw 'Unable to connect to the remote server' } -ParameterFilter { $Uri -like '*x86*' }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }

        It 'Still build the other architecture' {
            Join-Path $TestDir "$X64Dir\Install.ps1" | Should -Exist
        }
    }

    Context 'The link gives another architecture' {
        It 'Skip it and return 1' {
            Mock Get-Item {
                [pscustomobject]@{ VersionInfo = [pscustomobject]@{ FileDescription = 'Microsoft Visual C++ v14 Redistributable (x64) - 14.52.37029'; ProductVersion = '14.52.37029.0' } }
            } -ParameterFilter { $Path -like '*vc_redist.*.exe' }

            & $ScriptPath -Destination $TestDir -Architecture 'x86'

            $LASTEXITCODE | Should -Be 1
            Join-Path $TestDir $X86Dir | Should -Not -Exist
        }
    }

    Context 'Version cannot be detected' {
        It 'Return 1' {
            Mock Get-Item {
                [pscustomobject]@{ VersionInfo = [pscustomobject]@{ FileDescription = 'Microsoft Visual C++ v14 Redistributable (x64)'; ProductVersion = '' } }
            } -ParameterFilter { $Path -like '*vc_redist.*.exe' }

            & $ScriptPath -Destination $TestDir -Architecture 'x64'

            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Failed to create folder' {
        It 'Return 1' {
            Mock New-Item { throw 'Access to the path is denied' } -ParameterFilter { $Path -like '*Visual C++*' }

            & $ScriptPath -Destination $TestDir -Architecture 'x64'

            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot move the installer' {
        It 'Return 1' {
            Mock Move-Item { throw 'The process cannot access the file' }

            & $ScriptPath -Destination $TestDir -Architecture 'x64'

            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot create install.ps1' {
        It 'Return 1' {
            Mock Out-File { throw 'Access to the path is denied' }

            & $ScriptPath -Destination $TestDir -Architecture 'x64'

            $LASTEXITCODE | Should -Be 1
        }
    }
}

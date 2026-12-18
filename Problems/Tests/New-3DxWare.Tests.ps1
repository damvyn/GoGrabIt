#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-3DxWare.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-3DxWare.ps1"

        $script:FakeReply = @(
            [pscustomobject]@{ name = '10.9.9.721'; type = 'dir' },
            [pscustomobject]@{ name = '10.9.16.13'; type = 'dir' },
            [pscustomobject]@{ name = '10.8.21.3755'; type = 'dir' },
            [pscustomobject]@{ name = '.validation'; type = 'file' }
        )
        $script:FakeReply2 = @'
PackageIdentifier: 3Dconnexion.3DxWare.10
PackageVersion: 10.9.16.13
Installers:
- Architecture: x64
  InstallerUrl: https://download.3dconnexion.com/drivers/win/10-9-16_A701EA31/3DxWare64_v10-9-16_b13.exe
ManifestType: installer
'@
        $script:ProductDir = '3Dconnexion\3DxWare-10.9.16.13'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the source' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://api.github.com/repos/microsoft/winget-pkgs/contents/manifests/3/3Dconnexion/3DxWare/10'
            }
        }

        It 'Request the release details' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml'
            }
        }

        It 'Download the expected file' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://download.3dconnexion.com/drivers/win/10-9-16_A701EA31/3DxWare64_v10-9-16_b13.exe'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $ProductDir | Should -Exist
        }

        It 'Put the installer to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\3DxWare64_v10-9-16_b13.exe" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$ProductDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('3DxWare64_v10-9-16_b13.exe'))
            $content | Should -Match ([regex]::Escape('/quiet /norestart'))
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install 3DxWare 10.9.16.13...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }

        It 'Install.ps1 does not wait for processes left running by the installer' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Not -Match "'Wait'\s*=\s*\`$true"
            $content | Should -Match ([regex]::Escape('$process.WaitForExit()'))
        }

        It 'Install.ps1 stops 3DxService and removes its autorun' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape("Get-Process -Name '3DxService'"))
            $content | Should -Match ([regex]::Escape("-Name '3DxWare Service'"))
        }

        It 'Install.ps1 creates the settings file and passes it to the installer' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('LoadSettings=`"$PSScriptRoot\3DxWareSettings.xml`"'))
            $content | Should -Match ([regex]::Escape('<ProductVersion>10.9.16.13</ProductVersion>'))
            $content | Should -Match ([regex]::Escape('<StringVariable Id="AutoCheckForUpdates">0</StringVariable>'))
            $content | Should -Match ([regex]::Escape('<StringVariable Id="NoDesktopIcon">1</StringVariable>'))
        }

        It 'Install.ps1 is valid PowerShell' {
            $errors = $null
            $path = Join-Path $TestDir "$ProductDir\Install.ps1"
            $null = [Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$errors)
            $errors | Should -BeNullOrEmpty
        }
    }

    Context 'Call without -Destination' {

        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir '3Dconnexion') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'Source request failed' {
        BeforeEach {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' }

            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Release details request failed' {
        BeforeEach {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }

            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Version or download link was not found' {
        BeforeEach {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { return [pscustomobject]@{ Content = ''; Links = @(); Headers = @{} } }
            Mock Invoke-WebRequest { throw 'Nothing to download' } -ParameterFilter { $OutFile }

            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Failed to create folder' {
        BeforeEach {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock New-Item { throw 'Access to the path is denied' }

            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Cannot download a file' {
        BeforeEach {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-WebRequest { throw 'The remote server returned an error: (404) Not Found.' } -ParameterFilter { $OutFile }

            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Cannot create install.ps1' {
        BeforeEach {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/10.9.16.13/3Dconnexion.3DxWare.10.installer.yaml' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }
            Mock Out-File { throw 'Access to the path is denied' }

            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }
}

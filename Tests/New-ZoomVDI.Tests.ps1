#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-ZoomVDI.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-ZoomVDI.ps1"

        $script:FakeReply = @(
            [pscustomobject]@{ name = '7.0.27210'; type = 'dir' },
            [pscustomobject]@{ name = '7.2.27220'; type = 'dir' },
            [pscustomobject]@{ name = '6.6.26970'; type = 'dir' },
            [pscustomobject]@{ name = '.validation'; type = 'file' }
        )
        $script:FakeReply2 = @'
PackageIdentifier: Zoom.Zoom.VDI
PackageVersion: 7.2.27220
Installers:
- Architecture: x64
  InstallerUrl: https://zoom.us/download/vdi/7.2.10.27220/ZoomInstallerVDI.msi?archType=x64
ManifestType: installer
'@
        $script:ProductDir = 'Zoom\Zoom Client for VDI-7.2.27220'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the source' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://api.github.com/repos/microsoft/winget-pkgs/contents/manifests/z/Zoom/Zoom/VDI'
            }
        }

        It 'Request the release details' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml'
            }
        }

        It 'Download the expected file' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://zoom.us/download/vdi/7.2.10.27220/ZoomInstallerVDI.msi?archType=x64'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $ProductDir | Should -Exist
        }

        It 'Put the installer to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\ZoomInstallerVDI.msi" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$ProductDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('ZoomInstallerVDI.msi'))
            $content | Should -Match ([regex]::Escape('ZoomAutoUpdate=false'))
            $content | Should -Match ([regex]::Escape('ALLUSERS=1'))
            $content | Should -Match ([regex]::Escape('REBOOT=ReallySuppress'))
            $content | Should -Match ([regex]::Escape('/qn'))
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install Zoom Client for VDI 7.2.27220...'))
            $content | Should -Not -Match '<[A-Za-z]+>'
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
            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Zoom') -Recurse -Force -ErrorAction SilentlyContinue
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }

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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/z/Zoom/Zoom/VDI/7.2.27220/Zoom.Zoom.VDI.installer.yaml' }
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

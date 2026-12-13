#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-Inkscape.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-Inkscape.ps1"

        $script:FakeReply = [pscustomobject]@{
            BaseResponse = [pscustomobject]@{
                RequestMessage = [pscustomobject]@{
                    RequestUri = [uri]'https://inkscape.org/release/inkscape-1.4.4/'
                }
            }
        }
        $script:FakeReply2 = [pscustomobject]@{
            Links = @(
                [pscustomobject]@{ href = 'https://media.inkscape.org/sigs/inkscape-1.4.4-x64.msi.sha256' },
                [pscustomobject]@{ href = '/gallery/item/59504/inkscape-1.4.4_2026-05-05_dcaf3e7-x64.msi' }
            )
        }
        $script:ProductDir = 'Inkscape Project\Inkscape-1.4.4'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Uri -ne 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest { return $FakeReply2 } -ParameterFilter { -not $OutFile -and $Uri -eq 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the source' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://inkscape.org/release/'
            }
        }

        It 'Request the release details' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/'
            }
        }

        It 'Download the expected file' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://inkscape.org/gallery/item/59504/inkscape-1.4.4_2026-05-05_dcaf3e7-x64.msi'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $ProductDir | Should -Exist
        }

        It 'Put the installer to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\inkscape-1.4.4_2026-05-05_dcaf3e7-x64.msi" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$ProductDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('inkscape-1.4.4_2026-05-05_dcaf3e7-x64.msi'))
            $content | Should -Match ([regex]::Escape('ADDLOCAL=ALL'))
            $content | Should -Match ([regex]::Escape('ALLUSERS=1'))
            $content | Should -Match ([regex]::Escape('REBOOT=ReallySuppress'))
            $content | Should -Match ([regex]::Escape('/qn'))
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install Inkscape 1.4.4...'))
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
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Uri -ne 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest { return $FakeReply2 } -ParameterFilter { -not $OutFile -and $Uri -eq 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Inkscape Project') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'Source request failed' {
        BeforeEach {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { throw 'Unable to connect to the remote server' }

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

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Uri -ne 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest { throw 'Unable to connect to the remote server' } -ParameterFilter { -not $OutFile -and $Uri -eq 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }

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

            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = ''; Links = @(); Headers = @{} } }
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

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Uri -ne 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest { return $FakeReply2 } -ParameterFilter { -not $OutFile -and $Uri -eq 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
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

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Uri -ne 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest { return $FakeReply2 } -ParameterFilter { -not $OutFile -and $Uri -eq 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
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

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Uri -ne 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
            Mock Invoke-WebRequest { return $FakeReply2 } -ParameterFilter { -not $OutFile -and $Uri -eq 'https://inkscape.org/release/inkscape-1.4.4/windows/64-bit/msi/dl/' }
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

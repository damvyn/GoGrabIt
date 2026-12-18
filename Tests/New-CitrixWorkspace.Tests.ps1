#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-CitrixWorkspace.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-CitrixWorkspace.ps1"

        # catalog with a BOM: 26.10 is higher than 26.3 only as [version], LTSR and ARM64 are skipped
        $script:FakeReply = [pscustomobject]@{
            Content = [char]0xFEFF + @'
<?xml version="1.0" encoding="utf-8"?>
<Catalog>
  <CatalogVersion>
    <Installers name="WorkspaceAppARM64">
      <Installer><Stream>Current</Stream><Version>27.9.0.1</Version><DownloadURL>/Receiver/Win/CitrixWorkspaceApp_arm64_27.9.0.1.exe</DownloadURL></Installer>
    </Installers>
    <Installers name="WorkspaceAppX64">
      <Installer><Stream>Current</Stream><Version>26.3.11.10</Version><DownloadURL>/Receiver/Win/CitrixWorkspaceApp_x64_26.3.11.10.exe</DownloadURL></Installer>
      <Installer><Stream>LTSR</Stream><Version>26.12.1.4</Version><DownloadURL>/Receiver/Win/CitrixWorkspaceApp_x64_26.12.1.4.exe</DownloadURL></Installer>
      <Installer><Stream>Current</Stream><Version>26.10.0.31</Version><DownloadURL>/Receiver/Win/CitrixWorkspaceApp_x64_26.10.0.31.exe</DownloadURL></Installer>
    </Installers>
  </CatalogVersion>
</Catalog>
'@
        }
        $script:ProductDir = 'Citrix\Citrix Workspace-26.10.0.31'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the x64 catalog' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                -not $OutFile -and $Uri -eq 'https://downloadplugins.citrix.com/ReceiverUpdates/Prod/catalog_win3_x64.xml'
            }
        }

        It 'Download the expected installer' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://downloadplugins.citrix.com/ReceiverUpdates/Prod/Receiver/Win/CitrixWorkspaceApp_x64_26.10.0.31.exe'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $ProductDir | Should -Exist
        }

        It 'Download installer to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\CitrixWorkspaceApp_x64_26.10.0.31.exe" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$ProductDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('CitrixWorkspaceApp_x64_26.10.0.31.exe'))
            $content | Should -Match ([regex]::Escape('/silent'))
            $content | Should -Match ([regex]::Escape('/AutoUpdateCheck=disabled'))
            $content | Should -Match ([regex]::Escape('0, 3010, 40008'))
        }

        It 'Install.ps1 does not use Start-Process -Wait and has a 10 minutes timeout' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Not -Match "'Wait'"
            $content | Should -Match ([regex]::Escape('$timeoutSeconds = 600'))
            $content | Should -Match ([regex]::Escape('WaitForExit($timeoutSeconds * 1000)'))
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install Citrix Workspace 26.10.0.31...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }
    }

    Context 'Install.ps1 exit codes' {
        BeforeAll {
            $script:InstallDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $InstallDir
            # the generated script without '#Requires -RunAsAdministrator', so it runs in a normal session
            $script:RunPath = Join-Path -Path $InstallDir -ChildPath 'Run-Install.ps1'
            (Get-Content -Path (Join-Path $InstallDir "$ProductDir\Install.ps1") -Raw) -replace '(?m)^#Requires -RunAsAdministrator\r?\n', '' |
                Set-Content -Path $RunPath
        }

        It 'Installer exit code <Code> gives exit code <Expected>' -ForEach @(
            @{ Code = 0; Expected = 0 },
            @{ Code = 40008; Expected = 0 },
            @{ Code = 3010; Expected = 3010 },
            @{ Code = 1603; Expected = 1603 }
        ) {
            $script:FakeCode = $Code
            Mock Start-Process { $p = [pscustomobject]@{ ExitCode = $FakeCode; Id = 0 }; $p | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { param($ms) $true }; $p }
            & $RunPath
            $LASTEXITCODE | Should -Be $Expected
        }
    }

    Context 'Call without -Destination' {

        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Citrix') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'Source request failed' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { throw 'Unable to connect to the remote server' }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Version or download link was not found' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = '<Catalog><CatalogVersion><Installers name="WorkspaceAppX64"><Installer><Stream>LTSR</Stream><Version>26.12.1.4</Version></Installer></Installers></CatalogVersion></Catalog>' } }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Response is not XML' {
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = '<html><body>Service unavailable' } }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Failed to create folder' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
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

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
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
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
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

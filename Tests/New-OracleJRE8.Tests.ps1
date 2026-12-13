#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-OracleJRE8.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-OracleJRE8.ps1"

        $script:FakeReply = [xml]@'
<?xml version="1.0"?>
<java-update-map version="1.0">
  <mapping><version>1.8.0_501</version><url>https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04-cb.xml</url></mapping>
  <mapping><version>1.8.0_505</version><url>https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml</url></mapping>
</java-update-map>
'@
        $script:FakeReply2 = [xml]@'
<?xml version="1.0"?>
<java-update>
  <information version="1.0" xml:lang="de"><version>1.8.0_513-b04</version><url>https://example.com/de-au.exe</url></information>
  <information version="1.0" xml:lang="en"><version>1.8.0_513-b04</version><url>https://javadl.oracle.com/GetFile/1.8.0_513-b04/windows-i586/jre-8u513-windows-au.exe</url></information>
</java-update>
'@
        $script:ProductDir = 'Oracle\Java 8-8.513'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the source' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/map-m-1.8.0.xml'
            }
        }

        It 'Request the release details' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml'
            }
        }

        It 'Download the expected file' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://javadl.oracle.com/GetFile/1.8.0_513-b04/windows-i586/jre-8u513-windows-x64.exe'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $ProductDir | Should -Exist
        }

        It 'Put the installer to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\jre-8u513-windows-x64.exe" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$ProductDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('jre-8u513-windows-x64.exe'))
            $content | Should -Match ([regex]::Escape('INSTALL_SILENT=1'))
            $content | Should -Match ([regex]::Escape('AUTO_UPDATE=0'))
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install Java 8 8.513...'))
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
            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Oracle') -Recurse -Force -ErrorAction SilentlyContinue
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' } -ParameterFilter { $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }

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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://javadl-esd-secure.oracle.com/update/1.8.0/abc/au-descriptor-1.8.0_513-b04.xml' }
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

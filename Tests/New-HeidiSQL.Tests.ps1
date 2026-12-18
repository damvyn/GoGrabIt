#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-HeidiSQL.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-HeidiSQL.ps1"

        # newest first, like the API: a release without a Windows installer, a pre-release,
        # the expected one and an older one (12.9 is higher than 12.23 as text)
        $script:FakeReply = @(
            [pscustomobject]@{ tag_name = 'v12.24'; prerelease = $false; draft = $false; assets = @(
                [pscustomobject]@{ name = 'heidisql_12.24_amd64.deb'; browser_download_url = 'https://example.com/download/heidisql_12.24_amd64.deb' }
            ) },
            [pscustomobject]@{ tag_name = 'v12.30-beta'; prerelease = $true; draft = $false; assets = @(
                [pscustomobject]@{ name = 'HeidiSQL_12.30.0.7600_Setup.exe'; browser_download_url = 'https://example.com/download/HeidiSQL_12.30.0.7600_Setup.exe' }
            ) },
            [pscustomobject]@{ tag_name = 'v12.23'; prerelease = $false; draft = $false; assets = @(
                [pscustomobject]@{ name = 'HeidiSQL_12.23_64_Portable.zip'; browser_download_url = 'https://example.com/download/HeidiSQL_12.23_64_Portable.zip' },
                [pscustomobject]@{ name = 'HeidiSQL_12.23.0.7453_Setup.exe'; browser_download_url = 'https://example.com/download/HeidiSQL_12.23.0.7453_Setup.exe' }
            ) },
            [pscustomobject]@{ tag_name = 'v12.9'; prerelease = $false; draft = $false; assets = @(
                [pscustomobject]@{ name = 'HeidiSQL_12.9.0.6999_Setup.exe'; browser_download_url = 'https://example.com/download/HeidiSQL_12.9.0.6999_Setup.exe' }
            ) }
        )
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-RestMethod { return $FakeReply }

            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake exe content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Call Invoke-RestMethod for correct API' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://api.github.com/repos/HeidiSQL/HeidiSQL/releases'
            }
        }

        It 'Select the highest stable setup file' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://example.com/download/HeidiSQL_12.23.0.7453_Setup.exe'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            $expectedDir = Join-Path $TestDir 'Heidi SQL\HeidiSQL-12.23.0.7453'
            $expectedDir | Should -Exist
        }

        It 'Download exe to the Vendor\Product-Version' {
            $expectedFile = Join-Path $TestDir 'Heidi SQL\HeidiSQL-12.23.0.7453\HeidiSQL_12.23.0.7453_Setup.exe'
            $expectedFile | Should -Exist
        }

        It 'Create Install.ps1 script' {
            $expectedInstallScript = Join-Path $TestDir 'Heidi SQL\HeidiSQL-12.23.0.7453\Install.ps1'
            $expectedInstallScript | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $installScript = Join-Path $TestDir 'Heidi SQL\HeidiSQL-12.23.0.7453\Install.ps1'
            $content = Get-Content -Path $installScript -Raw
            $content | Should -Match ([regex]::Escape('HeidiSQL_12.23.0.7453_Setup.exe'))
            $content | Should -Match ([regex]::Escape('/ALLUSERS'))
            $content | Should -Match ([regex]::Escape('/VERYSILENT'))
            $content | Should -Match ([regex]::Escape('/NORESTART'))
        }

        It 'Install.ps1 has product name and version' {
            $installScript = Join-Path $TestDir 'Heidi SQL\HeidiSQL-12.23.0.7453\Install.ps1'
            $content = Get-Content -Path $installScript -Raw
            $content | Should -Match ([regex]::Escape('Install HeidiSQL 12.23.0.7453...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }
    }

    Context 'Call without -Destination' {

        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake exe content' -Force
            } -ParameterFilter { $OutFile }

            $expectedDir = Join-Path $ScriptDir 'Heidi SQL\HeidiSQL-12.23.0.7453'

            try {
                & $ScriptPath
                $expectedDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Heidi SQL') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'GitHub API failed' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Version cannot be detected' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { return [pscustomobject]@{ tag_name = 'latest'; name = 'latest'; assets = @() } }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Download link cannot be detected' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod {
                return [pscustomobject]@{ tag_name = 'v12.23'; prerelease = $false; draft = $false; assets = @(
                    [pscustomobject]@{ name = 'HeidiSQL_12.23.0.7453_Setup.exe'; browser_download_url = '' }
                ) }
            }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'Failed to create folder' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-RestMethod { return $FakeReply }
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

            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest { throw 'The remote server returned an error: (404) Not Found.' }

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

            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake exe content' -Force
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

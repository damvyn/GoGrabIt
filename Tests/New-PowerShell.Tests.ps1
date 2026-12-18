#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-PowerShell.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-PowerShell.ps1"

        # no msi assets since 7.7.0; zip packages must not be picked
        $script:FakeReply = [pscustomobject]@{
            tag_name = 'v7.7.1'
            assets = @(
                [pscustomobject]@{
                    name = 'PowerShell-7.7.1-win-x64.zip'
                    browser_download_url = 'https://example.com/download/PowerShell-7.7.1-win-x64.zip'
                },
                [pscustomobject]@{
                    name = 'PowerShell-7.7.1.msixbundle'
                    browser_download_url = 'https://example.com/download/PowerShell-7.7.1.msixbundle'
                },
                [pscustomobject]@{
                    name = 'PowerShell-7.7.1-win-arm64.zip'
                    browser_download_url = 'https://example.com/download/PowerShell-7.7.1-win-arm64.zip'
                }
            )
        }
        $script:ProductDir = 'Microsoft\PowerShell-7.7.1'
    }

    BeforeEach {
        $script:TestDir = Join-Path -Path $TestDrive -ChildPath $((New-Guid).Guid)

        Mock Invoke-WebRequest {
            param($Uri, $OutFile)
            Set-Content -Path $OutFile -Value 'fake msixbundle content' -Force
        } -ParameterFilter { $OutFile }
    }

    Context 'Happy Path' {
        BeforeEach {
            Mock Invoke-RestMethod { return $FakeReply }
            & $ScriptPath -Destination $TestDir
        }

        It 'Call Invoke-RestMethod for correct API' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://api.github.com/repos/PowerShell/PowerShell/releases/latest'
            }
        }

        It 'Download the msixbundle of the release' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://example.com/download/PowerShell-7.7.1.msixbundle'
            }
        }

        It 'Put the msixbundle to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\PowerShell-7.7.1.msixbundle" | Should -Exist
        }

        It 'Create no dependency folder' {
            @(Get-ChildItem -Path (Join-Path $TestDir $ProductDir) -Directory).Count | Should -Be 0
        }

        It 'Install.ps1 provisions the msixbundle' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape("`$packageFile = 'PowerShell-7.7.1.msixbundle'"))
            $content | Should -Match ([regex]::Escape("`$dependencyDir = ''"))
            $content | Should -Match ([regex]::Escape("`$dependencyFilter = ''"))
            $content | Should -Match 'Add-AppxProvisionedPackage'
            $content | Should -Not -Match 'msiexec'
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape("`$appName = 'PowerShell'"))
            $content | Should -Match ([regex]::Escape("`$appVersion = '7.7.1'"))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<FILE>|<DEPDIR>|<DEPFILTER>'
        }
    }

    Context 'Call without -Destination' {
        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-RestMethod { return $FakeReply }
            try {
                & $ScriptPath
                Join-Path $ScriptDir "$ProductDir\PowerShell-7.7.1.msixbundle" | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Microsoft') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'GitHub API failed' {
        It 'Return 1' {
            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot detect product version' {
        It 'Return 1' {
            Mock Invoke-RestMethod { return [pscustomobject]@{ tag_name = 'latest'; assets = $FakeReply.assets } }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Release has no msixbundle' {
        It 'Return 1 without download' {
            # e.g. a bundle of another version only
            Mock Invoke-RestMethod {
                [pscustomobject]@{
                    tag_name = 'v7.7.2'
                    assets = @([pscustomobject]@{ name = 'PowerShell-7.7.1.msixbundle'; browser_download_url = 'https://example.com/old.msixbundle' })
                }
            }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 0 -ParameterFilter { $OutFile }
        }
    }

    Context 'Failed to create folder' {
        It 'Return 1' {
            Mock Invoke-RestMethod { return $FakeReply }
            Mock New-Item { throw 'Access to the path is denied' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot download a file' {
        It 'Return 1' {
            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest { throw 'The remote server returned an error: (404) Not Found.' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot create install.ps1' {
        It 'Return 1' {
            Mock Invoke-RestMethod { return $FakeReply }
            Mock Out-File { throw 'Access to the path is denied' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }
}

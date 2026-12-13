#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-OmnissaHorizonClient.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-OmnissaHorizonClient.ps1"

        $script:FakeReply = [pscustomobject]@{
            dlgEditionsLists = @(
                [pscustomobject]@{ name = 'Omnissa Horizon Client for macOS'; dlgList = @(
                    [pscustomobject]@{ code = 'CART26FQ2_MAC_2506'; productId = '1562'; releasePackageId = '119100' }
                ) },
                [pscustomobject]@{ name = 'Omnissa Horizon Client for Windows'; dlgList = @(
                    [pscustomobject]@{ code = 'CART26FQ2_WIN_2506'; productId = '1562'; releasePackageId = '119105' }
                ) }
            )
        }
        $script:FakeReply2 = [pscustomobject]@{
            downloadFiles = @(
                [pscustomobject]@{
                    fileName = 'Omnissa-Horizon-Client-2506-8.16.0-16560451995.exe'
                    thirdPartyDownloadUrl = 'https://example.com/Omnissa-Horizon-Client-2506-8.16.0-16560451995.exe'
                }
            )
        }
        $script:ProductDir = 'Omnissa\Horizon Client-8.16.0'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the source' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/products/getRelatedDLGList?locale=en_US&category=desktop_end_user_computing&product=omnissa_horizon_clients&version=8&dlgType=PRODUCT_BINARY'
            }
        }

        It 'Request the release details' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105'
            }
        }

        It 'Download the expected file' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://example.com/Omnissa-Horizon-Client-2506-8.16.0-16560451995.exe'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $ProductDir | Should -Exist
        }

        It 'Put the installer to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\Omnissa-Horizon-Client-2506-8.16.0-16560451995.exe" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$ProductDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Omnissa-Horizon-Client-2506-8.16.0-16560451995.exe'))
            $content | Should -Match ([regex]::Escape('/silent /norestart'))
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install Horizon Client 8.16.0...'))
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
            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake installer content' -Force
            } -ParameterFilter { $OutFile }

            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Omnissa') -Recurse -Force -ErrorAction SilentlyContinue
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' } -ParameterFilter { $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }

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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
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

            Mock Invoke-RestMethod { return $FakeReply } -ParameterFilter { $Uri -ne 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
            Mock Invoke-RestMethod { return $FakeReply2 } -ParameterFilter { $Uri -eq 'https://customerconnect.omnissa.com/channel/public/api/v1.0/dlg/details?locale=en_US&downloadGroup=CART26FQ2_WIN_2506&productId=1562&rPId=119105' }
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

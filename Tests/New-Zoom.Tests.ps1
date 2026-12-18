#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-Zoom.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-Zoom.ps1"

        # zoom (32-bit) is older than zoomX64, only zoomX64 counts
        $script:FakeReply = [pscustomobject]@{
            status = $true
            result = [pscustomobject]@{
                downloadVO = [pscustomobject]@{
                    zoom = [pscustomobject]@{ version = '6.6.11.23272'; packageNameForIT = 'ZoomInstallerFull.msi' }
                    zoomX64 = [pscustomobject]@{ version = '7.2.5.51704'; displayVersion = '7.2.5 (51704)'; packageName = 'ZoomInstallerFull.exe'; packageNameForIT = 'ZoomInstallerFull.msi'; archType = 'x64' }
                    zoomArm64 = [pscustomobject]@{ version = '7.2.5.51704'; packageNameForIT = 'ZoomInstallerFull.msi' }
                }
            }
        }
        $script:ProductDir = 'Zoom\Zoom Workplace-7.2.5.51704'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the download API' {
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://zoom.us/rest/download?os=win'
            }
        }

        It 'Download the x64 MSI of zoomX64' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://zoom.us/client/7.2.5.51704/ZoomInstallerFull.msi?archType=x64'
            }
        }

        It 'Put the MSI to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\ZoomInstallerFull.msi" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('"msiexec"'))
            $content | Should -Match ([regex]::Escape('/i `"$PSScriptRoot\ZoomInstallerFull.msi`"'))
            $content | Should -Match ([regex]::Escape('ZoomAutoUpdate=false zNoDesktopShortCut=true ALLUSERS=1 REBOOT=ReallySuppress /qn'))
            $content | Should -Match ([regex]::Escape('Install Zoom Workplace 7.2.5.51704...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }
    }

    Context 'No MSI for IT' {
        It 'Return 1 without download' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-RestMethod { return [pscustomobject]@{ result = [pscustomobject]@{ downloadVO = [pscustomobject]@{ zoomX64 = [pscustomobject]@{ version = '7.2.5.51704'; packageNameForIT = '' } } } } }
            Mock Invoke-WebRequest { throw 'Nothing to download' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 0 -ParameterFilter { $OutFile }
        }
    }

    Context 'Call without -Destination' {

        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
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
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-RestMethod { throw 'Unable to connect to the remote server' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Version was not found' {
        It 'Return 1 without download' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-RestMethod { return [pscustomobject]@{ status = $false; result = $null } }
            Mock Invoke-WebRequest { throw 'Nothing to download' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 0 -ParameterFilter { $OutFile }
        }
    }

    Context 'Failed to create folder' {
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-RestMethod { return $FakeReply }
            Mock New-Item { throw 'Access to the path is denied' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot download a file' {
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest { throw 'The remote server returned an error: (404) Not Found.' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot create install.ps1' {
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-RestMethod { return $FakeReply }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
            } -ParameterFilter { $OutFile }
            Mock Out-File { throw 'Access to the path is denied' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }
}

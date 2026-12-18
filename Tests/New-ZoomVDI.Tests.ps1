#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-ZoomVDI.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-ZoomVDI.ps1"

        # binary (protobuf) answer of the update service with the version as text
        $bytes = [byte[]](0x0A, 0x05, 0x01, 0xFF) + [System.Text.Encoding]::UTF8.GetBytes('Real-version=7.2.10.27220;Display-version=7.2.10 (27220);') + [byte[]](0x12, 0x00)
        $script:FakeReply = [pscustomobject]@{ RawContentStream = [System.IO.MemoryStream]::new($bytes) }
        $script:ProductDir = 'Zoom\Zoom Client for VDI-7.2.10.27220'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Ask the update service for the VDI client' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://zoom.us/releasenotes' -and $Method -eq 'Post' -and $Headers['ZM-DINFO'] -eq 'vdiInfo'
            }
        }

        It 'Download the x64 MSI without the request headers' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://zoom.us/download/vdi/7.2.10.27220/ZoomInstallerVDI.msi?archType=x64' -and -not $Method -and -not $Headers
            }
        }

        It 'Put the MSI to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\ZoomInstallerVDI.msi" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('/i `"$PSScriptRoot\ZoomInstallerVDI.msi`"'))
            $content | Should -Match ([regex]::Escape('ZoomAutoUpdate=false'))
            $content | Should -Match ([regex]::Escape('Install Zoom Client for VDI 7.2.10.27220...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }
    }

    Context 'Text answer' {
        It 'Read the version from Content when there is no raw stream' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = 'xxReal-version=7.2.11.27300;' } } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
            } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            Join-Path $TestDir 'Zoom\Zoom Client for VDI-7.2.11.27300\ZoomInstallerVDI.msi' | Should -Exist
        }
    }

    Context 'Call without -Destination' {

        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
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
            Mock Invoke-WebRequest { throw 'Unable to connect to the remote server' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Version was not found' {
        It 'Return 1 without download' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = 'no version here' } } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest { throw 'Nothing to download' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 0 -ParameterFilter { $OutFile }
        }
    }

    Context 'Failed to create folder' {
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock New-Item { throw 'Access to the path is denied' }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot download a file' {
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest { throw 'The remote server returned an error: (404) Not Found.' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'Cannot create install.ps1' {
        It 'Return 1' {
            $TestDir = Join-Path $TestDrive $((new-guid).guid)
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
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

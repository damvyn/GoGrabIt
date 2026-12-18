#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-SnowflakeODBCDriver.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-SnowflakeODBCDriver.ps1"

        # List Blobs answer with a BOM: 3.9.0 is higher than 3.22.0 as text, 'latest/' is ignored
        $script:FakeReply = [pscustomobject]@{
            Content = [char]0xFEFF + @'
<?xml version="1.0" encoding="utf-8"?>
<EnumerationResults ContainerName="https://sfc-repo.azure.snowflakecomputing.com/">
  <Prefix>odbc/win64/</Prefix>
  <Blobs>
    <BlobPrefix><Name>odbc/win64/3.20.0/</Name></BlobPrefix>
    <BlobPrefix><Name>odbc/win64/3.22.0/</Name></BlobPrefix>
    <BlobPrefix><Name>odbc/win64/3.23.0/</Name></BlobPrefix>
    <BlobPrefix><Name>odbc/win64/3.9.0/</Name></BlobPrefix>
    <BlobPrefix><Name>odbc/win64/latest/</Name></BlobPrefix>
  </Blobs>
</EnumerationResults>
'@
        }
        $script:ProductDir = 'Snowflake\Snowflake ODBC Driver-3.22.0'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Method -ne 'Head' }
            # 3.23.0: the folder is there, the MSI is not uploaded yet
            Mock Invoke-WebRequest { throw 'Response status code does not indicate success: 404 (Not Found).' } -ParameterFilter { $Method -eq 'Head' -and $Uri -like '*3.23.0*' }
            Mock Invoke-WebRequest { } -ParameterFilter { $Method -eq 'Head' -and $Uri -notlike '*3.23.0*' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Request the version folders' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://sfc-repo.azure.snowflakecomputing.com/?restype=container&comp=list&prefix=odbc/win64/&delimiter=/'
            }
        }

        It 'Check the newest versions in [version] order and stop at the first MSI found' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Method -eq 'Head' -and $Uri -eq 'https://sfc-repo.azure.snowflakecomputing.com/odbc/win64/3.23.0/snowflake64_odbc-3.23.0.msi'
            }
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Method -eq 'Head' -and $Uri -eq 'https://sfc-repo.azure.snowflakecomputing.com/odbc/win64/3.22.0/snowflake64_odbc-3.22.0.msi'
            }
            Should -Invoke Invoke-WebRequest -Times 2 -Exactly -ParameterFilter { $Method -eq 'Head' }
        }

        It 'Download the MSI of the version found' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $OutFile -and $Uri -eq 'https://sfc-repo.azure.snowflakecomputing.com/odbc/win64/3.22.0/snowflake64_odbc-3.22.0.msi'
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $ProductDir | Should -Exist
        }

        It 'Put the MSI to the Vendor\Product-Version' {
            Join-Path $TestDir "$ProductDir\snowflake64_odbc-3.22.0.msi" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('"msiexec"'))
            $content | Should -Match ([regex]::Escape('/i `"$PSScriptRoot\snowflake64_odbc-3.22.0.msi`"'))
            $content | Should -Match ([regex]::Escape('ALLUSERS=1 REBOOT=ReallySuppress /qn'))
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$ProductDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install Snowflake ODBC Driver 3.22.0...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }
    }

    Context 'Call without -Destination' {

        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Method -ne 'Head' }
            Mock Invoke-WebRequest { throw '404' } -ParameterFilter { $Method -eq 'Head' -and $Uri -like '*3.23.0*' }
            Mock Invoke-WebRequest { } -ParameterFilter { $Method -eq 'Head' -and $Uri -notlike '*3.23.0*' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
            } -ParameterFilter { $OutFile }

            try {
                & $ScriptPath
                Join-Path $ScriptDir $ProductDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Snowflake') -Recurse -Force -ErrorAction SilentlyContinue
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

    Context 'Response is not XML' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = '<html><body>Access denied' } }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'No MSI among the newest versions' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Method -ne 'Head' }
            Mock Invoke-WebRequest { throw '404' } -ParameterFilter { $Method -eq 'Head' }
            Mock Invoke-WebRequest { throw 'Nothing to download' } -ParameterFilter { $OutFile }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Check only the three newest versions' {
            Should -Invoke Invoke-WebRequest -Times 3 -Exactly -ParameterFilter { $Method -eq 'Head' }
        }

        It 'Return 1 without download' {
            $exitCode | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 0 -ParameterFilter { $OutFile }
        }
    }

    Context 'Failed to create folder' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Method -ne 'Head' }
            Mock Invoke-WebRequest { } -ParameterFilter { $Method -eq 'Head' }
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
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Method -ne 'Head' }
            Mock Invoke-WebRequest { } -ParameterFilter { $Method -eq 'Head' }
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

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile -and $Method -ne 'Head' }
            Mock Invoke-WebRequest { } -ParameterFilter { $Method -eq 'Head' }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake msi content' -Force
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

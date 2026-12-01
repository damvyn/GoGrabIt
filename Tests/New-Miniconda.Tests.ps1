#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.1.0' }

Describe 'New-Miniconda.ps1' {
    BeforeAll {
        $script:RootPath = Split-Path -Path $PSScriptRoot -Parent
        $script:ScriptDir = Join-Path -Path $RootPath -ChildPath "Scripts"
        $script:ScriptPath = Join-Path -Path $ScriptDir -ChildPath "New-Miniconda.ps1"

        $hash = 'c147ac9b3ec8af9c1f5de8e99f9326064f1af3451fda0dab07f273eccbb74f1c'
        function Get-FakeRow($name, $size, $date, $sha) {
            "    <tr>`n      <td><a href=`"$name`">$name</a></td>`n      <td class=`"s`">$size</td>`n      <td>$date</td>`n      <td>$sha</td>`n    </tr>"
        }
        $rows = @(
            (Get-FakeRow 'Miniconda3-latest-Windows-arm64.exe' '161.6M' '2026-11-10 08:16:58' ('0' * 64)),
            (Get-FakeRow 'Miniconda3-latest-Windows-x86_64.exe' '155.0M' '2026-11-10 08:16:58' $hash),
            (Get-FakeRow 'Miniconda3-py313_25.1.1-2-Windows-x86_64.exe' '150.0M' '2025-03-01 10:00:00' ('1' * 64)),
            (Get-FakeRow 'Miniconda3-py314_26.9.4-1-Windows-arm64.exe' '161.6M' '2026-11-10 08:16:58' ('0' * 64)),
            (Get-FakeRow 'Miniconda3-py314_26.9.4-1-Windows-x86_64.exe' '155.0M' '2026-11-10 08:16:58' $hash)
        )
        $script:FakeReply = [pscustomobject]@{
            Content = "<html><body><table>`n<tr><th>Filename</th><th>Size</th><th>Last Modified</th><th>SHA256</th></tr>`n" +
                ($rows -join "`n") + "`n</table></body></html>"
        }
        $script:InstallerDir = 'Anaconda\Miniconda-26.9.4-1'
        $script:FileName = 'Miniconda3-py314_26.9.4-1-Windows-x86_64.exe'
    }

    Context 'Happy Path' {
        BeforeEach {
            $TestDir = Join-Path -Path $TestDrive -ChildPath $((new-guid).guid)
            $null = New-Item -Path $TestDir -ItemType:Directory -Force

            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake exe content' -Force
            } -ParameterFilter { $OutFile }

            $script:Result = & $ScriptPath -Destination $TestDir
        }

        It 'Read the directory listing' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq 'https://repo.anaconda.com/miniconda/' -and -not $OutFile
            }
        }

        It 'Download the versioned file with the same SHA256 as the latest file' {
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -eq "https://repo.anaconda.com/miniconda/$FileName"
            }
        }

        It 'Create folder structure Vendor\Product-Version' {
            Join-Path $TestDir $InstallerDir | Should -Exist
        }

        It 'Download exe to the Vendor\Product-Version' {
            Join-Path $TestDir "$InstallerDir\$FileName" | Should -Exist
        }

        It 'Create Install.ps1 script' {
            Join-Path $TestDir "$InstallerDir\Install.ps1" | Should -Exist
        }

        It 'Install.ps1 contains correct values' {
            $content = Get-Content -Path (Join-Path $TestDir "$InstallerDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape($FileName))
            $content | Should -Match '/S '
            $content | Should -Match 'InstallationType=AllUsers'
        }

        It 'Install.ps1 has product name and version' {
            $content = Get-Content -Path (Join-Path $TestDir "$InstallerDir\Install.ps1") -Raw
            $content | Should -Match ([regex]::Escape('Install Miniconda 26.9.4-1...'))
            $content | Should -Not -Match '<APPNAME>|<VERSION>|<EXE>|<PARAMS>|<FILE>|<ExitCodes>'
        }
    }

    Context 'Call without -Destination' {

        It 'Use $PSScriptRoot as default destination root' {
            Mock Invoke-WebRequest { return $FakeReply } -ParameterFilter { -not $OutFile }
            Mock Invoke-WebRequest {
                param($Uri, $OutFile)
                Set-Content -Path $OutFile -Value 'fake exe content' -Force
            } -ParameterFilter { $OutFile }

            $expectedDir = Join-Path $ScriptDir $InstallerDir

            try {
                & $ScriptPath
                $expectedDir | Should -Exist
            }
            finally {
                Remove-Item -Path (Join-Path $ScriptDir 'Anaconda') -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context 'Listing request failed' {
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

    Context 'Latest file is not in the listing' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = '<html><body>nothing here</body></html>' } }
            & $ScriptPath -Destination $TestDir
            $script:exitCode = $LASTEXITCODE
        }

        It 'Return 1' {
            $exitCode | Should -Be 1
        }
    }

    Context 'No versioned file has the SHA256 of the latest file' {
        BeforeEach {
            $script:TestDir = Join-Path $TestDrive $((new-guid).guid)
            New-Item -Path $TestDir -ItemType Directory -Force | Out-Null

            $content = $FakeReply.Content -replace 'Miniconda3-py314_26.9.4-1-Windows-x86_64.exe', 'Other.exe'
            Mock Invoke-WebRequest { return [pscustomobject]@{ Content = $content } }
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

            Mock Invoke-WebRequest { return $FakeReply }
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

[CmdletBinding()]
param(
    [string]$Destination,
    [switch]$Install,
    [Parameter(HelpMessage = 'Architectures to build, one package each. x64 and x86 by default')]
    [ValidateSet('x64', 'x86')]
    [string[]]$Architecture = @('x64', 'x86')
)

# ------------------------------------------------------------------------------
# Product information
# Visual C++ v14 Redistributable: Visual Studio 2015 and all later versions.
# Microsoft's permanent vc14 link (the Visual Studio 2022 link stays on 14.44). The version is only
# inside the file, so the installer is downloaded to a temporary folder first and moved afterwards.
$productName = 'Visual C++ Redistributable'
$vendorName = 'Microsoft'
$productUrl = 'https://aka.ms/vc14/vc_redist.<ARCH>.exe'
$installParams = '/install /quiet /norestart'
$exitCodes = "0, 3010"
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# basic configuration
$rootPath = if ([string]::IsNullOrEmpty($Destination)) { $PSScriptRoot }
else { $Destination }
$fail = @{'ForegroundColor' = 'Red'}
$ProgressPreference = 'SilentlyContinue'
$vendorDir = Join-Path -Path $rootPath -ChildPath $vendorName
$failed = $false
$installScripts = @()
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# install script template
$installTemplateText = @'
#Requires -RunAsAdministrator
[CmdletBinding()]
param()

$exitCodes = <ExitCodes>
$installParams = @{
    'FilePath' = "<EXE>"
    'ArgumentList' = "<PARAMS>"
    'Wait' = $true
    'PassThru' = $true
}

try {
    Write-Host " * Install <APPNAME> <VERSION>..." -NoNewLine
    $exitCode = ( Start-Process @installParams).ExitCode
} catch {
    Write-Host "[FAIL]" -ForegroundColor 'Red'
    Write-Host $($_.Exception.Message) -ForegroundColor Red
    exit 1
}

if ($exitCode -notin $exitCodes) {
    Write-Host "[FAIL] Error Code: $exitCode" -ForegroundColor Red
} else {
    Write-Host "[OK]" -ForegroundColor 'Green'
}
exit $exitCode
'@
# ------------------------------------------------------------------------------


foreach ($arch in $Architecture) {
    Write-Host "Build installation for $vendorName $productName $arch :" -ForegroundColor Yellow

    # --------------------------------------------------------------------------
    # download installer to a temporary folder: the version is only inside the file
    $downloadUrl = $productUrl.Replace('<ARCH>', $arch)
    $fileName = "vc_redist.$arch.exe"
    $tempDir = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ([guid]::NewGuid().Guid)
    $tempPath = Join-Path -Path $tempDir -ChildPath $fileName
    try {
        $null = New-Item -Path $tempDir -ItemType Directory -Force
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        $failed = $true
        continue
    }
    $requestParams = @{
        'Uri'=$downloadUrl
        'OutFile'=$tempPath
        'UseBasicParsing'=$true
        'DisableKeepAlive'=$true
        'ErrorAction'='Stop'
    }
    try {
        Write-Host " * Download '$fileName' from '$downloadUrl'"
        $null = Invoke-WebRequest @requestParams
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        $failed = $true
        continue
    }
    # --------------------------------------------------------------------------


    # --------------------------------------------------------------------------
    # get product version from the file and validate
    try {
        $info = (Get-Item -Path $tempPath -ErrorAction Stop).VersionInfo
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        $failed = $true
        continue
    }
    # the link must give the redistributable of the asked architecture
    if ("$($info.FileDescription)" -notmatch "Redistributable \($arch\)") {
        Write-Host " * Expect $arch redistributable but got '$($info.FileDescription)'" @fail
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        $failed = $true
        continue
    }
    $version = "$($info.ProductVersion)".Trim()
    if ($version -match "^\d+(\.\d+)+$") {
        Write-Host " * Found product version $version"
    } else {
        Write-Host " * Cannot detect product version." @fail
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        $failed = $true
        continue
    }
    # --------------------------------------------------------------------------


    # --------------------------------------------------------------------------
    # Define variables to build path like Root\Vendor\AppName-Version
    $installerDir = Join-Path -Path $vendorDir -ChildPath "$productName $arch-$version"
    $installerPath = Join-Path -Path $installerDir -ChildPath $fileName

    # Create folder Structure and move the installer into it
    try {
        Write-Host " * Create folder '$installerDir'"
        $null = New-Item -Path $installerDir -ItemType Directory -Force
        Write-Host " * Move '$fileName' to '$installerDir'"
        Move-Item -Path $tempPath -Destination $installerPath -Force -ErrorAction Stop
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        $failed = $true
        continue
    } finally {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    # --------------------------------------------------------------------------


    # --------------------------------------------------------------------------
    # Create install script from template
    $installTemplate = $installTemplateText.Replace('<EXE>', '$PSScriptRoot\<FILE>')
    $installTemplate = $installTemplate.Replace('<PARAMS>', $installParams)
    $installTemplate = $installTemplate.Replace('<FILE>', $fileName)
    $installTemplate = $installTemplate.Replace('<ExitCodes>', $exitCodes)
    $installTemplate = $installTemplate.Replace('<APPNAME>', "$productName $arch")
    $installTemplate = $installTemplate.Replace('<VERSION>', $version)
    $scriptPath = Join-Path -Path $installerDir -ChildPath "Install.ps1"
    try {
        Write-Host " * Create 'install.ps1' in '$installerDir'"
        $installTemplate | Out-File -FilePath $scriptPath -Encoding utf8
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        $failed = $true
        continue
    }
    $installScripts += $scriptPath
    # --------------------------------------------------------------------------
}

if ($failed) {
    Write-Host "Some architectures were not built" @fail
    exit 1
}

# ------------------------------------------------------------------------------
# install product
if ( $Install ) { foreach ($scriptPath in $installScripts) { & $scriptPath } }
Write-Host "Done`n" -ForegroundColor Green
# ------------------------------------------------------------------------------

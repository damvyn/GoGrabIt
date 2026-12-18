[CmdletBinding()]
param( [string]$Destination, [switch]$Install )

# ------------------------------------------------------------------------------
# Product information
$productName = 'Revu'
$vendorName = 'Bluebeam'
# deployment package of Revu 21, redirects to a zip with the version in its path
$productUrl = 'https://bluebeam.com/MSIdeployx64'
$searchPattern = '/downloads/(\d+(?:\.\d+)+)/MSIBluebeamRevu[^/]+\.zip$'
$installParams = 'TRANSFORMS=:1033 BB_AUTO_UPDATE=0 BB_DISABLEANALYTICS=1 BB_DESKSHORTCUT=0 DISABLE_WELCOME=1 IGNORE_RBT=1 ADDLOCAL=ALL ALLUSERS=1 REBOOT=ReallySuppress /qn'
$exitCodes = "0, 3010"
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# basic configuration
$rootPath = if ([string]::IsNullOrEmpty($Destination)) { $PSScriptRoot }
else { $Destination }
$fail = @{'ForegroundColor' = 'Red'}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# get data from source
Write-Host "Build installation for $vendorName $productName :" -ForegroundColor Yellow
$ProgressPreference = 'SilentlyContinue'
$requestParams = @{
    'Uri'=$productUrl
    'Method'='Head'
    'UseBasicParsing'=$true
    'DisableKeepAlive'=$true
    'ErrorAction'='Stop'
}
try {
    $response = Invoke-WebRequest @requestParams
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# get product version and direct download Url
# final Url after all redirects: Windows PowerShell 5.1 / PowerShell 7
$downloadUrl = if ($response.BaseResponse.ResponseUri) { $response.BaseResponse.ResponseUri.AbsoluteUri }
else { $response.BaseResponse.RequestMessage.RequestUri.AbsoluteUri }
$version = [regex]::Match("$downloadUrl", $searchPattern).Groups[1].Value

# restore request parameters for the download
$requestParams.Remove('Method')

# validate
if ($version -match "^\d+(\.\d+)+$") {
    Write-Host " * Found product version $version"
} else {
    Write-Host " * Cannot detect product version." @fail
    exit 1
}
if ([string]::IsNullOrEmpty($downloadUrl)) {
    Write-Host " * Download link was not detected" @fail
    exit 1
} else { Write-Host " * Found download link $downloadUrl" }
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# Define variables to build path like Root\Vendor\AppName-Version
$fileName = Split-Path -Path $downloadUrl -Leaf
$vendorDir = Join-Path -Path $rootPath -ChildPath $vendorName
$installerDir = Join-Path -Path $vendorDir -ChildPath "$productName-$version"
$installerPath = Join-Path -Path $installerDir -ChildPath $fileName

# Create folder Structure
try {
    Write-Host " * Create folder '$installerDir'"
    $null = New-Item -Path $installerDir -ItemType Directory -Force
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# Download installer
$requestParams.Uri = $downloadUrl
$requestParams.OutFile = $installerPath
try {
    Write-Host " * Download '$fileName' to '$installerDir'"
    $null = Invoke-WebRequest @requestParams
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# Extract installers from zip archive
try {
    Write-Host " * Expand '$fileName' to '$installerDir'"
    Expand-Archive -Path $installerPath -DestinationPath $installerDir -Force
    Remove-Item $installerPath -Force
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}

# the archive has Revu and its OCR module
$fileName = Get-ChildItem -Path $installerDir -File -Filter 'Bluebeam Revu*.msi' |
    Select-Object -First 1 -ExpandProperty Name
$ocrFileName = Get-ChildItem -Path $installerDir -File -Filter 'BluebeamOCR*.msi' |
    Select-Object -First 1 -ExpandProperty Name
if ([string]::IsNullOrEmpty($fileName) -or [string]::IsNullOrEmpty($ocrFileName)) {
    Write-Host " * Revu or OCR msi was not found in the archive" @fail
    exit 1
}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# Create install script from template
$installTemplate = @'
#Requires -RunAsAdministrator
[CmdletBinding()]
param()

$exitCodes = <ExitCodes>
$packages = @(
    @{ 'File' = '<OCRFILE>'; 'Params' = 'ADDLOCAL=ALL ALLUSERS=1 REBOOT=ReallySuppress /qn' }
    @{ 'File' = '<FILE>'; 'Params' = '<PARAMS>' }
)

$result = 0
Write-Host " * Install <APPNAME> <VERSION>..." -NoNewLine
foreach ($package in $packages) {
    $installParams = @{
        'FilePath' = 'msiexec'
        'ArgumentList' = "/i `"$PSScriptRoot\$($package.File)`" $($package.Params)"
        'Wait' = $true
        'PassThru' = $true
    }
    try {
        $exitCode = ( Start-Process @installParams).ExitCode
    } catch {
        Write-Host "[FAIL]" -ForegroundColor 'Red'
        Write-Host $($_.Exception.Message) -ForegroundColor Red
        exit 1
    }

    if ($exitCode -notin $exitCodes) {
        Write-Host "[FAIL] $($package.File) Error Code: $exitCode" -ForegroundColor Red
        exit $exitCode
    }
    if ($exitCode -ne 0) { $result = $exitCode }
}

Write-Host "[OK]" -ForegroundColor 'Green'
exit $result
'@

$installTemplate = $installTemplate.Replace('<PARAMS>', $installParams)
$installTemplate = $installTemplate.Replace('<OCRFILE>', $ocrFileName)
$installTemplate = $installTemplate.Replace('<FILE>', $fileName)
$installTemplate = $installTemplate.Replace('<ExitCodes>', $exitCodes)
$installTemplate = $installTemplate.Replace('<APPNAME>', $productName)
$installTemplate = $installTemplate.Replace('<VERSION>', $version)
$scriptPath = Join-Path -Path $installerDir -ChildPath "Install.ps1"
try {
    Write-Host " * Create 'install.ps1' in '$installerDir'"
    $installTemplate | Out-File -FilePath $scriptPath -Encoding utf8
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
# ------------------------------------------------------------------------------

# ------------------------------------------------------------------------------
# install product
if ( $Install ) { & $scriptPath }
Write-Host "Done`n" -ForegroundColor Green
# ------------------------------------------------------------------------------

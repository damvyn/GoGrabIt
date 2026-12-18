[CmdletBinding()]
param( [string]$Destination, [switch]$Install )

# ------------------------------------------------------------------------------
# Product information
$productName = '3DxWare'
$vendorName = '3Dconnexion'
# the vendor does not publish the version of the file, so it is taken from the winget manifests
$productUrl = 'https://api.github.com/repos/microsoft/winget-pkgs/contents/manifests/3/3Dconnexion/3DxWare/10'
$manifestUrl = 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/3/3Dconnexion/3DxWare/10/{0}/3Dconnexion.3DxWare.10.installer.yaml'
$installParams = 'LoadSettings=`"$PSScriptRoot\3DxWareSettings.xml`" /quiet /norestart'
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
    'UseBasicParsing'=$true
    'DisableKeepAlive'=$true
    'ErrorAction'='Stop'
}
try {
    $response = Invoke-RestMethod @requestParams
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# get product version and direct download Url
# the folder names are the versions, the manifest of the highest one has the download Url
$version = $response |
    Where-Object { $_.type -eq 'dir' -and $_.name -match '^\d+(\.\d+)+$' } |
    Sort-Object { [version]$_.name } |
    Select-Object -Last 1 -ExpandProperty name
$downloadUrl = $null
if ($version) {
    $requestParams.Uri = $manifestUrl -f $version
    try {
        $response = Invoke-RestMethod @requestParams
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        exit 1
    }
    $downloadUrl = [regex]::Match("$response", 'InstallerUrl:\s*(https://\S+)').Groups[1].Value
}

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
# Create install script from template.
# The installer starts 3DxService (and its child processes) and leaves them running.
# Start-Process -Wait waits for the whole process tree, so Install.ps1 would never return:
# wait for the installer process only, then stop 3DxService and remove its autorun.
$installTemplate = @'
#Requires -RunAsAdministrator
[CmdletBinding()]
param()

$exitCodes = <ExitCodes>
$installParams = @{
    'FilePath' = "<EXE>"
    'ArgumentList' = "<PARAMS>"
    'PassThru' = $true
}

# Installation settings: no update check, no desktop icon
$settings = @"
<?xml version="1.0" encoding="utf-8"?>
<Settings>
  <ProductVersion><VERSION></ProductVersion>
  <InstallFolder><![CDATA[C:\Program Files\3Dconnexion\3DxWare]]></InstallFolder>
  <StringVariables>
    <StringVariable Id="AutoCheckForUpdates">0</StringVariable>
    <StringVariable Id="NoDesktopIcon">1</StringVariable>
  </StringVariables>
  <Components />
</Settings>
"@

function Stop-ProcessTree {
    param( [int]$ProcessId )
    Get-CimInstance -ClassName Win32_Process -Filter "ParentProcessId = $ProcessId" |
        ForEach-Object { Stop-ProcessTree -ProcessId $_.ProcessId }
    Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
}

try {
    Write-Host " * Install <APPNAME> <VERSION>..." -NoNewLine
    $settings | Out-File -FilePath "$PSScriptRoot\3DxWareSettings.xml" -Encoding utf8
    $process = Start-Process @installParams
    $null = $process.Handle # keep the handle, otherwise ExitCode can be empty
    $process.WaitForExit()  # the installer only, not the processes it leaves running
    $exitCode = $process.ExitCode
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

# Stop processes started at the end of the installation
Get-Process -Name '3DxService' -ErrorAction SilentlyContinue |
    ForEach-Object { Stop-ProcessTree -ProcessId $_.Id }

# Remove application autorun
$regPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
Remove-ItemProperty -Path $regPath -Name '3DxWare Service' -ErrorAction SilentlyContinue

exit $exitCode
'@

$installTemplate = $installTemplate.Replace('<EXE>', '$PSScriptRoot\<FILE>')
$installTemplate = $installTemplate.Replace('<PARAMS>', $installParams)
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

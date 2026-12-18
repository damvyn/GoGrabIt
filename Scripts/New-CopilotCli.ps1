[CmdletBinding()]
param( [string]$Destination, [switch]$Install )

# ------------------------------------------------------------------------------
# Product information
$productName = 'Copilot CLI'
$vendorName = 'GitHub'
# portable version, the msi installs per user only
$productUrl = 'https://api.github.com/repos/github/copilot-cli/releases/latest'
$searchPattern = '^copilot-win32-x64\.zip$'
$installDir = 'GitHub\CopilotCLI'
$binDir = 'GitHub\CopilotCLI'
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
$version = $response.tag_name -replace '^v', ''
$downloadUrl = $response.assets |
    Where-Object { $_.name -match $searchPattern } |
    Select-Object -First 1 -ExpandProperty browser_download_url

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
# Extract files from zip archive
$filesDir = Join-Path -Path $installerDir -ChildPath 'Files'
try {
    Write-Host " * Expand '$fileName' to '$filesDir'"
    Expand-Archive -Path $installerPath -DestinationPath $filesDir -Force
    Remove-Item $installerPath -Force
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
if (-not (Test-Path -Path "$filesDir\copilot.exe")) {
    Write-Host " * copilot.exe was not found in the archive" @fail
    exit 1
}
$fileName = 'Files\*'
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# Create install script from template
$installTemplate = @'
#Requires -RunAsAdministrator
[CmdletBinding()]
param()

$installDir = "$env:ProgramFiles\<INSTALLDIR>"
$binDir = "$env:ProgramFiles\<BINDIR>"

try {
    Write-Host " * Install <APPNAME> <VERSION>..." -NoNewLine
    $null = New-Item -Path $installDir -ItemType Directory -Force -ErrorAction Stop
    Copy-Item -Path "$PSScriptRoot\<FILE>" -Destination $installDir -Recurse -Force -ErrorAction Stop

    # add the folder to the machine PATH, keep not expanded variables as they are
    $subKey = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($subKey, $true)
    try {
        $path = $key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
        $entries = @($path -split ';' | Where-Object { $_ })
        if ($binDir -notin $entries.TrimEnd('\')) {
            $key.SetValue('Path', (($entries + $binDir) -join ';'), 'ExpandString')
        }
        # users cannot update files in Program Files
        $key.SetValue('COPILOT_AUTO_UPDATE', 'false', 'String')
    } finally { $key.Close() }
} catch {
    Write-Host "[FAIL]" -ForegroundColor 'Red'
    Write-Host $($_.Exception.Message) -ForegroundColor Red
    exit 1
}

Write-Host "[OK]" -ForegroundColor 'Green'
exit 0
'@

$installTemplate = $installTemplate.Replace('<FILE>', $fileName)
$installTemplate = $installTemplate.Replace('<APPNAME>', $productName)
$installTemplate = $installTemplate.Replace('<VERSION>', $version)
$installTemplate = $installTemplate.Replace('<INSTALLDIR>', $installDir)
$installTemplate = $installTemplate.Replace('<BINDIR>', $binDir)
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

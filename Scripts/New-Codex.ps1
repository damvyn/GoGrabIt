[CmdletBinding()]
param( [string]$Destination, [switch]$Install )

# ------------------------------------------------------------------------------
# Product information
$productName = 'Codex'
$vendorName = 'OpenAI'
$productUrl = 'https://api.github.com/repos/openai/codex/releases/latest'
$searchPattern = '^codex-package-x86_64-pc-windows-msvc\.tar\.gz$'
$installDir = 'OpenAI\Codex'
$binDir = 'OpenAI\Codex\bin'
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
$version = $response.tag_name -replace '^rust-v', ''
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
# Extract files from tar.gz archive. tar.exe does not throw, so check the exit code.
# Relative paths are used because tar.exe from Git takes C: for a host name
$filesDir = Join-Path -Path $installerDir -ChildPath 'Files'
try {
    Write-Host " * Expand '$fileName' to '$filesDir'"
    $null = New-Item -Path $filesDir -ItemType Directory -Force
    Push-Location -Path $installerDir
    try { tar.exe -xzf $fileName -C 'Files' } finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw "tar.exe failed with exit code $LASTEXITCODE" }
    Remove-Item $installerPath -Force
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
if (-not (Test-Path -Path "$filesDir\bin\codex.exe")) {
    Write-Host " * codex.exe was not found in the archive" @fail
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

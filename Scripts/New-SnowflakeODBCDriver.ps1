[CmdletBinding()]
param( [string]$Destination, [switch]$Install )

# ------------------------------------------------------------------------------
# Product information
$productName = 'Snowflake ODBC Driver'
$vendorName = 'Snowflake'
# Azure mirror of the Snowflake client repository (the main one, sfc-repo.snowflakecomputing.com,
# returns 403 on some networks). The List Blobs API returns one folder per version: odbc/win64/<version>/
$repoUrl = 'https://sfc-repo.azure.snowflakecomputing.com'
$productUrl = "$repoUrl/?restype=container&comp=list&prefix=odbc/win64/&delimiter=/"
$fileUrl = "$repoUrl/odbc/win64/{0}/snowflake64_odbc-{0}.msi"
$checkLast = 3   # newest versions checked for the MSI
$installParams = '/i `"$PSScriptRoot\<FILE>`" ALLUSERS=1 REBOOT=ReallySuppress /qn'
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
    $response = Invoke-WebRequest @requestParams
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# get product version and direct download Url
# The XML starts with a BOM (one character in PowerShell 7, three in Windows PowerShell 5.1):
# everything before the first '<' is dropped
try {
    $xml = [xml]("$($response.Content)" -replace '^[^<]+', '')
} catch {
    Write-Host " * Cannot parse response: $($_.Exception.Message)" @fail
    exit 1
}
$versions = @($xml.EnumerationResults.Blobs.BlobPrefix |
    Where-Object { $_.Name -match '^odbc/win64/(\d+(\.\d+)+)/$' } |
    ForEach-Object { [version]$Matches[1] } |
    Sort-Object -Descending)

# A version folder can be there before its MSI (upload in progress): the newest version whose MSI
# answers a HEAD request wins. The folder 'latest/' holds old MSIs and is ignored by the pattern
$version = $null
$downloadUrl = $null
$headParams = $requestParams.Clone()
$headParams.Method = 'Head'
foreach ($item in $versions | Select-Object -First $checkLast) {
    $headParams.Uri = $fileUrl -f $item
    try {
        $null = Invoke-WebRequest @headParams
        $version = "$item"
        $downloadUrl = $headParams.Uri
        break
    } catch {
        Write-Host " * Version $item is skipped: $($_.Exception.Message)"
    }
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

# Download installer. Reuse $requestParams with additional data
$requestParams.Uri = $downloadUrl
$requestParams.OutFile = $installerPath
try {
    Write-Host " * Download '$fileName' to '$installerDir'"
    $null = Invoke-WebRequest @requestParams
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}


# Create install script
$scriptTemplate = @'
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

$scriptTemplate = $scriptTemplate.Replace('<EXE>', 'msiexec')
$scriptTemplate = $scriptTemplate.Replace('<PARAMS>', $installParams)
$scriptTemplate = $scriptTemplate.Replace('<FILE>', $fileName)
$scriptTemplate = $scriptTemplate.Replace('<ExitCodes>', $exitCodes)
$scriptTemplate = $scriptTemplate.Replace('<APPNAME>', $productName)
$scriptTemplate = $scriptTemplate.Replace('<VERSION>', $version)
$ScriptPath = Join-Path -Path $installerDir -ChildPath "Install.ps1"
try {
    Write-Host " * Create 'install.ps1' in '$installerDir'"
    $scriptTemplate | Out-File -FilePath $ScriptPath -Encoding utf8
} catch {
    Write-Host " * $($_.Exception.Message)" @fail
    exit 1
}

# ------------------------------------------------------------------------------
# install product
if ( $Install ) { & $scriptPath }
Write-Host "Done`n" -ForegroundColor Green
# ------------------------------------------------------------------------------
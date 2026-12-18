#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Runs every Scripts\New-*.ps1 with -Install, one after another, and continues after a reboot.
.DESCRIPTION
    Test helper for a full bulk run on a test machine.
    * Writes a transcript and one log per script to <Destination>\_BulkInstall.
    * Keeps the progress in <Destination>\_BulkInstall\State.json, saved before and after each script.
    * Registers the scheduled task 'GoGrabIt Bulk Install' that starts this script again when the
      same user logs on (elevated, in a visible window). The task is removed when the run is complete.
      For a reboot without any user action, turn on auto logon on the test machine.
    * A script that was running when the machine restarted is marked 'Rebooted' and is not started
      again: an installer that reboots the machine would do it again and again.
    * A script that runs longer than -TimeoutMinutes is stopped with its whole process tree.
    * Exit codes 0, 3010 and 1641 count as success. 3010 (reboot required) restarts the machine
      only with -RebootOnRequest. After 1641 the installer itself restarts the machine.
    Start it once; to start over use -Restart. Parameters other than -Destination are stored in the
    state file, so a resumed run uses the values from the first start.
.EXAMPLE
    .\Invoke-BulkInstall.ps1 -Destination D:\BulkTest
.EXAMPLE
    .\Invoke-BulkInstall.ps1 -Include 'New-7Zip.ps1', 'New-VcRedist.ps1' -RebootOnRequest
#>
[CmdletBinding()]
param(
    [string]$Destination = "$env:SystemDrive\GoGrabIt",
    [string]$ScriptPath = (Join-Path -Path $PSScriptRoot -ChildPath 'Scripts'),
    [string[]]$Include = @('New-*.ps1'),
    [string[]]$Exclude = @(),
    [double]$TimeoutMinutes = 60,
    [switch]$RebootOnRequest,
    [switch]$Restart
)

# ------------------------------------------------------------------------------
# basic configuration
$taskName = 'GoGrabIt Bulk Install'
$successCodes = @(0, 3010, 1641)
$workDir = Join-Path -Path $Destination -ChildPath '_BulkInstall'
$logDir = Join-Path -Path $workDir -ChildPath 'Logs'
$statePath = Join-Path -Path $workDir -ChildPath 'State.json'
$transcriptPath = Join-Path -Path $workDir -ChildPath 'Transcript.log'
$psExe = (Get-Process -Id $PID).Path # the same PowerShell for the scripts and for the resume task
$fail = @{'ForegroundColor' = 'Red'}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# functions
function Save-State {
    param( [object]$State )
    $State | ConvertTo-Json -Depth 5 | Out-File -FilePath $statePath -Encoding utf8 -ErrorAction Stop
}

function Stop-ProcessTree {
    [CmdletBinding(SupportsShouldProcess)]
    param( [int]$ProcessId )
    Get-CimInstance -ClassName Win32_Process -Filter "ParentProcessId = $ProcessId" |
        ForEach-Object { Stop-ProcessTree -ProcessId $_.ProcessId }
    if ($PSCmdlet.ShouldProcess("process $ProcessId", 'Stop')) {
        Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
    }
}

# Print lines added to a log since the last call; returns the number of lines printed so far
function Show-NewLine {
    param( [string]$Path, [int]$Shown )
    $lines = @(Get-Content -Path $Path -ErrorAction SilentlyContinue)
    for ($i = $Shown; $i -lt $lines.Count; $i++) { Write-Host "   | $($lines[$i])" }
    return [Math]::Max($Shown, $lines.Count)
}

# Run one New-*.ps1 -Install in its own PowerShell process.
# Waits for that process only (an installer may leave services running) and returns its exit code,
# or $null after the timeout.
function Invoke-InstallScript {
    param( [string]$Path, [string]$LogPath, [double]$Timeout )

    # New-*.ps1 ends without 'exit' after a successful install: pass Install.ps1's code on
    # all streams as plain text to stdout: no CLIXML or error records on stderr, one copy of Write-Host
    $command = "`$ProgressPreference = 'SilentlyContinue'; & '{0}' -Destination '{1}' -Install *>&1 | ForEach-Object {{ `"`$_`" }}; exit `$LASTEXITCODE" -f
        $Path.Replace("'", "''"), $Destination.Replace("'", "''")
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
    $processParams = @{
        'FilePath' = $psExe
        'ArgumentList' = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -OutputFormat Text -EncodedCommand $encoded"
        'RedirectStandardOutput' = $LogPath
        'RedirectStandardError' = "$LogPath.err"
        'NoNewWindow' = $true
        'PassThru' = $true
        'ErrorAction' = 'Stop'
    }
    $process = Start-Process @processParams
    $null = $process.Handle # keep the handle, otherwise ExitCode can be empty
    $deadline = (Get-Date).AddMinutes($Timeout)
    $shown = 0
    while (-not $process.WaitForExit(1000)) {
        $shown = Show-NewLine -Path $LogPath -Shown $shown
        if ((Get-Date) -gt $deadline) {
            Stop-ProcessTree -ProcessId $process.Id
            $null = Show-NewLine -Path $LogPath -Shown $shown
            return $null
        }
    }
    $process.WaitForExit() # flush the redirected output
    $null = Show-NewLine -Path $LogPath -Shown $shown
    Get-Content -Path "$LogPath.err" -ErrorAction SilentlyContinue |
        ForEach-Object { Write-Host "   | $_" @fail }
    return $process.ExitCode
}

function Register-ResumeTask {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $taskDestination = $Destination.TrimEnd('\')
    if ($taskDestination -match ':$') { $taskDestination += '\.' } # "C:\" would escape the quote
    $taskArgs = "-NoProfile -NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Destination `"$taskDestination`""
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $trigger.Delay = 'PT1M' # give the network a minute
    $taskParams = @{
        'TaskName' = $taskName
        'Action' = New-ScheduledTaskAction -Execute $psExe -Argument $taskArgs
        'Trigger' = $trigger
        'Principal' = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
        'Settings' = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Days 3)
        'Force' = $true
        'ErrorAction' = 'Stop'
    }
    $null = Register-ScheduledTask @taskParams
}

# After a reboot the network may come up later than the logon
function Wait-Network {
    for ($i = 0; $i -lt 30; $i++) {
        try {
            $null = Resolve-DnsName -Name 'api.github.com' -ErrorAction Stop
            return
        } catch { Start-Sleep -Seconds 10 }
    }
    Write-Host " * Network is still not available, continue anyway" @fail
}
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# one run at a time: the logon task may start while a manual run is still active
$mutex = New-Object -TypeName System.Threading.Mutex -ArgumentList $false, 'Global\GoGrabItBulkInstall'
try { $owned = $mutex.WaitOne(0) }
catch [System.Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) {
    Write-Host " * Bulk install is already running" @fail
    exit 1
}

$transcript = $false
try {
    try {
        $null = New-Item -Path $logDir -ItemType Directory -Force -ErrorAction Stop
        $null = Start-Transcript -Path $transcriptPath -Append -ErrorAction Stop
        $transcript = $true
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        exit 1
    }
    Write-Host "Bulk install to '$Destination' :" -ForegroundColor Yellow
    # ------------------------------------------------------------------------------


    # ------------------------------------------------------------------------------
    # new run or resume
    $resumed = (Test-Path -Path $statePath) -and -not $Restart
    if ($resumed) {
        try {
            $state = Get-Content -Path $statePath -Raw -ErrorAction Stop | ConvertFrom-Json
        } catch {
            Write-Host " * Cannot read '$statePath': $($_.Exception.Message)" @fail
            exit 1
        }
        Write-Host " * Resume the run started $($state.Created)"

        # a script that was running when the machine went down
        $lastBoot = (Get-CimInstance -ClassName Win32_OperatingSystem).LastBootUpTime
        foreach ($item in @($state.Items | Where-Object { $_.Status -eq 'Running' })) {
            $item.Status = if ([datetime]$item.Start -lt $lastBoot) { 'Rebooted' } else { 'Interrupted' }
            $item.End = (Get-Date).ToString('o')
            Write-Host " * $($item.Name) was running at the last stop, marked as $($item.Status)" @fail
        }
    } else {
        $scripts = @(Get-ChildItem -Path (Join-Path -Path $ScriptPath -ChildPath '*') -Include $Include -Exclude $Exclude -File |
            Sort-Object -Property Name)
        if ($scripts.Count -eq 0) {
            Write-Host " * No scripts found in '$ScriptPath'" @fail
            exit 1
        }
        $state = [pscustomobject]@{
            'Created' = (Get-Date).ToString('o')
            'TimeoutMinutes' = $TimeoutMinutes
            'RebootOnRequest' = [bool]$RebootOnRequest
            'Items' = @($scripts | ForEach-Object {
                [pscustomobject]@{
                    'Name' = $_.Name
                    'Path' = $_.FullName
                    'Status' = 'Pending'
                    'ExitCode' = $null
                    'Start' = $null
                    'End' = $null
                }
            })
        }
        Write-Host " * New run with $($scripts.Count) scripts from '$ScriptPath'"
    }

    try {
        Save-State -State $state
        Register-ResumeTask
        Write-Host " * Scheduled task '$taskName' continues the run after a reboot"
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
        exit 1
    }
    if ($resumed) { Wait-Network }
    # ------------------------------------------------------------------------------


    # ------------------------------------------------------------------------------
    # run the scripts
    $pending = @($state.Items | Where-Object { $_.Status -eq 'Pending' })
    $total = @($state.Items).Count
    foreach ($item in $pending) {
        $number = [array]::IndexOf(@($state.Items), $item) + 1
        Write-Host "[$number/$total] $($item.Name)" -ForegroundColor Yellow
        $item.Status = 'Running'
        $item.Start = (Get-Date).ToString('o')
        try { Save-State -State $state }
        catch {
            Write-Host " * $($_.Exception.Message)" @fail
            exit 1
        }

        $logPath = Join-Path -Path $logDir -ChildPath ($item.Name -replace '\.ps1$', '.log')
        try {
            $exitCode = Invoke-InstallScript -Path $item.Path -LogPath $logPath -Timeout $state.TimeoutMinutes
            if ($null -eq $exitCode) { $item.Status = 'Timeout' }
            elseif ($exitCode -in $successCodes) { $item.Status = 'Success' }
            else { $item.Status = 'Failed' }
            $item.ExitCode = $exitCode
        } catch {
            Write-Host " * $($_.Exception.Message)" @fail
            $item.Status = 'Failed'
        }
        $item.End = (Get-Date).ToString('o')
        try { Save-State -State $state }
        catch {
            Write-Host " * $($_.Exception.Message)" @fail
            exit 1
        }
        $color = if ($item.Status -eq 'Success') { 'Green' } else { 'Red' }
        Write-Host " * $($item.Status), exit code $($item.ExitCode)" -ForegroundColor $color

        if ($item.ExitCode -eq 1641) {
            Write-Host " * The installer restarts the computer, the run continues after the logon" -ForegroundColor Yellow
            Start-Sleep -Seconds 300
            Write-Host " * No restart within 5 minutes, continue" -ForegroundColor Yellow
        } elseif ($item.ExitCode -eq 3010 -and $state.RebootOnRequest) {
            Write-Host " * Reboot required: restart the computer, the run continues after the logon" -ForegroundColor Yellow
            Restart-Computer -Force
            exit 0
        }
    }
    # ------------------------------------------------------------------------------


    # ------------------------------------------------------------------------------
    # summary
    try {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction Stop
        Write-Host " * Scheduled task '$taskName' removed"
    } catch {
        Write-Host " * $($_.Exception.Message)" @fail
    }
    $state.Items |
        Select-Object -Property Name, Status, ExitCode, @{n = 'Minutes'; e = {
            if ($_.Start -and $_.End) { [Math]::Round(([datetime]$_.End - [datetime]$_.Start).TotalMinutes, 1) } }} |
        Format-Table -AutoSize | Out-String | Write-Host
    $failed = @($state.Items | Where-Object { $_.Status -in 'Failed', 'Timeout', 'Interrupted' })
    if ($failed.Count -gt 0) {
        Write-Host "Done, $($failed.Count) of $total failed. Logs: '$logDir'`n" @fail
        exit 1
    }
    Write-Host "Done`n" -ForegroundColor Green
    exit 0
} finally {
    if ($transcript) { $null = Stop-Transcript }
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}

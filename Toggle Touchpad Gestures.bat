<# :
@echo off
setlocal
set "TPG_ARGS=%*"
set "TPG_FILE=%~f0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression (Get-Content -Raw -LiteralPath '%~f0')"
endlocal
exit /b %ERRORLEVEL%
#>

$ErrorActionPreference = 'Stop'

$__args = "$env:TPG_ARGS"
$Status = ($__args -match '(?i)(^|\s)-Status(\s|$)')
$DryRun = ($__args -match '(?i)(^|\s)-DryRun(\s|$)')

$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin -and -not $Status -and -not $DryRun) {
    Write-Host 'Requesting administrator permission (needed to restart the touchpad driver)...'
    $self = $env:TPG_FILE
    if (-not $self) { $self = $PSCommandPath }
    $argLine = '-NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression (Get-Content -Raw -LiteralPath ''{0}'')"'.Replace('{0}', $self.Replace("'", "''"))
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -Verb RunAs | Out-Null
        exit 0
    }
    catch {
        Write-Host 'Elevation was cancelled - gestures were NOT changed.' -ForegroundColor Yellow
        Start-Sleep -Seconds 4
        exit 1
    }
}

$ptpKey   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PrecisionTouchPad'
$stateKey = 'HKCU:\Software\TouchpadGestureToggle'

$toggleValues = @(
    'ThreeFingerSlideEnabled',
    'ThreeFingerTapEnabled',
    'FourFingerSlideEnabled',
    'FourFingerTapEnabled',
    'ThreeFingerFlickEnabled',
    'FourFingerFlickEnabled'
)

$fallbackOn = @{
    'ThreeFingerSlideEnabled' = 0x00000001
    'ThreeFingerTapEnabled'   = 0x0000FFFF
    'FourFingerSlideEnabled'  = 0x0000FFFF
    'FourFingerTapEnabled'    = 0x00000002
    'ThreeFingerFlickEnabled' = 0x00000001
    'FourFingerFlickEnabled'  = 0x00000001
}

if (-not (Test-Path $ptpKey)) {
    Write-Host 'ERROR: Precision touchpad settings key not found in the registry.' -ForegroundColor Red
    Write-Host 'This program only works on PCs with a Windows precision touchpad.'
    Start-Sleep -Seconds 6
    exit 1
}

$ptp = Get-ItemProperty -Path $ptpKey

$stateOn = $true
if (Test-Path $stateKey) {
    $st = Get-ItemProperty -Path $stateKey -ErrorAction SilentlyContinue
    if ($null -ne $st -and $null -ne $st.State) { $stateOn = ($st.State -ne 0) }
}

function Show-Status([bool]$on) {
    Write-Host ''
    if ($on) {
        Write-Host '  Touchpad 3/4-finger gestures: ON' -ForegroundColor Green
        Write-Host '     3-finger tap         -> custom action (Windows key)'
        Write-Host '     4-finger swipe up    -> volume up'
        Write-Host '     4-finger swipe down  -> volume down'
        Write-Host '     4-finger tap         -> notification center'
        Write-Host '  Run this program again to turn gestures OFF.'
    }
    else {
        Write-Host '  Touchpad 3/4-finger gestures: OFF' -ForegroundColor Yellow
        Write-Host '  Run this program again to turn gestures back ON.'
    }
    Write-Host ''
}

Show-Status $stateOn

if ($Status) { Start-Sleep -Seconds 5; exit 0 }

if ($stateOn) {
    if (-not $DryRun) {
        if (-not (Test-Path $stateKey)) { New-Item -Path $stateKey -Force | Out-Null }
        foreach ($name in $toggleValues) {
            $cur = $ptp.$name
            if ($null -eq $cur) { $cur = 0 }
            New-ItemProperty -Path $stateKey -Name ("Backup_" + $name) -Value ([int]$cur) -PropertyType DWord -Force | Out-Null
        }
        foreach ($name in $toggleValues) {
            Set-ItemProperty -Path $ptpKey -Name $name -Value 0 -Type DWord
        }
        New-ItemProperty -Path $stateKey -Name 'State' -Value 0 -PropertyType DWord -Force | Out-Null
    }
    Write-Host '  Turning gestures OFF... (your custom mapping was saved)' -ForegroundColor Cyan
    $stateOn = $false
}
else {
    if (-not $DryRun) {
        foreach ($name in $toggleValues) {
            $val = $null
            if (Test-Path $stateKey) {
                $b   = Get-ItemProperty -Path $stateKey
                $val = $b.("Backup_" + $name)
            }
            if ($null -eq $val) { $val = $fallbackOn[$name] }
            Set-ItemProperty -Path $ptpKey -Name $name -Value ([int]$val) -Type DWord
        }
        New-ItemProperty -Path $stateKey -Name 'State' -Value 1 -PropertyType DWord -Force | Out-Null
    }
    Write-Host '  Turning gestures ON... (restoring your custom mapping)' -ForegroundColor Cyan
    $stateOn = $true
}

if ($DryRun) {
    Write-Host '  [DryRun] Registry writes and device restart were SKIPPED.'
    Start-Sleep -Seconds 5
    exit 0
}

Write-Host '  Applying changes - restarting touchpad components (a few seconds)...'

function Invoke-Apply {
    $ids = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
        ($_.InstanceId -like 'ACPI\MSFT0001*' -or $_.InstanceId -like 'HID\MSFT0001*') -and $_.Status -eq 'OK'
    } | ForEach-Object { $_.InstanceId })

    if ($ids.Count -eq 0) {
        Write-Host '   - touchpad device not found, change applies at next sign-in' -ForegroundColor Yellow
        $script:appliedOk = $false
    }

    foreach ($id in $ids) {
        pnputil /restart-device "$id" | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-Host ('   - device restart failed for ' + $id) -ForegroundColor Yellow
            $script:appliedOk = $false
        }
    }

    try {
        Restart-Service TextInputManagementService -Force -ErrorAction Stop
    }
    catch {
        Write-Host '   - could not restart TextInputManagementService' -ForegroundColor Yellow
        $script:appliedOk = $false
    }

    Get-Process RuntimeBroker, sihost -ErrorAction SilentlyContinue | Stop-Process -Force
}

$script:appliedOk = $true
Invoke-Apply

if ($appliedOk) {
    Write-Host '  Done - the new state is active right now. No reboot needed.' -ForegroundColor Green
}
else {
    Write-Host '  Some steps did not fully succeed. The new state will still' -ForegroundColor Yellow
    Write-Host '  be active after your next sign-in (or reboot).'
}

Show-Status $stateOn
Start-Sleep -Seconds 6

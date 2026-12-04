param(
    [string]$Serial = '192.168.3.43:5555',
    # Resume observation if network debugging was switched off during reboot.
    [int]$PreviousBootCount = -1,
    [int]$TimeoutSeconds = 180
)
$ErrorActionPreference = 'Stop'
function Read-BootCount {
    $value = & adb -s $Serial shell settings get global boot_count
    if ($LASTEXITCODE -ne 0 -or "$value" -notmatch '^\d+$') {
        throw 'Cannot read boot count.'
    }
    return [int]$value
}
if ($PreviousBootCount -lt 0) {
    & "$PSScriptRoot/check-startup.ps1" -Serial $Serial
    $PreviousBootCount = Read-BootCount
    Write-Output "Boot count before reboot: $PreviousBootCount"
    & adb -s $Serial reboot
    if ($LASTEXITCODE -ne 0) { throw 'Reboot command failed.' }
}
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
do {
    if ($Serial -match ':\d+$') { & adb connect $Serial *> $null }
    if ((& adb -s $Serial get-state 2>$null) -eq 'device' -and
        (& adb -s $Serial shell getprop sys.boot_completed) -eq '1' -and
        (Read-BootCount) -gt $PreviousBootCount) {
        try {
            & "$PSScriptRoot/check-startup.ps1" -Serial $Serial
            Write-Output 'PASS: service observed after a verified reboot.'
            return
        } catch { $lastCheck = $_.Exception.Message }
    }
    Start-Sleep -Seconds 5
} while ((Get-Date) -lt $deadline)
if ($lastCheck) { throw $lastCheck }
throw "Reboot not observable. Restore ADB and resume with -PreviousBootCount $PreviousBootCount."

param([string]$Serial = '192.168.3.43:5555')
$ErrorActionPreference = 'Stop'
function Read-Adb([string[]]$Arguments) {
    $result = & adb -s $Serial @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "ADB failed: $($result -join [Environment]::NewLine)" }
    return $result -join [Environment]::NewLine
}
# Deliberately do not start activities/services or send broadcasts to the app.
$package = Read-Adb @('shell', 'dumpsys', 'package', 'com.example.xiaomi_tv')
$services = Read-Adb @('shell', 'dumpsys', 'activity', 'services', 'com.example.xiaomi_tv')
$overlay = Read-Adb @('shell', 'appops', 'get', 'com.example.xiaomi_tv', 'SYSTEM_ALERT_WINDOW')
$userState = [regex]::Match($package, 'User 0:[^\r\n]*').Value
if (!$userState) { throw 'Application user state unavailable; startup is not verified.' }
$stopped = $userState -match 'stopped=true'
$running = $services -match '(?ms)^\s*\* ServiceRecord[^\r\n]*AntiAddictionService[^\r\n]*\r?\n(?:(?!^\s*\* ServiceRecord).)*?^\s*app=ProcessRecord\{[^\r\n]*:com\.example\.xiaomi_tv/'
$overlayAllowed = $overlay -match 'SYSTEM_ALERT_WINDOW:\s*allow'
[pscustomobject]@{
    CheckedAt = (Get-Date).ToString('s')
    ForceStopped = $stopped
    GuardServiceRunning = $running
    OverlayAllowed = $overlayAllowed
} | Format-List
if ($stopped -or !$running -or !$overlayAllowed) {
    throw 'FAIL: guard is not ready after startup. No app launch was performed by this check.'
}
Write-Output 'PASS current service presence only; automatic timed quiz still requires observation.'

param([string]$Serial = '192.168.3.43:5555')
$ErrorActionPreference = 'Stop'
function SavedTime {
    $xml = & adb -s $Serial shell run-as com.example.xiaomi_tv cat shared_prefs/guard_progress.xml
    return [regex]::Match(($xml -join ''), 'name="elapsedMs" value="(\d+)"').Groups[1].Value
}
try {
    & adb -s $Serial shell input keyevent KEYCODE_SLEEP
    Start-Sleep -Seconds 5
    $a = SavedTime
    Start-Sleep -Seconds 10
    $b = SavedTime
    if (!$a -or $a -ne $b) { throw "Standby timer changed: $a -> $b" }
    Write-Output "PASS standby persisted milliseconds stable: $a"
} finally {
    $power = & adb -s $Serial shell dumpsys power
    if (($power -join '') -match 'mWakefulness=Asleep') {
        & adb -s $Serial shell input keyevent KEYCODE_POWER
    }
}
$deadline = (Get-Date).AddSeconds(150)
do {
    Start-Sleep -Seconds 5
    $state = & adb -s $Serial shell dumpsys activity services com.example.xiaomi_tv
    if ($LASTEXITCODE -ne 0) { throw 'Device disconnected; recovery not verified' }
} while (($state -join '') -notmatch 'ServiceRecord.*AntiAddictionService' -and (Get-Date) -lt $deadline)
if (($state -join '') -notmatch 'ServiceRecord.*AntiAddictionService') { throw 'FAIL service did not automatically recover after standby' }
Write-Output "PASS wake recovery: $state"

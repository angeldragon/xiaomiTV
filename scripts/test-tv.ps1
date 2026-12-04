param([string]$Serial = '192.168.3.43:5555')
$ErrorActionPreference = 'Stop'
$Package = 'com.example.xiaomi_tv'
$overlay = (& adb -s $Serial shell appops get $Package SYSTEM_ALERT_WINDOW) -join ''
if ($overlay -notmatch 'SYSTEM_ALERT_WINDOW: allow') {
    throw 'Overlay permission missing; grant SYSTEM_ALERT_WINDOW before running the test'
}
function Broadcast([string]$Action, [string[]]$Extras = @()) {
    $output = & adb -s $Serial shell am broadcast -n "$Package/.SelfTestReceiver" -a "$Package.$Action" @Extras
    if ($LASTEXITCODE -ne 0) { throw "ADB failed: $output" }
    return ($output -join "`n")
}
function Expect([string]$Value, [string]$Pattern, [string]$Label) {
    if ($Value -notmatch $Pattern) { throw "$Label : $Value" }
    Write-Output "PASS $Label : $Value"
}
if (!( (& adb -s $Serial shell dumpsys audio) -match 'AudioPlaybackConfiguration.*state:started.*usage=USAGE_MEDIA' )) {
    throw 'Start media playback on the TV before checking the automatic threshold.'
}
try {
    Broadcast CONFIG @('--ez', 'enabled', 'true', '--ei', 'minutes', '1')
    Broadcast RESET
    # The real service clock must trigger this; never send SHOW_QUIZ or SET_WATCHED.
    $deadline = (Get-Date).AddSeconds(150)
    do {
        Start-Sleep -Seconds 5
        $window = (& adb -s $Serial shell dumpsys window) -join "`n"
    } while ($window -notmatch 'mCurrentFocus=Window\{[^\r\n]* com.example.xiaomi_tv\}' -and (Get-Date) -lt $deadline)
    if ($window -notmatch 'mCurrentFocus=Window\{[^\r\n]* com.example.xiaomi_tv\}') {
        throw 'No automatic overlay without debug wakeups'
    }
    $state = Broadcast STATE
    Expect $state 'showing=true,attempt=1,count=3' 'Automatic threshold'
    $before = [regex]::Match($state, 'seconds=(\d+)').Groups[1].Value
    Start-Sleep -Seconds 5
    Expect (Broadcast STATE) "seconds=$before," 'Quiz excludes elapsed time'
    & adb -s $Serial shell input keyevent KEYCODE_BACK
    Expect (Broadcast STATE) 'showing=true' 'Back cannot dismiss'
    Expect (Broadcast ANSWER @('--ez', 'correct', 'false')) 'showing=true,attempt=2,count=4' 'Wrong answer gives four'
    Expect (Broadcast ANSWER @('--ez', 'correct', 'false')) 'showing=true,attempt=3,count=5' 'Wrong answer gives five'
    Expect (Broadcast ANSWER @('--ez', 'correct', 'true')) 'seconds=0,showing=false,attempt=1' 'All correct resets'
    Broadcast CONFIG @('--ez', 'enabled', 'false')
    Start-Sleep -Seconds 5
    Expect (Broadcast STATE) 'seconds=0,showing=false' 'Disabled stops timer'
    Broadcast CONFIG @('--ez', 'enabled', 'true', '--ei', 'minutes', '30')
} finally {
    Broadcast CONFIG @('--ez', 'enabled', 'true', '--ei', 'minutes', '30')
    Broadcast RESET
}

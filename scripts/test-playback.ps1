param([string]$Serial = '192.168.3.43:5555')
$ErrorActionPreference = 'Stop'
function Broadcast([string]$Action, [string[]]$Extras = @()) {
    (& adb -s $Serial shell am broadcast -n com.example.xiaomi_tv/.SelfTestReceiver -a "com.example.xiaomi_tv.$Action" @Extras) -join "`n"
}
function Players { (& adb -s $Serial shell dumpsys audio) -join "`n" }
$initial = Players
$match = [regex]::Match($initial, 'AudioPlaybackConfiguration piid:(\d+)[^\r\n]*type:android.media.MediaPlayer[^\r\n]*state:started')
if (!$match.Success) { throw 'Start a video in the built-in TV player before this test' }
$playerId = $match.Groups[1].Value
Write-Output "Initial player $playerId is started"
try {
    Broadcast CONFIG @('--ei', 'minutes', '1', '--ez', 'enabled', 'true')
    Broadcast RESET
    $deadline = (Get-Date).AddSeconds(150)
    do {
        Start-Sleep -Seconds 5
        # Inspect system windows, not our receiver: broadcasts would unfreeze the app.
        $window = (& adb -s $Serial shell dumpsys window) -join "`n"
    } while ($window -notmatch 'mCurrentFocus=Window\{[^\r\n]* com.example.xiaomi_tv\}' -and (Get-Date) -lt $deadline)
    if ($window -notmatch 'mCurrentFocus=Window\{[^\r\n]* com.example.xiaomi_tv\}') {
        throw 'No automatic overlay without debug wakeups'
    }
    $state = Broadcast STATE
    if ($state -notmatch 'showing=true') { throw "No automatic quiz: $state" }
    Start-Sleep -Seconds 2
    if ((Players) -notmatch "AudioPlaybackConfiguration piid:$playerId[^\r\n]*state:paused") {
        throw "FAIL player $playerId did not pause"
    }
    Write-Output "PASS automatic quiz pauses native player $playerId"
    Broadcast ANSWER @('--ez', 'correct', 'false')
    if ((Players) -notmatch "AudioPlaybackConfiguration piid:$playerId[^\r\n]*state:paused") {
        throw 'FAIL wrong answer resumed playback'
    }
    Write-Output 'PASS wrong answer keeps video paused'
    Broadcast ANSWER @('--ez', 'correct', 'true')
    Start-Sleep -Seconds 3
    if ((Players) -notmatch "AudioPlaybackConfiguration piid:$playerId[^\r\n]*state:started") {
        throw 'FAIL correct answers did not resume playback'
    }
    Write-Output 'PASS correct answers resume native video'
} finally {
    Broadcast CONFIG @('--ei', 'minutes', '30')
    Broadcast RESET
}

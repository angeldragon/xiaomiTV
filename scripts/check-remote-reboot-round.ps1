# Run after selecting Restart in the TV power menu. Only ANSWER addresses the app,
# and only after the real system window and the paused player have been observed.
param(
    [Parameter(Mandatory)][int]$PreviousBootCount,
    [string]$Serial = '192.168.3.43:5555'
)
$ErrorActionPreference = 'Stop'
function Read-Tv([string[]]$Arguments) {
    $out = & adb -s $Serial shell @Arguments
    if ($LASTEXITCODE -ne 0) { throw "ADB failed: $($Arguments -join ' ')" }
    return $out -join "`n"
}
function Preference([string]$File, [string]$Key) {
    $xml = [xml](Read-Tv @('run-as','com.example.xiaomi_tv','cat',"shared_prefs/$File.xml"))
    $node = $xml.SelectSingleNode("/map/*[@name='$Key']")
    if (!$node) { throw "Missing $File/$Key" }
    return $node.GetAttribute('value')
}
$boot = [int](Read-Tv @('settings','get','global','boot_count'))
if ($boot -ne ($PreviousBootCount + 1) -or (Read-Tv @('getprop','sys.boot_completed')) -ne '1') {
    throw "Unexpected or incomplete boot: $PreviousBootCount -> $boot"
}
& "$PSScriptRoot/check-startup.ps1" -Serial $Serial
if ([int](Preference 'system_connection' 'boot') -ne $boot) { throw 'No system connection for this boot' }
$boundAt = Preference 'system_connection' 'uptimeMs'
$minutes = [int](Preference 'anti_addiction_guard' 'antiAddictionThresholdMinutes')
$baseline = [long](Preference 'guard_progress' 'elapsedMs')
Write-Output "BOOT $PreviousBootCount -> $boot; system connected at ${boundAt}ms; setting ${minutes}min; initial ${baseline}ms"
$deadline = (Get-Date).AddMinutes($minutes + 5)
$lastReport = (Get-Date).AddMinutes(-1)
$playingId = $null
$tvPid = (Read-Tv @('pidof','com.mitv.tvhome')).Trim()
$mainTrack = "AudioPlaybackConfiguration piid:(\d+)[^\r\n]*u/pid:\d+/$tvPid\s+state:"
do {
    $audio = Read-Tv @('dumpsys','audio')
    if ($audio -match ($mainTrack + 'started[^\r\n]*USAGE_MEDIA[^\r\n]*CONTENT_TYPE_MUSIC')) {
        $playingId = $Matches[1]
    }
    $window = Read-Tv @('dumpsys','window','windows')
    if ($window -notmatch 'mCurrentFocus=') { $window = Read-Tv @('dumpsys','window') }
    if ($window -match 'mCurrentFocus=Window\{[^\r\n]* com.example.xiaomi_tv\}') { break }
    if (((Get-Date) - $lastReport).TotalSeconds -ge 30) {
        $lastReport = Get-Date
        Write-Output "WATCH $($lastReport.ToString('HH:mm:ss')) elapsedMs=$(Preference 'guard_progress' 'elapsedMs') player=$playingId"
    }
    if ((Get-Date) -gt $deadline) { throw 'Timed quiz was not observed' }
    Start-Sleep -Seconds 4
} while ($true)
$atQuiz = [long](Preference 'guard_progress' 'elapsedMs')
if (!$playingId -or $atQuiz -lt (60000 * $minutes)) { throw "Missing playback or early quiz at ${atQuiz}ms" }
$paused = Read-Tv @('dumpsys','audio')
$pattern = "AudioPlaybackConfiguration piid:$playingId\s[^\r\n]*u/pid:\d+/$tvPid\s+state:paused[^\r\n]*USAGE_MEDIA[^\r\n]*CONTENT_TYPE_MUSIC"
if ($paused -notmatch $pattern) { throw 'Quiz appeared but the main video player was not paused' }
$player = $playingId
$receiver = 'com.example.xiaomi_tv/.SelfTestReceiver'
$state = Read-Tv @('am','broadcast','-n',$receiver,'-a','com.example.xiaomi_tv.STATE')
if ($state -notmatch 'showing=true,attempt=1,count=3') { throw "Unexpected first quiz: $state" }
$answer = Read-Tv @('am','broadcast','-n',$receiver,'-a','com.example.xiaomi_tv.ANSWER','--ez','correct','true')
if ($answer -notmatch 'seconds=0,showing=false') { throw "Quiz did not clear: $answer" }
$deadline = (Get-Date).AddSeconds(15)
do {
    if ((Read-Tv @('dumpsys','audio')) -match "AudioPlaybackConfiguration piid:$player\s[^\r\n]*state:started") {
        Write-Output "PASS boot=$boot boundMs=$boundAt quizMs=$atQuiz minutes=$minutes questions=3 player=$player paused/resumed"
        return
    }
    Start-Sleep -Seconds 1
} while ((Get-Date) -lt $deadline)
throw 'Player did not resume after correct answers'

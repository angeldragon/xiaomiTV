param([string]$Serial = '192.168.3.43:5555')
$ErrorActionPreference = 'Stop'
function Key([string]$Code, [switch]$Long) {
    $argsForKey = @('shell','input','keyevent')
    if ($Long) { $argsForKey += '--longpress' }
    & adb -s $Serial @argsForKey $Code
    if ($LASTEXITCODE -ne 0) { throw "Failed to send $Code" }
}
$boot = & adb -s $Serial shell settings get global boot_count
if ($LASTEXITCODE -ne 0 -or $boot -notmatch '^\d+$') { throw 'Boot count unavailable' }
Key KEYCODE_POWER -Long
Start-Sleep -Seconds 1
for ($step = 0; $step -lt 6; $step++) {
    if (!((& adb -s $Serial shell dumpsys window) -match 'mCurrentFocus=Window\{[^}]*ShutdownActions\}')) {
        throw 'REDMI power menu not focused'
    }
    $path = '/data/local/tmp/guard-remote-power.xml'
    & adb -s $Serial shell rm -f $path
    & adb -s $Serial shell uiautomator dump $path | Out-Null
    $xml = [xml]((& adb -s $Serial shell cat $path) -join '')
    $focus = $xml.SelectSingleNode('//node[@focused="true"]')
    if (!$focus) { throw 'Cannot identify the selected menu item' }
    if ($focus.GetAttribute('resource-id') -eq 'android:id/reboot' -and
        $focus.SelectSingleNode('.//node[@text="重启"]')) {
        Write-Output "Remote Restart selected; previous boot count $boot"
        Key KEYCODE_DPAD_CENTER
        return
    }
    Key KEYCODE_DPAD_RIGHT
}
throw 'Restart item not found'

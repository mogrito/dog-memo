# 실제 윈도우 화면에서 앱을 띄우고 작업표시줄까지 전체 화면 캡처
param([string]$Exe, [string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
New-Item -ItemType Directory -Force $Out | Out-Null
$env:DOG_MEMO_DIR = Join-Path $env:RUNNER_TEMP 'dog'
New-Item -ItemType Directory -Force "$env:DOG_MEMO_DIR\memos" | Out-Null
Set-Content -Encoding utf8 "$env:DOG_MEMO_DIR\memos\a.txt" "장보기`n우유, 달걀, 식빵"
Set-Content -Encoding utf8 "$env:DOG_MEMO_DIR\memos\b.txt" "주말에 볼 영화`n추천 목록 정리"

function Shot($name) {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    [System.Drawing.Graphics]::FromImage($bmp).CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $bmp.Save((Join-Path $Out "$name.png"))
}
function Start-Dog([string[]]$Options) {
    $p = if ($Options) { Start-Process $Exe -ArgumentList $Options -PassThru } else { Start-Process $Exe -PassThru }
    Start-Sleep 5
    if ($p.HasExited) { throw "앱이 켜지자마자 종료됨: $($p.ExitCode)" }
    $p
}

# 앱 화면을 가리는 다른 창 최소화
(New-Object -ComObject Shell.Application).MinimizeAll()
Start-Sleep 2
$p = Start-Dog
Shot '1-dog-1'
# 움직이는 모습을 영상으로 만들 연속 화면
New-Item -ItemType Directory -Force "$Out\frames" | Out-Null
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$cpu = $p.TotalProcessorTime.TotalSeconds
$clock = [System.Diagnostics.Stopwatch]::StartNew()
for ($i = 0; $clock.Elapsed.TotalSeconds -lt 25; $i++) {
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $canvas = [System.Drawing.Graphics]::FromImage($bmp)
    $canvas.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $bmp.Save("$Out\frames\$($clock.ElapsedMilliseconds.ToString('00000')).jpg", [System.Drawing.Imaging.ImageFormat]::Jpeg)
    $canvas.Dispose(); $bmp.Dispose()
    Start-Sleep -Milliseconds 60
}
$p.Refresh()
if ($p.TotalProcessorTime.TotalSeconds - $cpu -lt 0.05) { throw '강아지가 멈춰 있음. 1-dog-1 화면에서 오류 창 확인' }
Write-Host ('강아지 CPU {0:N1}%, 메모리 {1:N0}MB' -f (100 * ($p.TotalProcessorTime.TotalSeconds - $cpu) / $clock.Elapsed.TotalSeconds), ($p.PrivateMemorySize64 / 1MB))
Stop-Process -Id $p.Id; Start-Sleep 1

# 윈도우 11 은 새 아이콘을 숨김 목록에 넣으므로 시계 옆에 항상 보이도록 설정
Get-ChildItem 'HKCU:\Control Panel\NotifyIconSettings' -ErrorAction SilentlyContinue |
    Where-Object { $_.GetValue('ExecutablePath') -like '*DogMemo.exe' } |
    ForEach-Object { Set-ItemProperty $_.PSPath IsPromoted 1 -Type DWord; Write-Host '시계 옆 아이콘 표시 설정' }

$p = Start-Dog '--open'
Shot '2-memo'
$byId = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::ProcessIdProperty), $p.Id
$byName = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), '설정'
$gear = $null
foreach ($w in [System.Windows.Automation.AutomationElement]::RootElement.FindAll('Children', $byId)) {
    if (-not $gear) { $gear = $w.FindFirst('Descendants', $byName) }
}
if (-not $gear) { throw '설정 아이콘을 찾지 못함' }
$gear.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
Start-Sleep 2
Shot '3-settings'
if ($p.HasExited) { throw '설정을 열다가 앱이 종료됨' }
# 설정에서 째림 표정을 눌러 실제로 바뀌는지 확인
$byFace = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), '째림'
$face = $null
foreach ($w in [System.Windows.Automation.AutomationElement]::RootElement.FindAll('Children', $byId)) {
    if (-not $face) { $face = $w.FindFirst('Descendants', $byFace) }
}
if (-not $face) { throw '표정 아이콘을 찾지 못함' }
$face.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
Start-Sleep 3
if ($p.HasExited -or (Get-ItemProperty 'HKCU:\Software\DogMemo').Face -ne 2) { throw '표정이 바뀌지 않음' }
Shot '5-face'
# 닫기 버튼을 누르면 메모 창이 사라지고 앱은 계속 실행되는지 확인
$byClose = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), '닫기'
function Find-Close { foreach ($w in [System.Windows.Automation.AutomationElement]::RootElement.FindAll('Children', $byId)) { $w.FindFirst('Descendants', $byClose) } }
$close = Find-Close | Select-Object -First 1
if (-not $close) { throw '닫기 버튼을 찾지 못함' }
$close.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
Start-Sleep 2
if ($p.HasExited) { throw '닫기를 누르자 앱이 종료됨' }
if (Find-Close) { throw '닫기를 눌러도 메모 창이 남음' }
Shot '6-closed'
Stop-Process -Id $p.Id; Start-Sleep 1

# 시계 옆 숨김 목록을 펼친 모습
$p = Start-Dog
$root = [System.Windows.Automation.AutomationElement]::RootElement
$bar = $root.FindFirst('Children', (New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::ClassNameProperty), 'Shell_TrayWnd'))
$isButton = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::ControlTypeProperty), ([System.Windows.Automation.ControlType]::Button)
foreach ($b in $bar.FindAll('Descendants', $isButton)) {
    Write-Host "작업표시줄 버튼: $($b.Current.Name)"
    if ($b.Current.Name -like '*Hidden Icons*') {
        $pattern = $null
        if ($b.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pattern)) { $pattern.Invoke() }
        elseif ($b.TryGetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern, [ref]$pattern)) { $pattern.Toggle() }
        elseif ($b.TryGetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$pattern)) { $pattern.Expand() }
        Start-Sleep 2
    }
}
Shot '4-tray'
Stop-Process -Id $p.Id

# 다른 화면에 가려 앱이 찍히지 않은 경우 실패 처리
if ((Get-FileHash "$Out\1-dog-1.png").Hash -eq (Get-FileHash "$Out\2-memo.png").Hash) { throw '앱이 다른 화면에 가려짐' }

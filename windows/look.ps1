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
1..4 | ForEach-Object { Shot "1-dog-$_"; Start-Sleep 3 }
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
Stop-Process -Id $p.Id

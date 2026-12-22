# 실제 윈도우에서 마우스와 키보드로 모든 기능을 눌러 보는 검사. 하나가 실패해도 끝까지 진행하고 마지막에 실패 처리
param([string]$Exe, [string]$Out, [switch]$Soak)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public class Win { public IntPtr Handle; public int X, Y, W, H, Style; public bool Visible; public string Class; }
public static class U {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    delegate bool Each(IntPtr window, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(Each each, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window, out RECT rect);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr window, int index);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr window, StringBuilder name, int size);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT point);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int x, int y, int data, IntPtr extra);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetGuiResources(IntPtr process, uint kind);
    [StructLayout(LayoutKind.Sequential)] struct ICON { public int Size; public IntPtr Window; public uint Id; public Guid Guid; }
    [DllImport("shell32.dll")] static extern int Shell_NotifyIconGetRect(ref ICON icon, out RECT rect);
    /// 시계 옆 아이콘의 가운데 좌표
    public static int[] TrayAt(int target) {
        foreach (var w in Windows(target)) for (uint id = 1; id <= 5; id++) {
            var icon = new ICON { Size = Marshal.SizeOf(typeof(ICON)), Window = w.Handle, Id = id }; RECT r;
            if (Shell_NotifyIconGetRect(ref icon, out r) == 0 && r.R > r.L) return new[] { (r.L + r.R) / 2, (r.T + r.B) / 2 };
        }
        return null;
    }
    public static int PidAt(int x, int y) {
        uint pid; GetWindowThreadProcessId(WindowFromPoint(new POINT { X = x, Y = y }), out pid); return (int)pid;
    }
    public static Win[] Windows(int target) {
        var found = new List<Win>();
        EnumWindows((window, data) => {
            uint pid; GetWindowThreadProcessId(window, out pid);
            if (pid != target) return true;
            RECT r; GetWindowRect(window, out r);
            var name = new StringBuilder(200); GetClassName(window, name, 200);
            found.Add(new Win { Handle = window, X = r.L, Y = r.T, W = r.R - r.L, H = r.B - r.T, Visible = IsWindowVisible(window),
                Style = GetWindowLong(window, -20), Class = name.ToString() });
            return true;
        }, IntPtr.Zero);
        return found.ToArray();
    }
}
'@
New-Item -ItemType Directory -Force $Out | Out-Null
$env:DOG_MEMO_DIR = Join-Path $env:RUNNER_TEMP 'dog'
$memoDir = Join-Path $env:DOG_MEMO_DIR 'memos'
New-Item -ItemType Directory -Force $memoDir | Out-Null
Set-Content -Encoding utf8 "$memoDir\a.txt" "장보기`n우유, 달걀, 식빵"
Set-Content -Encoding utf8 "$memoDir\b.txt" "주말에 볼 영화`n추천 목록 정리"
$appKey = 'HKCU:\Software\DogMemo'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$script:p = $null
$script:failed = @()
$script:passed = 0

# ---- 도구 ----
function Shot($name) {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $canvas = [System.Drawing.Graphics]::FromImage($bmp)
    $canvas.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $bmp.Save((Join-Path $Out "$name.png"))
    $canvas.Dispose(); $bmp.Dispose()
}
function Until([scriptblock]$condition, [double]$seconds = 4) {
    $untilClock = [System.Diagnostics.Stopwatch]::StartNew()
    do {
        if (& $condition) { return $true }
        Start-Sleep -Milliseconds 100
    } while ($untilClock.Elapsed.TotalSeconds -lt $seconds)
    return $false
}
function Need($value, [string]$message) { if (-not $value) { throw $message } }
function Start-Dog([string[]]$Options) {
    if ($Options) { $script:p = Start-Process $Exe -ArgumentList $Options -PassThru } else { $script:p = Start-Process $Exe -PassThru }
    Need (Until { Get-DogWin } 15) '강아지 창이 나타나지 않음'
    Start-Sleep 2
}
function Stop-Dog { if ($script:p -and -not $script:p.HasExited) { Stop-Process -Id $script:p.Id -Force; $script:p.WaitForExit(5000) | Out-Null } }
function Get-Wins { [U]::Windows($script:p.Id) | Where-Object { $_.Visible } }
function Get-DogWin { Get-Wins | Where-Object { $_.W -in 64, 80, 104 -and $_.H -eq [int]($_.W * 0.875) } | Select-Object -First 1 }
function Get-Stage { Get-Wins | Where-Object { $_.W -gt 900 -and $_.H -lt 100 } | Select-Object -First 1 }
function Get-MemoWin { Get-Wins | Where-Object { $_.H -ge 250 -and $_.W -ge 230 -and $_.W -lt 900 } | Select-Object -First 1 }
function Get-ErrorBox { Get-Wins | Where-Object { $_.Class -eq '#32770' } | Select-Object -First 1 }
function Mouse([uint32]$flags) { [U]::mouse_event($flags, 0, 0, 0, [IntPtr]::Zero) }
function Click-At([int]$x, [int]$y, [switch]$Right) {
    [U]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -Milliseconds 120
    if ($Right) { Mouse 8; Start-Sleep -Milliseconds 40; Mouse 16 } else { Mouse 2; Start-Sleep -Milliseconds 40; Mouse 4 }
    Start-Sleep -Milliseconds 350
}
function Drag([int]$x, [int]$y, [int]$dx, [int]$dy, [switch]$Hold) {
    [U]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -Milliseconds 150
    Mouse 2; Start-Sleep -Milliseconds 80
    foreach ($i in 1..20) { [U]::SetCursorPos($x + $dx * $i / 20, $y + $dy * $i / 20) | Out-Null; Start-Sleep -Milliseconds 20 }
    Start-Sleep -Milliseconds 150
    if (-not $Hold) { Mouse 4; Start-Sleep -Milliseconds 300 }
}
function Fur([int]$x, [int]$y, [int]$w, [int]$h) {
    # 강아지 털색 픽셀 수
    $bmp = New-Object System.Drawing.Bitmap $w, $h; $canvas = [System.Drawing.Graphics]::FromImage($bmp)
    $canvas.CopyFromScreen($x, $y, 0, 0, $bmp.Size); $count = 0
    foreach ($i in 0..($w - 1)) { foreach ($j in 0..($h - 1)) { $c = $bmp.GetPixel($i, $j); if ($c.R - $c.B -gt 40) { $count++ } } }
    $canvas.Dispose(); $bmp.Dispose(); $count
}
function Click-Dog([switch]$Right) {
    $dogWin = Get-DogWin; Need $dogWin '강아지 창이 없음'
    Click-At ($dogWin.X + $dogWin.W / 2) ($dogWin.Y + $dogWin.H * 0.6) -Right:$Right
}
$automation = [System.Windows.Automation.AutomationElement]
function Find-Item([string]$name, $type) {
    $byPid = New-Object System.Windows.Automation.PropertyCondition ($automation::ProcessIdProperty), $script:p.Id
    $query = New-Object System.Windows.Automation.PropertyCondition ($automation::NameProperty), $name
    if ($type) {
        $byType = New-Object System.Windows.Automation.PropertyCondition ($automation::ControlTypeProperty), $type
        $query = if ($name) { New-Object System.Windows.Automation.AndCondition $query, $byType } else { $byType }
    }
    foreach ($window in $automation::RootElement.FindAll('Children', $byPid)) {
        $item = $window.FindFirst('Descendants', $query)
        if ($item) { return $item }
    }
}
function Click-Item([string]$name, $type) {
    Need (Until { Find-Item $name $type }) "'$name' 을 찾지 못함"
    $rect = (Find-Item $name $type).Current.BoundingRectangle
    Click-At ($rect.X + $rect.Width / 2) ($rect.Y + $rect.Height / 2)
}
$edit = [System.Windows.Automation.ControlType]::Edit
$button = [System.Windows.Automation.ControlType]::Button
function Keys([string]$keys) { [System.Windows.Forms.SendKeys]::SendWait($keys); Start-Sleep -Milliseconds 300 }
function Paste([string]$text) { [System.Windows.Forms.Clipboard]::SetText($text); Keys '^v' }
function Close-Memo { if (Get-MemoWin) { Click-Item '닫기' $button; Need (Until { -not (Get-MemoWin) }) '메모 창이 닫히지 않음' } }
function Open-Memo { Close-Memo; Click-Dog; Need (Until { Get-MemoWin }) '강아지를 눌러도 메모 창이 열리지 않음' }
function Open-Menu { Click-Dog -Right; Need (Until { Find-Item '종료' }) '강아지를 오른쪽 클릭해도 메뉴가 열리지 않음' }
function Menu([string[]]$path) { Open-Menu; foreach ($step in $path) { Click-Item $step; Start-Sleep -Milliseconds 300 } }
function Setting([string]$name) { (Get-ItemProperty $appKey -ErrorAction SilentlyContinue).$name }
function Has-File([string]$text) {
    [bool](Get-ChildItem $memoDir -Filter *.txt | Where-Object { [IO.File]::ReadAllText($_.FullName).Contains($text) })
}
function Check([string]$name, [scriptblock]$body) {
    $why = ''
    try { $result = & $body | Select-Object -Last 1; if (-not $result) { $why = '기대와 다름' } }
    catch { $why = "$($_.Exception.Message) (줄 $($_.InvocationInfo.ScriptLineNumber))" }
    if (-not $why -and $script:p.HasExited -and $name -notlike '*종료*') { $why = '앱이 종료됨' }
    if (-not $why -and -not $script:p.HasExited -and (Get-ErrorBox)) { $why = '오류 창이 나타남' }
    if (-not $why) { $script:passed++; Write-Host "PASS $name"; return }
    $script:failed += $name
    Write-Host "FAIL $name : $why"
    Shot ('fail-{0:00}' -f $script:failed.Count)
    # 다음 검사에 영향이 없도록 새로 시작
    Mouse 4
    Stop-Dog; Start-Dog
}
function Done {
    Stop-Dog
    Write-Host "결과: 통과 $($script:passed), 실패 $($script:failed.Count)"
    if ($script:failed) { throw "실패: $($script:failed -join ', ')" }
}

# 앱 화면을 가리는 다른 창 최소화
(New-Object -ComObject Shell.Application).MinimizeAll()
Start-Sleep 2
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea

# ---- 오래 켜 두기: 메뉴와 메모 창을 되풀이해 열고 닫으며 자원이 늘어나는지 확인 ----
if ($Soak) {
    Start-Dog
    function Usage { $script:p.Refresh(); [pscustomobject]@{ MB = [int]($script:p.PrivateMemorySize64 / 1MB); Handles = $script:p.HandleCount
        Gdi = [U]::GetGuiResources($script:p.Handle, 0); User = [U]::GetGuiResources($script:p.Handle, 1) } }
    # 메모리는 정리되기 전까지 오르내리므로 5초마다 재서 앞 구간과 뒤 구간의 최저값을 비교
    $clock = [System.Diagnostics.Stopwatch]::StartNew(); $first = $null; $round = 0; $next = 0; $early = @(); $late = @()
    while ($clock.Elapsed.TotalSeconds -lt 250) {
        Open-Memo; Close-Memo
        Menu @(@('웃음', '슬픔', '째림')[$round++ % 3])
        Need (-not $script:p.HasExited) '앱이 종료됨'
        $at = $clock.Elapsed.TotalSeconds
        if ($at -ge $next) {
            $now = Usage; $next += 5; Write-Host ("{0:N0}초 {1}회 {2}" -f $at, $round, $now)
            if ($at -gt 30) { if (-not $first) { $first = $now }; if ($at -lt 140) { $early += $now.MB } else { $late += $now.MB } }
        }
    }
    Start-Sleep 5; $last = Usage
    $low = ($early | Measure-Object -Minimum).Minimum; $lowLate = ($late | Measure-Object -Minimum).Minimum
    Write-Host "처음 $first"; Write-Host "마지막 $last"; Write-Host "메모리 최저값: 앞 구간 ${low}MB, 뒤 구간 ${lowLate}MB"
    Check '오래 켜 두어도 메모리가 늘지 않음' { $lowLate - $low -lt 25 }
    Check '오래 켜 두어도 핸들이 늘지 않음' { $last.Handles - $first.Handles -lt 150 -and $last.Gdi - $first.Gdi -lt 50 -and $last.User - $first.User -lt 50 }
    Done
    return
}

# ---- 실행과 움직임 ----
Start-Dog
Shot '1-dog'
Check '켜면 강아지가 나타남' { (Get-DogWin) -and (Get-Stage) }
Check '작업표시줄 바로 위에 섬' { $w = Get-DogWin; $w.Y + $w.H -eq $screen.Bottom }
Check '그리는 창이 화면 끝까지 덮음' {
    $s = Get-Stage; Need ($s.X -le 0 -and $s.X + $s.W -ge $screen.Right) "그리는 창 $($s.X) ~ $($s.X + $s.W), 화면 $($screen.Right)"; $true
}
Check '강아지 옆 빈 곳은 클릭이 통과함' {
    $w = Get-DogWin; $x = if ($w.X -gt 400) { 100 } else { 900 }
    [U]::PidAt($x, $w.Y + 30) -ne $script:p.Id -and [U]::PidAt($w.X + 40, $w.Y + 40) -eq $script:p.Id
}
Check '걷는 동안 화면 안에 있고 튀지 않음' {
    New-Item -ItemType Directory -Force "$Out\frames" | Out-Null
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $script:p.Refresh(); $cpu = $script:p.TotalProcessorTime.TotalSeconds
    $clock = [System.Diagnostics.Stopwatch]::StartNew(); $seen = @(); $stages = @(); $moved = 0; $longest = 0; $before = 0
    while ($clock.Elapsed.TotalSeconds -lt 40) {
        $bmp = New-Object System.Drawing.Bitmap $b.Width, 160
        $canvas = [System.Drawing.Graphics]::FromImage($bmp)
        $canvas.CopyFromScreen(0, $b.Height - 160, 0, 0, $bmp.Size)
        $bmp.Save("$Out\frames\$($clock.ElapsedMilliseconds.ToString('00000')).jpg", [System.Drawing.Imaging.ImageFormat]::Jpeg)
        $canvas.Dispose(); $bmp.Dispose()
        $w = Get-DogWin; $s = Get-Stage; $now = $clock.Elapsed.TotalSeconds
        Need ($w.X -ge 0 -and $w.X + $w.W -le $screen.Right -and $w.Y + $w.H -eq $screen.Bottom) "화면 밖: $($w.X), $($w.Y)"
        if ($seen) { $step = [Math]::Abs($w.X - $seen[-1]); $moved += $step; Need ($step -le 3 + 40 * ($now - $before)) "한 번에 $step 픽셀 이동" }
        $seen += $w.X; $before = $now; $stages += "$($s.X),$($s.Y),$($s.W)"
        Start-Sleep -Milliseconds 40
    }
    $script:p.Refresh(); $used = 100 * ($script:p.TotalProcessorTime.TotalSeconds - $cpu) / $clock.Elapsed.TotalSeconds
    Write-Host ('강아지 CPU {0:N1}%, 메모리 {1:N0}MB, 이동 {2}px' -f $used, ($script:p.PrivateMemorySize64 / 1MB), $moved)
    Need (@($stages | Select-Object -Unique).Count -eq 1) '그리는 창이 움직임'
    Need ($used -lt 25) "CPU $used%"
    $moved -gt 20
}
Check '인터넷 연결이 없음' {
    -not (Get-NetTCPConnection -OwningProcess $script:p.Id -ErrorAction SilentlyContinue) -and -not (Get-NetUDPEndpoint -OwningProcess $script:p.Id -ErrorAction SilentlyContinue)
}
Check '두 번 켜도 하나만 실행' {
    $second = Start-Process $Exe -PassThru
    (Until { $second.HasExited } 8) -and @(Get-Process DogMemo).Count -eq 1
}
Check 'Alt+F4 에도 강아지가 남음' {
    foreach ($w in @((Get-DogWin), (Get-Stage))) { [U]::PostMessage($w.Handle, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
    Start-Sleep 1; (Get-DogWin) -and (Get-Stage)
}

# ---- 메모 ----
Check '강아지를 누르면 메모 창이 열리고 다시 누르면 닫힘' {
    Open-Memo; Shot '2-memo'
    Need ((Find-Item '장보기') -and (Find-Item '주말에 볼 영화')) '저장된 메모가 목록에 없음'
    Click-Dog; Until { -not (Get-MemoWin) }
}
Check '메모 창이 화면 안에 열림' {
    Open-Memo; $m = Get-MemoWin
    $m.X -ge 0 -and $m.Y -ge 0 -and $m.X + $m.W -le $screen.Right -and $m.Y + $m.H -le $screen.Bottom
}
Check '메모가 열려 있으면 강아지가 걷지 않음' {
    Start-Sleep 1; $x = (Get-DogWin).X; Start-Sleep 8; (Get-DogWin).X -eq $x
}
Check '새 메모를 누르고 바로 입력하면 저장됨' {
    Open-Memo; Click-Item '+ 새 메모' $button; Start-Sleep -Milliseconds 500
    Keys 'typed memo{ENTER}second line'; Shot '3-editor'
    Until { (Has-File 'typed memo') -and (Has-File 'second line') }
}
Check '한글 붙여넣기 저장' { Keys '{ENTER}'; Paste '한글 메모 확인'; Until { Has-File '한글 메모 확인' } }
Check '실행 취소' { Paste 'undo-me'; Need (Until { Has-File 'undo-me' }) '입력이 저장되지 않음'; Keys '^z'; Until { -not (Has-File 'undo-me') } }
Check 'Esc 로 목록에 돌아가고 다시 Esc 로 닫힘' {
    Keys '{ESC}'; Need (Until { Find-Item '메모 검색' $edit }) '목록이 나오지 않음'
    Need (Find-Item 'typed memo') '새 메모가 목록에 없음'
    Keys '{ESC}'; Until { -not (Get-MemoWin) }
}
Check '목록에서 메모를 눌러 열고 목록 버튼으로 돌아감' {
    Open-Memo; Click-Item '장보기'
    Need (Until { Find-Item '< 목록' $button }) '메모가 열리지 않음'
    $text = (Find-Item '' $edit).GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value
    Need ($text -like '*달걀*') "내용이 다름: $text"
    Click-Item '< 목록' $button; Until { Find-Item '메모 검색' $edit }
}
Check '메모 쓰는 화면에서 X 로 닫아도 저장됨' {
    Open-Memo; Click-Item '장보기'; Start-Sleep -Milliseconds 500
    Paste ' 닫기직전'; Click-Item '닫기' $button
    Need (Until { -not (Get-MemoWin) }) '메모 창이 닫히지 않음'; Shot '4-closed'
    (Has-File '닫기직전') -and (Get-DogWin)
}
Check '목록 화면에서 X 로 닫힘' { Open-Memo; Close-Memo; -not (Get-MemoWin) -and (Get-DogWin) }
Check '검색' {
    Open-Memo; Keys '^f'; Paste '달걀'
    Need (Until { (Find-Item '장보기') -and -not (Find-Item '주말에 볼 영화') }) '검색 결과가 다름'
    Keys '^a'; Paste '없는말없는말'; Need (Until { Find-Item '찾는 메모가 없습니다' }) '없음 안내가 없음'
    Keys '{ESC}'; Until { (Find-Item '장보기') -and (Find-Item '주말에 볼 영화') }
}
Check 'Ctrl+N 새 메모, 빈 메모는 저장하지 않음' {
    $before = @(Get-ChildItem $memoDir).Count
    Open-Memo; Click-Item '메모 검색' $edit; Keys '^n'; Need (Until { Find-Item '< 목록' $button }) '새 메모가 열리지 않음'
    Keys '   '; Start-Sleep 1; Keys '{ESC}'; Need (Until { Find-Item '메모 검색' $edit }) '목록이 나오지 않음'
    @(Get-ChildItem $memoDir).Count -eq $before -and -not (Find-Item '새 메모')
}
Check '메모 쓰는 화면에서 삭제하고 되돌리기' {
    Open-Memo; Click-Item 'typed memo'; Need (Until { Find-Item '< 목록' $button }) '메모가 열리지 않음'
    Click-Item '삭제' $button; Need (Until { -not (Has-File 'typed memo') }) '파일이 지워지지 않음'
    Click-Item '되돌리기' $button; Until { (Has-File 'typed memo') -and (Find-Item 'typed memo') }
}
Check '목록에서 삭제' {
    Open-Memo; $row = (Find-Item 'typed memo' $button).Current.BoundingRectangle; $m = Get-MemoWin
    $y = $row.Y + $row.Height / 2
    # 행 위에 마우스를 올리면 오른쪽에 나타나는 삭제 버튼 중 같은 줄의 것
    $byName = New-Object System.Windows.Automation.PropertyCondition ($automation::NameProperty), '삭제'
    $all = $automation::FromHandle($m.Handle).FindAll('Descendants', $byName) | ForEach-Object { $_.Current.BoundingRectangle }
    $delete = $all | Where-Object { $_.Y -le $y -and $_.Y + $_.Height -ge $y } | Select-Object -First 1
    Need $delete '같은 줄의 삭제 버튼이 없음'
    [U]::SetCursorPos($row.X + 30, $y) | Out-Null; Start-Sleep -Milliseconds 300; Shot '4-delete'
    Click-At ($delete.X + $delete.Width / 2) $y
    Until { -not (Has-File 'typed memo') }
}
Check '메모 창 옮기기' {
    Open-Memo; $m = Get-MemoWin; Drag ($m.X + 110) ($m.Y + 24) 60 -80; $n = Get-MemoWin
    [Math]::Abs($n.X - $m.X - 60) -le 8 -and [Math]::Abs($n.Y - $m.Y + 80) -le 8
}
Check '메모 창 크기 바꾸기' {
    $m = Get-MemoWin; Drag ($m.X + $m.W - 7) ($m.Y + $m.H - 7) -40 -60; $n = Get-MemoWin
    $n.W -lt $m.W - 20 -and $n.H -lt $m.H - 30
}
Check '다른 프로그램이 파일을 잡고 있으면 알리고, 풀리면 저장' {
    Open-Memo; Click-Item '주말에 볼 영화'; Need (Until { Find-Item '< 목록' $button }) '메모가 열리지 않음'
    $lock = [IO.File]::Open("$memoDir\b.txt", 'Open', 'ReadWrite', 'None')
    try { Paste ' 잠김중'; Need (Until { Find-Item '메모를 저장하지 못했습니다' }) '안내가 없음'; Shot '5-locked' } finally { $lock.Dispose() }
    Paste ' 풀림'; Need (Until { (Has-File '잠김중') -and (Has-File '풀림') }) '풀린 뒤에도 저장되지 않음'
    Until { -not (Find-Item '메모를 저장하지 못했습니다') }
}
Check '긴 메모 저장' {
    Open-Memo; Click-Item '+ 새 메모' $button; Start-Sleep -Milliseconds 500
    Paste ("긴메모`r`n" + ('가나다라마바사 ' * 5000) + '끝표시'); Until { Has-File '끝표시' } 8
}
Check '메모 창 Alt+F4 는 창만 닫음' { Open-Memo; Click-Item '메모 검색' $edit; Keys '%{F4}'; (Until { -not (Get-MemoWin) }) -and (Get-DogWin) }

# ---- 강아지 끌기와 설정 ----
Check '강아지를 끌어 올렸다 놓으면 바닥으로 내려옴' {
    Close-Memo; $w = Get-DogWin; $dx = if ($w.X -gt 500) { -200 } else { 200 }
    Drag ($w.X + 40) ($w.Y + 42) $dx -300 -Hold; Shot '6-held'
    $h = Get-DogWin; $s = Get-Stage
    Need ([Math]::Abs($h.Y - $w.Y + 300) -le 8 -and $s.Y -eq $h.Y) "들린 위치가 다름: 클릭 창 $($h.Y), 그림 $($s.Y)"
    Mouse 4; Need (Until { $n = Get-DogWin; $n.Y + $n.H -eq $screen.Bottom }) '바닥에 내려오지 않음'
    -not (Get-MemoWin)
}
Check '설정 아이콘으로 메뉴 열기' {
    Open-Memo; Click-Item '설정' $button; Need (Until { Find-Item '종료' }) '메뉴가 열리지 않음'; Shot '7-settings'
    Keys '{ESC}'; Until { -not (Find-Item '종료') }
}
foreach ($face in @(@('슬픔', 1), @('째림', 2), @('웃음', 0))) {
    Check "표정 $($face[0])" {
        Close-Memo; Menu $face[0]; Need (Until { (Setting 'Face') -eq $face[1] }) '저장되지 않음'
        Need (Until { -not (Find-Item '종료') }) '메뉴가 닫히지 않음'
        Start-Sleep 2; Shot "8-face-$($face[1])"; $true
    }
}
foreach ($size in @(@('작게', 64), @('크게', 104), @('보통', 80))) {
    Check "크기 $($size[0])" {
        Menu '크기', $size[0]
        Need (Until { (Get-DogWin).W -eq $size[1] -and (Setting 'Width') -eq $size[1] }) '크기가 바뀌지 않음'
        Start-Sleep 1; Shot "9-size-$($size[1])"
        $w = Get-DogWin; $s = Get-Stage; $w.Y + $w.H -eq $screen.Bottom -and $s.H -eq $w.H -and $s.Y -eq $w.Y
    }
}
Check '가만히 있기를 켜면 놓은 자리에 머묾' {
    Menu '가만히 있기'; Need (Until { (Setting 'StayStill') -eq 1 }) '저장되지 않음'
    $w = Get-DogWin; $dx = if ($w.X -gt 500) { -150 } else { 150 }
    Drag ($w.X + 40) ($w.Y + 42) $dx -250; $a = Get-DogWin; Start-Sleep 12; $b = Get-DogWin
    Need ($a.X -eq $b.X -and $a.Y -eq $b.Y -and $a.Y -lt $w.Y - 200) "움직임: $($a.X),$($a.Y) -> $($b.X),$($b.Y)"
    $script:kept = $b; $true
}
Check '화면 양쪽 끝에서도 강아지가 잘리지 않음' {
    foreach ($x in @(($screen.Right - 80), 0)) {
        $w = Get-DogWin; Drag ($w.X + 40) ($w.Y + 42) ($x - $w.X) 0; Start-Sleep 1; $w = Get-DogWin
        Need ([Math]::Abs($w.X - $x) -le 2) "끝으로 옮기지 못함: $($w.X)"
        [U]::SetCursorPos(500, 100) | Out-Null; Shot "9-edge-$x"
        $a = Fur $w.X $w.Y 40 70; $b = Fur ($w.X + 40) $w.Y 40 70; Write-Host "위치 $x 털색 픽셀 왼쪽 $a, 오른쪽 $b"
        Need ($a -gt 150 -and $b -gt 150) "잘림: 왼쪽 $a, 오른쪽 $b"
    }
    $script:kept = Get-DogWin; $true
}
Check '메뉴의 새 메모' { Menu '새 메모'; Need (Until { Find-Item '< 목록' $button }) '새 메모가 열리지 않음'; Keys '{ESC}'; Close-Memo; $true }
Check '자동 실행 켜기' {
    Menu '윈도우 시작할 때 자동 실행'
    Until { (Get-ItemProperty $runKey -ErrorAction SilentlyContinue).DogMemo -eq "`"$((Resolve-Path $Exe).Path)`"" }
}
Check '종료하면 완전히 꺼짐' { Menu '종료'; Until { $script:p.HasExited -and -not (Get-Process DogMemo -ErrorAction SilentlyContinue) } 8 }
Check '자동 실행 명령으로 켜지고 위치, 크기, 메모가 그대로' {
    $command = (Get-ItemProperty $runKey).DogMemo
    $script:p = Start-Process $command.Trim('"') -PassThru
    Need (Until { Get-DogWin } 15) '켜지지 않음'; Start-Sleep 2; $w = Get-DogWin
    Need ([Math]::Abs($w.X - $script:kept.X) -le 1 -and [Math]::Abs($w.Y - $script:kept.Y) -le 1) "위치가 다름: $($w.X),$($w.Y)"
    Open-Memo; (Find-Item '장보기') -and (Find-Item '긴메모')
}
Check '자동 실행 끄기' { Close-Memo; Menu '윈도우 시작할 때 자동 실행'; Until { $null -eq (Get-ItemProperty $runKey -ErrorAction SilentlyContinue).DogMemo } }
Check '가만히 있기를 끄면 바닥으로 돌아옴' {
    Menu '가만히 있기'; Need (Until { (Setting 'StayStill') -eq 0 }) '저장되지 않음'
    Until { $w = Get-DogWin; $w.Y + $w.H -eq $screen.Bottom }
}

# ---- 시계 옆 아이콘 ----
Get-ChildItem 'HKCU:\Control Panel\NotifyIconSettings' -ErrorAction SilentlyContinue |
    Where-Object { $_.GetValue('ExecutablePath') -like '*DogMemo.exe' } | ForEach-Object { Set-ItemProperty $_.PSPath IsPromoted 1 -Type DWord }
Stop-Dog; Start-Dog
function Find-Tray {
    $byButton = New-Object System.Windows.Automation.PropertyCondition ($automation::ControlTypeProperty), $button
    foreach ($class in 'Shell_TrayWnd', 'NotifyIconOverflowWindow', 'TopLevelWindowForOverflowXamlIsland') {
        $bar = $automation::RootElement.FindFirst('Children', (New-Object System.Windows.Automation.PropertyCondition ($automation::ClassNameProperty), $class))
        if ($bar) { foreach ($item in $bar.FindAll('Descendants', $byButton)) { if ($item.Current.Name.Trim() -eq '메모' -and $item.Current.BoundingRectangle.Width -gt 0) { return $item } } }
    }
}
function Find-TrayPicture {
    # 작업표시줄 오른쪽 300픽셀에서 강아지 털색이 가장 많이 모인 16픽셀 폭의 가운데
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $left = $b.Width - 300; $tall = $b.Height - $screen.Bottom
    $bmp = New-Object System.Drawing.Bitmap 300, $tall; $canvas = [System.Drawing.Graphics]::FromImage($bmp)
    $canvas.CopyFromScreen($left, $screen.Bottom, 0, 0, $bmp.Size); $columns = @()
    foreach ($i in 0..299) { $n = 0; foreach ($j in 0..($tall - 1)) { $c = $bmp.GetPixel($i, $j); if ($c.R - $c.B -gt 40) { $n++ } }; $columns += $n }
    $canvas.Dispose(); $bmp.Dispose(); $best = 0; $at = 0
    foreach ($i in 0..284) { $sum = ($columns[$i..($i + 15)] | Measure-Object -Sum).Sum; if ($sum -gt $best) { $best = $sum; $at = $i } }
    if ($best -gt 90) { return @(($left + $at + 8), ($screen.Bottom + [int]($tall / 2))) }
}
function Find-TrayPoint {
    # 윈도우가 위치를 알려 주지 않을 때가 있어 10초 동안 다시 확인한 뒤 화면에서 찾기
    $script:trayAt = $null
    Until {
        $item = Find-Tray
        if ($item) { $r = $item.Current.BoundingRectangle; $script:trayAt = @(($r.X + $r.Width / 2), ($r.Y + $r.Height / 2)); $script:trayHow = '이름' }
        else { $script:trayAt = [U]::TrayAt($script:p.Id); $script:trayHow = '윈도우 조회' }
        $script:trayAt
    } 10 | Out-Null
    if (-not $script:trayAt) { $script:trayAt = Find-TrayPicture; $script:trayHow = '화면' }
    $script:trayAt
}
Check '시계 옆 아이콘으로 메모 열기와 설정' {
    $at = Find-TrayPoint; Need $at '시계 옆 아이콘을 찾지 못함'; $x, $y = $at
    Write-Host "시계 옆 아이콘 위치 $x, $y ($($script:trayHow))"; Shot '10-tray'
    Click-At $x $y; Need (Until { Get-MemoWin }) '왼쪽 클릭으로 열리지 않음'
    Click-At $x $y; Need (Until { -not (Get-MemoWin) }) '다시 눌러도 닫히지 않음'
    Click-At $x $y -Right; Need (Until { Find-Item '종료' }) '오른쪽 클릭으로 메뉴가 열리지 않음'
    Keys '{ESC}'; $true
}

# ---- 특수한 상황 ----
Check '읽을 수 없는 메모가 있어도 켜짐' {
    Stop-Dog; $lock = [IO.File]::Open("$memoDir\a.txt", 'Open', 'ReadWrite', 'None')
    try { Start-Dog; Open-Memo; $ok = [bool](Find-Item '주말에 볼 영화') } finally { $lock.Dispose() }
    $ok -and (Has-File '장보기')
}
Check '메모 300개' {
    Stop-Dog; foreach ($i in 1..300) { Set-Content -Encoding utf8 "$memoDir\many$i.txt" "많은메모 $i`n내용 $i" }
    Start-Dog; $clock = [System.Diagnostics.Stopwatch]::StartNew(); Open-Memo
    Need (Until { Find-Item '메모 검색' $edit } 8) '목록이 나오지 않음'; Write-Host "여는 데 $($clock.ElapsedMilliseconds)ms"
    Keys '^f'; Paste '많은메모 287'; Until { Find-Item '많은메모 287' } 8
}
Check '강제로 꺼도 쓰던 메모가 남음' {
    Open-Memo; Click-Item '+ 새 메모' $button; Start-Sleep -Milliseconds 500; Paste '강제종료확인'; Start-Sleep 1
    Stop-Dog; $kept = Has-File '강제종료확인'; Start-Dog; $kept
}
Check '저장된 메모가 없는 첫 실행' {
    Stop-Dog; $old = $env:DOG_MEMO_DIR; $env:DOG_MEMO_DIR = Join-Path $env:RUNNER_TEMP 'dog-empty'
    Remove-Item $appKey -Recurse -Force
    try { Start-Dog; Open-Memo; Shot '11-first'; [bool](Find-Item '아직 메모가 없습니다') } finally { $env:DOG_MEMO_DIR = $old }
}
if (Get-Command Set-DisplayResolution -ErrorAction SilentlyContinue) {
    foreach ($size in @(@(1280, 1024), @(1024, 768))) {
        Check "화면 해상도를 $($size[0])x$($size[1]) 로 바꿔도 바닥에 서고 화면 끝까지 덮음" {
            Close-Memo; Set-DisplayResolution -Width $size[0] -Height $size[1] -Force; Start-Sleep 4
            $now = [System.Windows.Forms.Screen]::PrimaryScreen; Shot "12-resolution-$($size[0])"
            Need ($now.Bounds.Width -eq $size[0]) "해상도가 바뀌지 않음: $($now.Bounds.Width)"
            $w = Get-DogWin; $s = Get-Stage
            Need ($w.Y + $w.H -eq $now.WorkingArea.Bottom) "바닥 $($now.WorkingArea.Bottom), 강아지 $($w.Y + $w.H)"
            Need ($s.X -le 0 -and $s.X + $s.W -ge $now.Bounds.Width) "그리는 창 $($s.X) ~ $($s.X + $s.W), 화면 $($now.Bounds.Width)"
            Need ((Fur $w.X $w.Y 80 70) -gt 500) '강아지가 보이지 않음'
            Click-Dog; $ok = Until { Get-MemoWin }; Close-Memo; $ok
        }
    }
}
Done

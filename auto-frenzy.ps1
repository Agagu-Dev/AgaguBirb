# Birb 自動狂熱：海鷗狂熱冷卻好就按一次。只觸發遊戲畫面上那顆按鈕，不改遊戲、不改存檔。
# 平常雙擊桌面的「自動狂熱開關」：沒在跑就開，在跑就關。遊戲關掉約 5 分鐘後也會自己停。
# 用法：auto-frenzy.ps1 -Toggle  切換開關
#       auto-frenzy.ps1 -Check   只看狀態，不按
#       auto-frenzy.ps1 -SyncIcon  把圖示對齊實際狀態（登入 Windows 時自動跑）
#       auto-frenzy.ps1          直接執行
param([switch]$Check, [switch]$Toggle, [switch]$SyncIcon)

$PidFile = Join-Path $PSScriptRoot 'auto-frenzy.pid'
# 桌面捷徑的圖示跟著開／關換
function Set-SwitchIcon($state) {
  $path = Join-Path ([Environment]::GetFolderPath('Desktop')) '自動狂熱開關.lnk'
  $icon = Join-Path $PSScriptRoot "frenzy-$state.ico"
  if (-not (Test-Path $path) -or -not (Test-Path $icon)) { return }
  $link = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
  $link.IconLocation = "$icon,0"
  $link.Save()
}
function Get-Running {
  if (-not (Test-Path $PidFile)) { return }
  $id = [int](Get-Content $PidFile -TotalCount 1)
  # 確認這個編號真的是本程式，避免關錯別的程式
  Get-CimInstance Win32_Process -Filter "ProcessId=$id" |
    Where-Object { $_.Name -eq 'powershell.exe' -and $_.CommandLine -like '*auto-frenzy.ps1*' -and $_.CommandLine -notlike '*-SyncIcon*' }
}
# 重開機後程式不會自己跑，但圖示會停在關機前的樣子，所以要對齊一次
if ($SyncIcon) {
  if (Get-Running) { Set-SwitchIcon 'on' }
  else { Remove-Item $PidFile -ErrorAction SilentlyContinue; Set-SwitchIcon 'off' }
  exit
}
if ($Toggle) {
  $running = Get-Running
  if ($running) {
    Stop-Process -Id $running.ProcessId -Force
    Remove-Item $PidFile
    Set-SwitchIcon 'off'
    $text = '自動狂熱：已關閉'
    $detail = '海鷗的狂熱不會再自動使用。'
  } else {
    Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    Set-SwitchIcon 'on'
    $text = '自動狂熱：已開啟'
    $detail = "冷卻好就會自動使用（約 40 分鐘一次）。`n不用時再雙擊一次關掉；關遊戲也會自己停。"
  }
  Add-Content -Path (Join-Path $PSScriptRoot 'auto-frenzy.log') -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $text" -Encoding UTF8
  [void](New-Object -ComObject WScript.Shell).Popup("$text`n$detail", 4, 'Birb 自動狂熱', 64)
  exit
}
if (-not $Check) {
  if (Get-Running) { Write-Output '已經在執行了'; exit }
  Set-Content -Path $PidFile -Value $PID
}
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Runtime.InteropServices;
public class BirbWin {
  [StructLayout(LayoutKind.Sequential)] struct LII { public uint size; public uint time; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII i);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool c);
  [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
  public static double IdleSeconds() {
    LII i = new LII(); i.size = (uint)Marshal.SizeOf(i); GetLastInputInfo(ref i);
    return unchecked((uint)Environment.TickCount - i.time) / 1000.0;
  }
  public static void Restore(IntPtr h) {
    if (h == IntPtr.Zero || GetForegroundWindow() == h) return;
    uint p, me = GetCurrentThreadId(), fg = GetWindowThreadProcessId(GetForegroundWindow(), out p);
    AttachThreadInput(me, fg, true); SetForegroundWindow(h); AttachThreadInput(me, fg, false);
  }
}
'@
$AE = [System.Windows.Automation.AutomationElement]
$Tree = [System.Windows.Automation.TreeScope]::Descendants
$Invoke = [System.Windows.Automation.InvokePattern]::Pattern
$Expand = [System.Windows.Automation.ExpandCollapsePattern]::Pattern
$LogFile = Join-Path $PSScriptRoot 'auto-frenzy.log'

function Write-Log($text) {
  $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $text"
  Write-Output $line
  Add-Content -Path $LogFile -Value $line -Encoding UTF8
}
function Get-GameRoot {
  if (-not (Get-Process birb -ErrorAction SilentlyContinue)) { return }
  # 不能用 MainWindowHandle：遊戲縮到最小時，它會指到另一個看不見的視窗
  $window = [BirbWin]::FindWindow('Tauri Window', 'Birb')
  if ($window -ne [IntPtr]::Zero) { $AE::FromHandle($window) }
}
function Find-ById($root, $id) {
  $root.FindFirst($Tree, (New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty, $id)))
}
# 觸發按鈕；遊戲會短暫搶到前景，所以馬上切回原本的視窗
function Invoke-Quietly($element, $pattern, $method) {
  $before = [BirbWin]::GetForegroundWindow()
  $element.GetCurrentPattern($pattern).$method()
  for ($i = 0; $i -lt 30; $i++) { [BirbWin]::Restore($before); Start-Sleep -Milliseconds 10 }
}
function Open-SeagullPanel($root) {
  $menu = Find-ById $root 'companions-menu-btn'
  if (-not $menu) { return }
  $buttons = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
  $pick = { $root.FindAll($Tree, $buttons) | Where-Object { $_.Current.Name -match '^2 ' } | Select-Object -First 1 }
  $gull = & $pick
  if (-not $gull) { Invoke-Quietly $menu $Expand 'Expand'; Start-Sleep -Milliseconds 600; $gull = & $pick }
  if ($gull) { Invoke-Quietly $gull $Invoke 'Invoke'; Start-Sleep -Milliseconds 700 }
}
# 回傳下次要等幾秒
function Step-Frenzy {
  $root = Get-GameRoot
  if (-not $root) { Write-Log 'WAIT 找不到遊戲視窗，5 分鐘後再看一次'; return 300 }
  if (-not $Check) {
    for ($i = 0; $i -lt 120 -and [BirbWin]::IdleSeconds() -lt 3; $i++) { Start-Sleep -Seconds 1 }
  }
  $opened = $false
  $button = Find-ById $root 'seagull-frenzy-btn'
  if (-not $button) { Open-SeagullPanel $root; $opened = $true; $button = Find-ById $root 'seagull-frenzy-btn' }
  if (-not $button) { Write-Log 'WAIT 打不開海鷗面板，1 分鐘後再試'; return 60 }
  $wait = 30
  if ($button.Current.IsEnabled -and -not $Check) {
    Invoke-Quietly $button $Invoke 'Invoke'
    Start-Sleep -Milliseconds 1200
    $button = Find-ById $root 'seagull-frenzy-btn'
    if ($button -and -not $button.Current.IsEnabled) { Write-Log "PRESSED 已開狂熱（$($button.Current.Name)）"; $wait = 60 }
    else { Write-Log 'RETRY 按了但沒有生效，30 秒後再試' }
  } elseif ($button.Current.Name -match '(?:(\d+)h\s*)?(?:(\d+)m\s*)?(\d+)s') {
    $wait = [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [int]$Matches[3] + 2
    Write-Log "COOLDOWN $($button.Current.Name)，預計 $((Get-Date).AddSeconds($wait).ToString('HH:mm:ss')) 再按"
  } else { Write-Log "STATE $($button.Current.Name)"; $wait = 300 }
  if ($opened) {
    $close = Find-ById $root 'seagull-menu-container-close-btn'
    if ($close) { Invoke-Quietly $close $Invoke 'Invoke' }
  }
  return $wait
}
# 等到指定時間；期間每分鐘看一次遊戲，連續 5 次都沒開就自動停止
function Wait-Next($seconds) {
  $until = (Get-Date).AddSeconds($seconds)
  while (($left = ($until - (Get-Date)).TotalSeconds) -gt 0) {
    Start-Sleep -Seconds ([Math]::Min(60, [Math]::Ceiling($left)))
    if (Get-Process birb -ErrorAction SilentlyContinue) { $script:gone = 0; continue }
    if (++$script:gone -ge 5) {
      Write-Log 'OFF 遊戲沒開，自動停止'
      Remove-Item $PidFile
      Set-SwitchIcon 'off'
      exit
    }
  }
}
do {
  try { $out = @(Step-Frenzy) } catch { $out = @("ERROR $($_.Exception.Message)", 60) }
  $out[0..($out.Count - 2)]
  if ($Check) { break }
  Wait-Next ([Math]::Max(5, [int]$out[-1]))
} while ($true)

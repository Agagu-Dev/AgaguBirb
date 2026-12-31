# Birb 海鷗換裝：在遊戲圖鑑找到指定的魚，替海鷗按「使用最佳裝備」。由 gull-dex.js 呼叫，也可以單獨執行。
# 只按搜尋、那條魚、普通／閃光分頁、路線和「使用最佳裝備」，不會按出售、使用、購買。不動滑鼠鍵盤，也不搶走目前視窗。
# 用法：gull-equip.ps1 -Fish 海鱔 [-Mode normal|shiny] [-Gull 1,2] [-Route 大橋]
#       加 -Show 只看機率和推薦裝備，不換
# 結束代碼：0 換好了、2 現在不能動、3 這條魚現在釣不到、1 失敗
param([Parameter(Mandatory)][string]$Fish, [ValidateSet('normal', 'shiny')][string]$Mode = 'normal',
  [string]$Gull = '1', [string]$Route = '大橋', [switch]$Show)

# 由 Node.js 呼叫時，不設定的話中文會變亂碼
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false
$BUTTON = 50000; $GROUP = 50026; $TEXT = 50020; $IMAGE = 50006

Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'birb-ui.cs')))
Add-Type @'
using System; using System.Runtime.InteropServices;
public class GullWin {
  [StructLayout(LayoutKind.Sequential)] struct LII { public uint size; public uint time; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII i);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
  public static double IdleSeconds() {
    LII i = new LII(); i.size = (uint)Marshal.SizeOf(i); GetLastInputInfo(ref i);
    return unchecked((uint)Environment.TickCount - i.time) / 1000.0;
  }
}
'@
function Stop-With($code, $text) { Write-Output $text; exit $code }

$window = [GullWin]::FindWindow('Tauri Window', 'Birb')
if ($window -eq [IntPtr]::Zero) { Stop-With 2 '遊戲沒開' }
if ([GullWin]::GetForegroundWindow() -eq $window -and [GullWin]::IdleSeconds() -lt 60) { Stop-With 2 '你正在玩，先不動，停手一分鐘後再換' }
$ui = New-Object BirbUi $window

function Rest($ms = 900) { Start-Sleep -Milliseconds $ms }
function Get-Panel { @($ui.All('fish-inventory-modal') | Where-Object { $_.Name }) }
function Close-All {
  foreach ($id in 'fish-close-btn', 'seagull-menu-container-close-btn') {
    $close = $ui.ById($id)
    if ($close) { $close.Invoke(); Rest 500 }
  }
}
# 有按下狀態的按鈕要用 Toggle，一般按鈕用 Invoke
function Press-Button($button) {
  if ($button.CanToggle) { if (-not $button.IsOn) { $button.Toggle() } } else { $button.Invoke() }
  Rest
}

# 海鷗不在指定路線就換過去；這條路線還沒解鎖就回傳 $false
function Set-Route($number) {
  $card = "seagull-card-$($number - 1)"
  $buttons = { @($ui.All($card) | Where-Object { $_.Type -eq $BUTTON }) }
  $current = @(& $buttons | Where-Object { $_.Name -match '^路線' })[0]
  if (-not $current) { return $false }
  $name = [regex]::Escape($Route)
  if ($current.Name -match "$name`$") { return $true }
  $current.Expand(); Rest 700
  $option = @(& $buttons | Where-Object { $_.Name -match "^$name( |`$)" })
  if ($option.Count -ne 1 -or -not $option[0].Enabled) { $current.Collapse(); return $false }
  Press-Button $option[0]
  return [bool](& $buttons | Where-Object { $_.Name -match "^路線.*$name`$" })
}
function Open-Gulls {
  if ($ui.ById('seagull-card-0')) { return $true }
  $pick = { @($ui.All('') | Where-Object { $_.Type -eq $BUTTON -and $_.Name -match '^2 ' })[0] }
  $entry = & $pick
  if (-not $entry) {
    $menu = $ui.ById('companions-menu-btn')
    if (-not $menu) { return $false }
    $menu.Expand(); Rest 800
    $entry = & $pick
  }
  if ($entry) { $entry.Invoke(); Rest 1000 }
  return [bool]$ui.ById('seagull-card-0')
}
function Test-Selected { [bool](Get-Panel | Where-Object { $_.Type -eq $TEXT -and $_.Name -ceq $Fish }) }
# 在圖鑑搜尋並選到名字完全一樣的那條；搜尋「海鱔」也會出現「鐮刀海鱔」，所以要逐格確認
function Select-Fish {
  $reset = $ui.ById('fishdex-reset-filters-btn')
  if ($reset -and $reset.Enabled) { $reset.Invoke(); Rest 700 }
  $ui.ById('fishdex-search').SetText($Fish); Rest 1200
  $slots = { @($ui.All('fish-inventory-modal') | Where-Object { $_.Type -eq $GROUP -and -not $_.Id -and -not $_.Name -and $_.CanInvoke }) }
  for ($i = 0; $i -lt [Math]::Min(12, (& $slots).Count); $i++) {
    (& $slots)[$i].Invoke(); Rest 700
    if (Test-Selected) { return $true }
  }
  return $false
}
function Get-Odds($number) {
  $button = @(Get-Panel | Where-Object { $_.Type -eq $BUTTON -and $_.Name -match "^海鷗 $number\b" })[0]
  if ($button) { ($button.Name -split ': ', 2)[-1] }
}
# 打開某隻海鷗的換裝選單，回傳選單 id
function Open-EquipMenu($number) {
  $id = "fishdex-seagull-equip-menu-$($number - 1)"
  if (-not $ui.ById($id)) {
    (@(Get-Panel | Where-Object { $_.Type -eq $BUTTON -and $_.Name -match "^海鷗 $number\b" })[0]).Expand()
    Rest 800
  }
  return $id
}
function Close-EquipMenu($number) {
  if ($ui.ById("fishdex-seagull-equip-menu-$($number - 1)")) {
    (@(Get-Panel | Where-Object { $_.Type -eq $BUTTON -and $_.Name -match "^海鷗 $number\b" })[0]).Collapse()
    Rest 500
  }
}

$gulls = @($Gull -split ',' | ForEach-Object { [int]$_ })
try {
  if (-not $Show) {
    if (-not (Open-Gulls)) { Close-All; Stop-With 2 '打不開海鷗面板，可能在切換場景或開著別的視窗' }
    foreach ($n in $gulls) {
      if (-not (Set-Route $n)) { Close-All; Stop-With 3 "海鷗 $n 去不了「$Route」，可能還沒解鎖" }
    }
    Close-All
  }
  if (-not $ui.ById('fish-inventory-modal')) {
    $bag = $ui.ById('hud-fishing-inventory-btn')
    if (-not $bag) { Stop-With 2 '畫面上沒有魚類背包按鈕，可能在切換場景' }
    $bag.Invoke(); Rest 1200
  }
  Press-Button $ui.ById('tab-fishdex-btn')
  if (-not (Select-Fish)) { Close-All; Stop-With 1 "圖鑑裡找不到「$Fish」" }
  # 閃光推薦要解鎖才有分頁；沒有的話就用一般推薦
  $wanted = if ($Mode -eq 'shiny') { '閃光' } else { '普通' }
  $tab = @(Get-Panel | Where-Object { $_.Type -eq $BUTTON -and $_.CanToggle -and $_.Name -eq $wanted })
  if ($tab.Count) { Press-Button $tab[-1] }

  $before = ($gulls | ForEach-Object { "$_ 號 $(Get-Odds $_)" }) -join '、'
  if ($Show) {
    $set = (Get-Panel | Where-Object { $_.Type -eq $BUTTON -and $_.Name -match '^(釣竿|魚餌|裝備): ' } | ForEach-Object { $_.Name }) -join '、'
    Close-All
    Stop-With 0 "$Fish $before；推薦 $set"
  }
  $missing = @()
  foreach ($n in $gulls) {
    $menu = Open-EquipMenu $n
    $best = @($ui.All($menu) | Where-Object { $_.Type -eq $BUTTON -and $_.Name -eq '使用最佳裝備' })[0]
    # 按鈕不能按，代表已經是最佳裝備，或缺的裝備都還沒有
    if ($best -and $best.Enabled) { $best.Invoke(); Rest 1000; $menu = Open-EquipMenu $n }
    $missing += @($ui.All($menu) | Where-Object { $_.Type -eq $IMAGE -and $_.Name -and $_.Name -notmatch '已裝備' } | ForEach-Object { $_.Name -replace '\s+', ' ' })
    Close-EquipMenu $n
  }
  $odds = @($gulls | ForEach-Object { Get-Odds $_ })
  $after = (0..($gulls.Count - 1) | ForEach-Object { "$($gulls[$_]) 號 $($odds[$_])" }) -join '、'
  Close-All
  $lack = if ($missing.Count) { "；還缺 $(($missing | Select-Object -Unique) -join '、')" } else { '' }
  if (-not ($odds -match '1/|%')) { Stop-With 3 "$after$lack" }
  Stop-With 0 "$before → $after$lack"
} catch {
  $reason = $_.Exception.Message
  try { Close-All } catch { }
  Stop-With 1 $reason
}

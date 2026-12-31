# Birb 通用背景操作：看畫面上有哪些按鈕、按指定的按鈕、送一個按鍵、截圖。
# 不動滑鼠鍵盤，也不會讓遊戲跳到前面。遊戲被別的視窗蓋住也可以。
# 用法：ui.ps1                     列出按鈕（加 -Match 字 只列相關的，加 -All 連文字一起列）
#       ui.ps1 -Press 'auto-fishing-btn'   按按鈕，填中括號裡的代號，或完整的名字
#       ui.ps1 -Key q              送一個按鍵給遊戲
#       ui.ps1 -Shot               截圖存成 screen.png（遊戲不能縮到最小）
# 會賣魚、花錢、交出或刪除東西的按鈕會擋下來，使用者同意後才加 -Force。
# 結束代碼：0 成功、2 現在不能動、3 沒有按、1 失敗
param([string]$Match, [switch]$All, [string]$Press, [ValidatePattern('^[A-Za-z]$')][string]$Key, [switch]$Shot, [switch]$Force)

. (Join-Path $PSScriptRoot 'birb-common.ps1')
if ($notReady) { Stop-With 2 $notReady }
$RISKY = '出售|賣|放棄|捐|購買|花費|刪除|重置|重生|REBIRB|領取|解鎖|釋放|使用|額外刷新|確認'
# 標題列的按鈕，還有沒代號的「關閉」：按下去會關掉整個遊戲
function Test-WindowButton($b) { $b.Id -in 'Close', 'Minimize-Restore', 'Maximize-Restore' -or (-not $b.Id -and $b.Name -match '^(關閉|最小化|最大化|還原|向下還原|Close)$') }

if ($Shot) {
  Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Drawing; using System.Runtime.InteropServices;
public class GameShot {
  [StructLayout(LayoutKind.Sequential)] struct Box { public int L, T, R, B; }
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Box r);
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  public static bool Save(IntPtr h, string file) {
    if (IsIconic(h)) return false;
    SetProcessDPIAware(); Box r; GetWindowRect(h, out r);
    using (var image = new Bitmap(r.R - r.L, r.B - r.T)) using (var g = Graphics.FromImage(image)) {
      IntPtr dc = g.GetHdc(); bool ok = PrintWindow(h, dc, 2); g.ReleaseHdc(dc);
      image.Save(file, System.Drawing.Imaging.ImageFormat.Png); return ok;
    }
  }
}
'@
  $file = Join-Path $PSScriptRoot 'screen.png'
  if ([GameShot]::Save($window, $file)) { Stop-With 0 "已截圖：$file" }
  Stop-With 1 '截不到圖，遊戲可能縮到最小了'
}
if ($Key) {
  Send-Key $Key[0]; Rest 1200
  Stop-With 0 "已送出 $($Key.ToUpper())，用 ui.ps1 看畫面有沒有變"
}
$items = @($ui.All('') | Where-Object { $_.Name })
if ($Press) {
  $found = @($items | Where-Object { $_.Id -eq $Press })
  if (-not $found.Count) { $found = @($items | Where-Object { $_.Type -in $BUTTON, $TAB, 50003 -and $_.Name -ceq $Press }) }
  if ($found.Count -ne 1) { Stop-With 3 "符合「$Press」的有 $($found.Count) 個，沒有按。用中括號裡的代號指定" }
  $button = $found[0]
  if (Test-WindowButton $button) { Stop-With 3 '這顆會關掉或縮小整個遊戲，不能按。要關面板請按代號是 …-close-btn 的那顆' }
  if ($button.Name -match $RISKY -and -not $Force) { Stop-With 3 "「$($button.Name)」可能會用掉或失去東西，先問使用者，同意才加 -Force" }
  if (-not $button.Enabled) { Stop-With 3 "「$($button.Name)」現在不能按" }
  $name = $button.Name; $id = $button.Id
  # 不同按鈕支援的按法不一樣，依序試
  $done = $false
  foreach ($way in { $button.Toggle() }, { $button.Invoke() }, { $button.Expand() }, { $button.Select() }) {
    try { & $way; $done = $true; break } catch { }
  }
  if (-not $done) { Stop-With 1 "「$name」不支援背景按" }
  Rest 1000
  $after = if ($id) { $ui.ById($id) }
  Stop-With 0 "已按「$name」$(if ($after -and $after.Name -ne $name) { "，現在是「$($after.Name)」" })"
}
foreach ($item in $items) {
  if (Test-WindowButton $item) { continue }
  $isButton = $item.Type -in $BUTTON, $TAB, 50003, 50004
  if (-not $isButton -and -not $All) { continue }
  if ($Match -and "$($item.Name) $($item.Id)" -notmatch $Match) { continue }
  Write-Output "$(if ($isButton) { '按鈕' } else { '文字' }) [$($item.Id)] $($item.Name)$(if (-not $item.Enabled) { '（不能按）' })$(if ($item.CanToggle -and $item.IsOn) { '（已選）' })"
}
exit 0

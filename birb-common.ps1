# 背景操作遊戲的共用部分，由 gull-equip.ps1 和 contract.ps1 載入。
# 準備好 $ui（遊戲畫面上的按鈕）；遊戲沒開或使用者正在玩就直接以代碼 2 結束。

# 由 Node.js 呼叫時，不設定的話中文會變亂碼
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false
$BUTTON = 50000; $IMAGE = 50006; $TEXT = 50020; $GROUP = 50026; $TAB = 50019

Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'birb-ui.cs')))
Add-Type @'
using System; using System.Runtime.InteropServices;
public class GameWin {
  [StructLayout(LayoutKind.Sequential)] struct LII { public uint size; public uint time; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII i);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
  delegate bool Each(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, Each each, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder name, int size);
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint message, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);
  // 只把按鍵送給遊戲，不動真的鍵盤
  public static void PressKey(IntPtr game, char key) {
    IntPtr page = IntPtr.Zero;
    EnumChildWindows(game, (h, l) => {
      var name = new System.Text.StringBuilder(99); GetClassName(h, name, 99);
      if (name.ToString() == "Chrome_RenderWidgetHostHWND") page = h;
      return true;
    }, IntPtr.Zero);
    uint code = (uint)Char.ToUpper(key), scan = MapVirtualKey(code, 0) << 16;
    PostMessage(page, 0x100, (IntPtr)code, (IntPtr)(1 | scan));
    System.Threading.Thread.Sleep(80);
    PostMessage(page, 0x101, (IntPtr)code, (IntPtr)unchecked((int)(0xC0000001 | scan)));
  }
  public static double IdleSeconds() {
    LII i = new LII(); i.size = (uint)Marshal.SizeOf(i); GetLastInputInfo(ref i);
    return unchecked((uint)Environment.TickCount - i.time) / 1000.0;
  }
}
'@
function Stop-With($code, $text) { Write-Output $text; exit $code }
function Rest($ms = 900) { Start-Sleep -Milliseconds $ms }
# 有按下狀態的按鈕要用 Toggle，一般按鈕用 Invoke
function Press-Button($button) {
  if ($button.CanToggle) { if (-not $button.IsOn) { $button.Toggle() } } else { $button.Invoke() }
  Rest
}

$window = [GameWin]::FindWindow('Tauri Window', 'Birb')
if ($window -eq [IntPtr]::Zero) { Stop-With 2 '遊戲沒開' }
if ([GameWin]::GetForegroundWindow() -eq $window -and [GameWin]::IdleSeconds() -lt 60) { Stop-With 2 '你正在玩，先不動，停手一分鐘後再試' }
# 補圖鑑和合約同時要操作畫面時，排隊一個一個來；程式結束會自動放開
$turn = New-Object Threading.Mutex $false, 'BirbToolsUi'
try { if (-not $turn.WaitOne(45000)) { Stop-With 2 '另一個小工具正在操作遊戲' } } catch [Threading.AbandonedMutexException] { }
$ui = New-Object BirbUi $window

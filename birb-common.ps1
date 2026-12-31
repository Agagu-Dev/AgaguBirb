# 背景操作遊戲的共用部分，由 ui、contract、gull-equip、hook-memory 這幾個 .ps1 載入。
# 準備好 $ui（遊戲畫面上的按鈕）。現在不能動的話，原因會放在 $notReady，載入後要馬上檢查並結束；
# 這裡不能自己 exit，因為只會結束這個檔，呼叫的程式還會繼續跑。

# 由 Node.js 呼叫時，不設定的話中文會變亂碼
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false
$BUTTON = 50000; $IMAGE = 50006; $TEXT = 50020; $GROUP = 50026; $TAB = 50019

Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'birb-ui.cs')))
Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Drawing; using System.Runtime.InteropServices;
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
  [StructLayout(LayoutKind.Sequential)] struct Spot { public int X, Y; }
  [DllImport("user32.dll")] static extern bool ScreenToClient(IntPtr h, ref Spot p);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int how);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint flags);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  static GameWin() { SetProcessDPIAware(); }
  public static void ShowBehind(IntPtr h) { ShowWindow(h, 4); SetWindowPos(h, (IntPtr)1, 0, 0, 0, 0, 0x13); }
  public static void Minimize(IntPtr h) { ShowWindow(h, 7); }
  [StructLayout(LayoutKind.Sequential)] struct Box { public int L, T, R, B; }
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Box r);
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
  [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
  // Windows 的顯示比例，150% 就是 1.5
  public static double Scale(IntPtr h) { return GetDpiForWindow(h) / 96.0; }
  // 視窗在螢幕上的左、上、寬、高
  public static int[] Bounds(IntPtr h) { Box r; GetWindowRect(h, out r); return new[] { r.L, r.T, r.R - r.L, r.B - r.T }; }
  static Bitmap Photo(IntPtr h) {
    int[] r = Bounds(h); var image = new Bitmap(r[2], r[3]);
    using (var g = Graphics.FromImage(image)) { IntPtr dc = g.GetHdc(); PrintWindow(h, dc, 2); g.ReleaseHdc(dc); }
    return image;
  }
  public static bool SaveShot(IntPtr h, string file) {
    if (IsIconic(h)) return false;
    using (var image = Photo(h)) image.Save(file, System.Drawing.Imaging.ImageFormat.Png);
    return true;
  }
  // 找某個顏色最集中的地方，回傳在視窗裡的位置；太零散就當作沒有
  public static int[] FindColor(IntPtr h, int red, int green, int blue) {
    using (var image = Photo(h)) {
      int cell = (int)(60 * Scale(h)), best = 0, bx = 0, by = 0;
      var hits = new System.Collections.Generic.Dictionary<int, int[]>();
      for (int y = 0; y < image.Height; y += 5) for (int x = 0; x < image.Width; x += 5) {
        Color c = image.GetPixel(x, y);
        if (Math.Abs(c.R - red) > 3 || Math.Abs(c.G - green) > 3 || Math.Abs(c.B - blue) > 3) continue;
        int key = y / cell * 1000 + x / cell; int[] sum;
        if (!hits.TryGetValue(key, out sum)) hits[key] = sum = new int[3];
        sum[0]++; sum[1] += x; sum[2] += y;
        if (sum[0] > best) { best = sum[0]; bx = sum[1] / best; by = sum[2] / best; }
      }
      return best > cell * cell / 25 / 4 ? new[] { bx, by } : null;
    }
  }
  static IntPtr Page(IntPtr game) {
    IntPtr page = IntPtr.Zero;
    EnumChildWindows(game, (h, l) => {
      var name = new System.Text.StringBuilder(99); GetClassName(h, name, 99);
      if (name.ToString() == "Chrome_RenderWidgetHostHWND") page = h;
      return true;
    }, IntPtr.Zero);
    return page;
  }
  // 只把點擊送給遊戲，不動真的滑鼠；位置是螢幕座標
  public static void Click(IntPtr game, int x, int y) {
    IntPtr page = Page(game); Spot p; p.X = x; p.Y = y; ScreenToClient(page, ref p);
    IntPtr at = (IntPtr)((p.Y << 16) | (p.X & 0xffff));
    PostMessage(page, 0x200, IntPtr.Zero, at); System.Threading.Thread.Sleep(60);
    PostMessage(page, 0x201, (IntPtr)1, at); System.Threading.Thread.Sleep(70);
    PostMessage(page, 0x202, IntPtr.Zero, at);
  }
  // 只把按鍵送給遊戲，不動真的鍵盤；ms 是按住多久
  public static void PressKey(IntPtr game, char key, int ms) {
    IntPtr page = Page(game);
    uint code = (uint)Char.ToUpper(key), scan = MapVirtualKey(code, 0) << 16;
    PostMessage(page, 0x100, (IntPtr)code, (IntPtr)(1 | scan));
    System.Threading.Thread.Sleep(ms);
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
# 送按鍵給遊戲。遊戲開起來後還沒被點過，或剛在搜尋框打過字，會收不到按鍵，
# 所以先在背景點一下左上角的數字，把鍵盤焦點交還給遊戲畫面。
function Send-Key($key, $ms = 80) {
  $small = [GameWin]::IsIconic($window)
  if ($small) { [GameWin]::ShowBehind($window); Rest 700 }
  $label = @($ui.All('') | Where-Object { $_.Type -eq $TEXT -and $_.Name -match '^\+?[\d.,]+(e\+\d+|[A-Za-z]+)?/s$' })[0]
  if ($label) {
    $r = $label.Rect
    [GameWin]::Click($window, [int]($r[0] + $r[2] / 2), [int]($r[1] + $r[3] / 2)); Rest 300
  }
  if ($small) { [GameWin]::Minimize($window); Rest 300 }
  [GameWin]::PressKey($window, $key, $ms)
}
# 用視窗裡的位置點一下，跟截圖上的位置一樣
function Click-At($x, $y) {
  $b = [GameWin]::Bounds($window)
  [GameWin]::Click($window, $b[0] + $x, $b[1] + $y)
}
# 每種按鈕支援的按法不一樣，依序試；都不行就在背景點它的中間
function Press-Any($button) {
  foreach ($way in { $button.Toggle() }, { $button.Invoke() }, { $button.Expand() }, { $button.Select() }) {
    try { & $way; return } catch { }
  }
  $r = $button.Rect
  [GameWin]::Click($window, [int]($r[0] + $r[2] / 2), [int]($r[1] + $r[3] / 2))
}
# 有按下狀態的按鈕要用 Toggle，一般按鈕用 Invoke
function Press-Button($button) {
  if ($button.CanToggle) { if (-not $button.IsOn) { $button.Toggle() } } else { $button.Invoke() }
  Rest
}

$notReady = ''
$window = [GameWin]::FindWindow('Tauri Window', 'Birb')
if ($window -eq [IntPtr]::Zero) { $notReady = '遊戲沒開，或這個程式在沙盒裡看不到遊戲視窗' }
elseif ([GameWin]::GetForegroundWindow() -eq $window -and [GameWin]::IdleSeconds() -lt 60) { $notReady = '你正在玩，先不動，停手一分鐘後再試' }
else {
  # 好幾個小工具同時要操作畫面時，排隊一個一個來；程式結束會自動放開
  $turn = New-Object Threading.Mutex $false, 'BirbToolsUi'
  try { if (-not $turn.WaitOne(45000)) { $notReady = '另一個小工具正在操作遊戲' } } catch [Threading.AbandonedMutexException] { }
  if (-not $notReady) { $ui = New-Object BirbUi $window }
}

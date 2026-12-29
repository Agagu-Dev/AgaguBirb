# 產生自動狂熱的開／關圖示，在桌面建立「自動狂熱開關」捷徑，
# 並在「啟動」資料夾放一個捷徑：登入 Windows 時把圖示對齊實際狀態。只需要跑一次。
Add-Type -AssemblyName System.Drawing

function New-Canvas($size) { New-Object System.Drawing.Bitmap $size, $size }
function Get-Brush($hex) { New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml($hex)) }
function Add-Shape($g, $hex, [int[]]$xy) {
  $points = for ($i = 0; $i -lt $xy.Count; $i += 2) { New-Object System.Drawing.Point $xy[$i], $xy[$i + 1] }
  $g.FillPolygon((Get-Brush $hex), [System.Drawing.Point[]]$points)
}
function Add-Box($g, $hex, $x, $y, $w, $h) { $g.FillRectangle((Get-Brush $hex), $x, $y, $w, $h) }

# 32x32 像素畫：海鷗頭像。開 = 橘紅底、瞪眼、閃電；關 = 灰藍底、閉眼、Z
function New-Art([bool]$on) {
  $bmp = New-Canvas 32
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  if ($on) { $rows = '#ffb52e', '#ff9a2b', '#fb7a2c', '#f25c30', '#dd4234'; $edge = '#7a1f22' }
  else     { $rows = '#74839a', '#697890', '#5e6c84', '#536077', '#48546a'; $edge = '#272f3d' }
  # 圓角底板
  Add-Box $g $edge 2 0 28 32; Add-Box $g $edge 0 2 32 28; Add-Box $g $edge 1 1 30 30
  for ($y = 1; $y -lt 31; $y++) {
    $inset = if ($y -eq 1 -or $y -eq 30) { 3 } elseif ($y -eq 2 -or $y -eq 29) { 2 } else { 1 }
    Add-Box $g $rows[[Math]::Min(4, [int][Math]::Floor(($y - 1) / 6))] $inset $y (32 - 2 * $inset) 1
  }
  $line = '#2a2433'
  if ($on) { $white = '#ffffff'; $shade = '#d5deec'; $beak = '#ffc93c'; $beakDark = '#e8890c' }
  else     { $white = '#dfe5ee'; $shade = '#b4bfcf'; $beak = '#d9b56a'; $beakDark = '#a98545' }
  # 身體與頭：先畫深色外框，再填白色
  Add-Box $g $line 6 21 15 9; Add-Box $g $line 5 23 17 7
  Add-Box $g $line 7 7 13 16; Add-Box $g $line 6 9 15 13; Add-Box $g $line 9 6 9 1
  Add-Box $g $white 8 8 11 15; Add-Box $g $white 7 10 13 11; Add-Box $g $white 9 7 9 1
  Add-Box $g $white 7 22 13 8; Add-Box $g $white 6 24 15 6
  Add-Box $g $shade 7 17 2 5; Add-Box $g $shade 8 21 3 1; Add-Box $g $shade 6 26 4 4; Add-Box $g $shade 10 28 3 2
  # 嘴
  Add-Box $g $line 20 13 8 1; Add-Box $g $line 20 14 10 5; Add-Box $g $line 26 19 4 1
  Add-Box $g $beak 20 14 8 2; Add-Box $g $beak 26 16 3 2; Add-Box $g $beakDark 20 17 6 1; Add-Box $g $beak 20 16 6 1
  Add-Box $g '#e03131' 26 18 2 1
  if ($on) {
    Add-Box $g $line 14 12 4 4; Add-Box $g '#ffffff' 15 12 1 1
    Add-Box $g $line 12 9 2 1; Add-Box $g $line 14 10 2 1; Add-Box $g $line 16 11 3 1
    # 閃電
    Add-Shape $g $line 24,2, 30,2, 27,6, 30,6, 22,13, 24,8, 20,8
    Add-Shape $g '#fff27a' 25,3, 28,3, 25,7, 28,7, 24,10, 26,7, 22,7
  } else {
    Add-Box $g $line 13 14 5 1; Add-Box $g $line 12 13 1 1; Add-Box $g $line 18 13 1 1
    Add-Box $g '#eef2f8' 23 3 6 1; Add-Box $g '#eef2f8' 27 4 1 1; Add-Box $g '#eef2f8' 26 5 1 1
    Add-Box $g '#eef2f8' 25 6 1 1; Add-Box $g '#eef2f8' 24 7 1 1; Add-Box $g '#eef2f8' 23 8 6 1
  }
  $g.Dispose()
  return $bmp
}
function Resize-Art($art, $size) {
  $bmp = New-Canvas $size
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.PixelOffsetMode = 'Half'
  $g.InterpolationMode = if ($size % 32 -eq 0) { 'NearestNeighbor' } else { 'HighQualityBicubic' }
  $g.DrawImage($art, (New-Object System.Drawing.Rectangle 0, 0, $size, $size))
  $g.Dispose()
  return $bmp
}
# 一個 .ico 裡放多種大小，每張都是 PNG
function Save-Icon($art, $path) {
  $sizes = 16, 32, 48, 64, 96, 128, 256
  $images = foreach ($s in $sizes) {
    $m = New-Object System.IO.MemoryStream
    (Resize-Art $art $s).Save($m, [System.Drawing.Imaging.ImageFormat]::Png)
    , $m.ToArray()
  }
  $out = New-Object System.IO.BinaryWriter ([System.IO.File]::Create($path))
  $out.Write([uint16]0); $out.Write([uint16]1); $out.Write([uint16]$sizes.Count)
  $offset = 6 + 16 * $sizes.Count
  for ($i = 0; $i -lt $sizes.Count; $i++) {
    $edge = [byte]($sizes[$i] % 256)   # 256 在格式裡寫成 0
    $out.Write($edge); $out.Write($edge); $out.Write([uint16]0)
    $out.Write([uint16]1); $out.Write([uint16]32)
    $out.Write([uint32]$images[$i].Length); $out.Write([uint32]$offset)
    $offset += $images[$i].Length
  }
  foreach ($image in $images) { $out.Write([byte[]]$image) }
  $out.Close()
}

Save-Icon (New-Art $true) (Join-Path $PSScriptRoot 'frenzy-on.ico')
Save-Icon (New-Art $false) (Join-Path $PSScriptRoot 'frenzy-off.ico')

function New-Switch($folder, $name, $option, $description) {
  $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath($folder)) $name))
  $link.TargetPath = "$env:SystemRoot\System32\conhost.exe"   # 用 --headless 執行，不會閃黑色視窗
  $link.Arguments = "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSScriptRoot\auto-frenzy.ps1`" $option"
  $link.WorkingDirectory = $PSScriptRoot
  $link.IconLocation = (Join-Path $PSScriptRoot 'frenzy-off.ico') + ',0'
  $link.Description = $description
  $link.Save()
}
New-Switch 'Desktop' '自動狂熱開關.lnk' '-Toggle' 'Birb 自動狂熱：雙擊切換開／關'
New-Switch 'Startup' 'Birb 自動狂熱圖示對齊.lnk' '-SyncIcon' '登入時把自動狂熱的圖示對齊實際狀態，不會開啟自動狂熱'
& (Join-Path $PSScriptRoot 'auto-frenzy.ps1') -SyncIcon
Write-Output '自動狂熱：圖示、桌面捷徑和登入時的圖示對齊都建立完成'
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Output '盯魚：找不到 Node.js，要先安裝才能用（自動狂熱不受影響）' }

# Birb Hook Memory：走到魚市的 ABYSSAL WORKSHOP，看或設定要刷的目標魚。不動滑鼠鍵盤，也不搶走目前視窗。
# 主角會離開現在的位置，做完會停在魚市，要自己帶回去釣魚。不會花錢解鎖東西。
# 用法：hook-memory.ps1                  打開工坊，看現在的目標，或還差什麼才能解鎖
#       hook-memory.ps1 -Fish 月光海蛇    設成目標
# 已經有累積的倍率時，換目標會歸零，要使用者同意才加 -Force。
# 結束代碼：0 成功、2 現在不能動、3 條件不符沒有設定、1 失敗
param([string]$Fish, [switch]$Force)

. (Join-Path $PSScriptRoot 'birb-common.ps1')
if ($notReady) { Stop-With 2 $notReady }
$WORKSHOP = 'abyssal-workshop-window'; $CONFIRM = 'abyssal-workshop-memory-reset'

function Get-Items($id) { @($ui.All($id) | Where-Object { $_.Name }) }
function Find-Button($match, $id = '') { Get-Items $id | Where-Object { $_.Type -eq $BUTTON -and $_.Name -match $match } | Select-Object -First 1 }
function Wait-For($test, $seconds) {
  $until = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $until) { $found = & $test; if ($found) { return $found }; Rest 400 }
}
function Stop-Shot($code, $text) {
  $file = Join-Path $PSScriptRoot 'screen.png'
  [void][GameWin]::SaveShot($window, $file)
  Stop-With $code "$text。畫面已截圖：$file"
}
function Enter-Market {
  $leave = Find-Button '^(離開遠征|離開市場)$'
  if ($leave) { Press-Any $leave; Rest 4000 }
  if (-not (Find-Button '^\[E\] 水族館$')) {
    $travel = Wait-For { Find-Button '^快速旅行$' } 10
    if (-not $travel) { Stop-Shot 1 '找不到「快速旅行」，可能在特殊關卡裡或開著別的視窗' }
    Press-Any $travel; Rest 900
    $aquarium = Find-Button '^水族館$'
    if (-not $aquarium) { Stop-Shot 3 '快速旅行裡沒有「水族館」，水族館還沒解鎖（要進化 5）' }
    Press-Any $aquarium; Rest 4500
  }
  # 魚市入口是右邊岩石上的紫色洞口，用顏色找；不在畫面裡就左右游過去看
  foreach ($step in '', 'd', 'd', 'd', 'a', 'a', 'a', 'a', 'a', 'a') {
    if ($step) { Send-Key $step 1500; Rest 500 }
    $door = [GameWin]::FindColor($window, 134, 114, 162)
    if (-not $door) { continue }
    Click-At $door[0] $door[1]
    if (Wait-For { Find-Button '^離開市場$' } 12) { Rest 1500; return }
    Stop-Shot 3 '點了洞口但進不了魚市，魚市可能還沒解鎖（水族館共鳴點數要 700）'
  }
  Stop-Shot 1 '在水族館找不到魚市的紫色洞口'
}
function Open-Workshop {
  # 剛進魚市時主角在畫面正中間，工坊的企鵝在右邊固定距離
  $b = [GameWin]::Bounds($window); $scale = [GameWin]::Scale($window)
  $shop = $ui.ById('shop-toggle-tab')
  $right = if ($shop) { $shop.Rect[0] + $shop.Rect[2] - $b[0] } else { $b[2] - 8 * $scale }
  $x = ($right + 7 * $scale) / 2 + 300 * $scale
  $y = ($b[3] + 27 * $scale) / 2 - 7 * $scale
  foreach ($try in 1, 2) {
    Click-At ([int]$x) ([int]$y)
    if (Wait-For { Get-Items $WORKSHOP } 4) { Rest 500; return }
  }
  Stop-Shot 3 '工坊沒打開。截圖裡有 ABYSSAL WORKSHOP 招牌，就用 ui.ps1 -At 點招牌下面的企鵝；沒有招牌，代表還沒解鎖回聲原野的「爆米花回聲」'
}

if ([GameWin]::IsIconic($window)) { [GameWin]::ShowBehind($window); Rest 900 }
if (-not (Get-Items $WORKSHOP)) { Enter-Market; Open-Workshop }
$tab = Find-Button '^Hook Memory$' $WORKSHOP
if ($tab) { Press-Any $tab; Rest 500 }

$unlock = Find-Button '^(Unlock|解鎖)$' $WORKSHOP
if ($unlock -and -not (Get-Items $WORKSHOP | Where-Object { $_.Type -eq 50004 })) {
  Write-Output '還沒解鎖，畫面上寫的：'
  Get-Items $WORKSHOP | Where-Object { $_.Type -eq $TEXT } | ForEach-Object { "  $($_.Name)" }
  Stop-With 3 "解鎖按鈕現在$(if ($unlock.Enabled) { '可以按。會花掉上面的東西，使用者同意後用 ui.ps1 -Press ''$($unlock.Name)'' -Force，再重跑一次' } else { '不能按，材料還不夠' })"
}
if (-not $Fish) {
  $has = Find-Button '^(Clear|清除)$' $WORKSHOP
  Write-Output "$(if ($has) { '現在的目標：' } else { '還沒設定目標' })"
  if ($has) { Get-Items $WORKSHOP | Where-Object { $_.Type -eq $TEXT } | Select-Object -Skip 1 | ForEach-Object { "  $($_.Name)" } }
  exit 0
}
$box = Get-Items $WORKSHOP | Where-Object { $_.Type -eq 50004 } | Select-Object -First 1
if (-not $box) { Stop-Shot 1 '找不到搜尋框' }
$box.SetText($Fish); Rest 900
$choice = Get-Items $WORKSHOP | Where-Object { $_.Type -eq $BUTTON -and $_.Name -ceq $Fish } | Select-Object -First 1
if (-not $choice) { Stop-With 3 "沒有叫「$Fish」的魚，名字要跟圖鑑一樣" }
Press-Any $choice; Rest 900
$set = Find-Button '^(設定目標|Set target)$' $WORKSHOP
if ($set) {
  Press-Any $set; Rest 900
  if (Get-Items $CONFIRM) {
    if (-not $Force) {
      Press-Any (Find-Button '^(Cancel|取消)$' $CONFIRM); Rest 500
      Stop-With 3 '已經有累積的倍率，換目標會歸零，所以先取消了。使用者同意後加 -Force 再跑一次'
    }
    Press-Any (Find-Button '^Change' $CONFIRM); Rest 900
  }
}
if ((Find-Button '^(設定目標|Set target)$' $WORKSHOP) -or -not (Find-Button '^(Clear|清除)$' $WORKSHOP)) { Stop-Shot 1 '按了但目標沒有換成功' }
$close = Find-Button '^(Close|關閉)$' $WORKSHOP
if ($close) { Press-Any $close }
Stop-With 0 "目標已經是「$Fish」。主角現在在魚市，記得帶回去釣魚"

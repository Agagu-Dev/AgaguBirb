# Birb 魚類合約：列出、接取、領取、免費刷新。不動滑鼠鍵盤，也不搶走目前視窗。不會放棄合約，也不會花莫內塔幣刷新。
# 合約用「需要的魚/數量」指定，照列表裡中括號的字打，例如 -Claim '翡翠星團/69'
# 用法：contract.ps1                    列出全部合約
#       contract.ps1 -Accept '…'        接取告示板上的合約
#       contract.ps1 -Claim '…'         領取已接的合約（會交出魚）
#       contract.ps1 -Reroll            按一次免費刷新
# 要交閃光魚須加 -ShinyOk；要交神話魚、或交完會剩 0 隻須加 -Force。這兩個都要使用者同意才能加。
# 結束代碼：0 成功、2 現在不能動、3 條件不符沒有按、4 增益或合約格滿了、1 失敗
param([string]$Accept, [string]$Claim, [switch]$Reroll, [switch]$ShinyOk, [switch]$Force)

. (Join-Path $PSScriptRoot 'birb-common.ps1')
if ($notReady) { Stop-With 2 $notReady }
$CLOSE = 'quest-merchant-close-btn'
$mythic = @{}
([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fish.json')) | ConvertFrom-Json).fish |
  Where-Object { $_.rarity -eq 'mythic' } | ForEach-Object { $mythic[$_.name] = $true }

# 合約視窗裡的元件都排在關閉鈕後面
function Get-Items {
  $all = @($ui.All('') | Where-Object { $_.Name })
  $start = -1
  for ($i = 0; $i -lt $all.Count; $i++) { if ($all[$i].Id -eq $CLOSE) { $start = $i } }
  if ($start -ge 0) { $all[($start + 1)..($all.Count - 1)] }
}
# 在遊戲裡按 Q 會打開「目標」視窗；有時按了沒反應，所以多試幾次，再不行就改點固定的合約小卡
function Open-Window {
  for ($i = 0; $i -lt 3 -and -not $ui.ById($CLOSE); $i++) {
    Send-Key 'q'
    # 等它打開再決定要不要重按，太快重按反而會關掉
    for ($w = 0; $w -lt 10 -and -not $ui.ById($CLOSE); $w++) { Rest 300 }
  }
  Rest 600
  if (-not $ui.ById($CLOSE)) {
    $card = $ui.ById('pinned-fish-market-contract-tracker')
    if ($card) { $card.Invoke(); Rest 1500 }
  }
  if (-not $ui.ById($CLOSE)) { Stop-With 1 '按 Q 打不開合約視窗。請在遊戲裡按一次 Q 看看有沒有打開，再試一次' }
  if (-not (Get-Items | Where-Object { $_.Name -eq '已接取欄位' })) {
    $tab = @(Get-Items | Where-Object { $_.Type -eq $TAB -and $_.Name -eq '魚類合約' })[0]
    if (-not $tab) { Exit-With 3 '沒有「魚類合約」分頁，可能還沒解鎖' }
    $tab.Select(); Rest 1200
  }
}
function Close-Window { $close = $ui.ById($CLOSE); if ($close) { $close.Invoke(); Rest 600 } }
function Exit-With($code, $text) { Close-Window; Stop-With $code $text }

# 魚的狀況，讓人一眼看出能不能交
function Get-Status($contract) {
  $f = $contract.Fish
  if ($f | Where-Object { $_.Own -lt $_.Need }) { return '魚不夠' }
  if ($contract.Accepted -and -not $contract.Button.Enabled) { return '不能領，可能有魚被鎖定' }
  $ask = @()
  if ($f | Where-Object { $_.Mythic }) { $ask += '要交神話魚' }
  if ($f | Where-Object { $_.Own -eq $_.Need }) { $ask += '交完會剩 0 隻' }
  if ($f | Where-Object { $_.Shiny }) { $ask += '要交閃光魚' }
  if ($ask.Count) { return "魚夠，但要先問：$($ask -join '、')" }
  return '魚夠，可以直接交'
}
# 每張合約以「接取」或「放棄」按鈕結尾
function Get-Contracts {
  $fish = @(); $texts = @(); $claimButton = $null
  foreach ($item in Get-Items) {
    if ($item.Type -eq $BUTTON -and $item.Name -match '^(?:閃光 )?(.+?) ([\d,]+) / ([\d,]+)$') {
      $name = $Matches[1]
      $fish += [pscustomobject]@{ Name = $name; Own = [long]($Matches[2] -replace ','); Need = [long]($Matches[3] -replace ',')
        Shiny = $item.Name.StartsWith('閃光 '); Mythic = $mythic.ContainsKey(($name -replace '^閃光', '')) -or $mythic.ContainsKey($name) }
    } elseif ($item.Type -eq $BUTTON -and $item.Name -eq '領取') { $claimButton = $item }
    elseif ($item.Type -eq $BUTTON -and $item.Name -match '^(接取|放棄)') {
      if ($fish.Count) {
        [pscustomobject]@{ Key = (($fish | ForEach-Object { "$($_.Name)/$($_.Need)" }) -join '+'); Fish = $fish; Accepted = $item.Name -match '^放棄'
          Button = $(if ($item.Name -match '^放棄') { $claimButton } else { $item })
          Reward = (($texts | Where-Object { $_ -match ' X[\d.]+|^持續' }) -join '，') }
      }
      $fish = @(); $texts = @(); $claimButton = $null
    } elseif ($item.Type -eq $TEXT) { $texts += $item.Name }
  }
}
# 讀「2 / 4」（合約格）和「生效中的增益：4/4」，回傳 已用、上限
function Get-Slots($pattern) {
  foreach ($item in Get-Items) { if ($item.Type -eq $TEXT -and $item.Name -match $pattern) { return [int]$Matches[1], [int]$Matches[2] } }
  return 0, 0
}
function Find-Contract($key, $accepted) {
  $found = @(Get-Contracts | Where-Object { $_.Key -eq $key -and $_.Accepted -eq $accepted })
  if ($found.Count -ne 1) { Exit-With 3 "找到 $($found.Count) 張「$key」，沒有按" }
  return $found[0]
}

try {
  Open-Window

  if ($Accept) {
    $used, $limit = Get-Slots '^(\d+) / (\d+)$'
    if ($used -ge $limit) { Exit-With 4 "合約格滿了 $used/$limit" }
    $contract = Find-Contract $Accept $false
    if (-not $contract.Button.Enabled) { Exit-With 3 '現在不能接，可能還在冷卻' }
    Press-Button $contract.Button; Rest 600
    if (-not (Get-Contracts | Where-Object { $_.Key -eq $Accept -and $_.Accepted })) { Exit-With 1 "按了接取，但沒有接到「$Accept」" }
    Exit-With 0 "已接取 $Accept（$($contract.Reward)）"
  }
  if ($Claim) {
    $contract = Find-Contract $Claim $true
    $used, $limit = Get-Slots '：(\d+)/(\d+)$'
    # 滿了還領會跳出「選一個增益換掉」，這裡不替使用者決定
    if ($used -ge $limit) { Exit-With 4 "增益格滿了 $used/$limit，等空出來再領" }
    foreach ($f in $contract.Fish) {
      if ($f.Shiny -and -not $ShinyOk) { Exit-With 3 "要交 $($f.Name)，使用者同意才加 -ShinyOk" }
      if (($f.Mythic -or $f.Own -le $f.Need) -and -not $Force) { Exit-With 3 "$($f.Name) 有 $($f.Own) 隻、要交 $($f.Need) 隻，是神話魚或交完會剩 0 隻，沒有領" }
    }
    if (-not $contract.Button.Enabled) { Exit-With 3 '現在不能領，魚不夠或被鎖定' }
    $contract.Button.Invoke(); Rest 1800
    if (Get-Contracts | Where-Object { $_.Key -eq $Claim -and $_.Accepted }) { Exit-With 1 "按了領取，但「$Claim」還在" }
    Exit-With 0 "已領取 $($contract.Reward)，交出 $Claim"
  }
  if ($Reroll) {
    $refresh = @(Get-Items | Where-Object { $_.Type -eq $BUTTON -and $_.Name -match '^刷新' })[0]
    if (-not $refresh -or -not $refresh.Enabled) { Exit-With 3 '今天的免費刷新用完了' }
    $refresh.Invoke(); Rest 1500
    # 新的合約要等動畫跑完才會出現
    for ($w = 0; $w -lt 15 -and -not (Get-Contracts | Where-Object { -not $_.Accepted }); $w++) { Rest 400 }
  }
  $contracts, $contractLimit = Get-Slots '^(\d+) / (\d+)$'
  $buffs, $buffLimit = Get-Slots '：(\d+)/(\d+)$'
  Write-Output "合約格 $contracts/$contractLimit，增益格 $buffs/$buffLimit"
  foreach ($c in Get-Contracts) {
    $have = ($c.Fish | ForEach-Object { "$($_.Name) $($_.Own)/$($_.Need)$(if ($_.Mythic) { '（神話）' })" }) -join '、'
    Write-Output "$(if ($c.Accepted) { '已接' } else { '告示板' }) [$($c.Key)] $($c.Reward)｜有/要：$have｜$(Get-Status $c)"
  }
  Close-Window
  exit 0
} catch {
  $reason = $_.Exception.Message
  try { Close-Window } catch { }
  Stop-With 1 $reason
}

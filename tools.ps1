# Birb 常駐小工具的開關：看哪些在跑、打開、關掉。同一個不會重複開。
# 用法：tools.ps1               看狀態
#       tools.ps1 -Start 盯魚    打開（盯魚、補圖鑑、狂熱）
#       tools.ps1 -Stop 盯魚     關掉
# 結束代碼：0 成功、1 失敗
param([ValidateSet('盯魚', '補圖鑑', '狂熱')][string]$Start, [ValidateSet('盯魚', '補圖鑑', '狂熱')][string]$Stop)

$OutputEncoding = [Console]::OutputEncoding = [Text.Encoding]::UTF8
$FILES = [ordered]@{ '盯魚' = 'watch.js'; '補圖鑑' = 'gull-dex.js'; '狂熱' = 'auto-frenzy.ps1' }

function Get-Tool($name) {
  $path = (Join-Path $PSScriptRoot $FILES[$name]).Replace('\', '/')
  Get-CimInstance Win32_Process -Filter "Name='node.exe' OR Name='powershell.exe'" | Where-Object {
    $line = "$($_.CommandLine)".Replace('\', '/')
    # 只認真的在跑的那個，不算查詢用的（--list、-Check…）和外層呼叫它的殼
    $line -like "*$path*" -and $line -notmatch '--list|--plan|-Check|-Toggle|-SyncIcon|-Command' -and
    ($name -eq '狂熱') -eq ($_.Name -eq 'powershell.exe')
  } | Select-Object -First 1
}
function Sync-Icon { powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'auto-frenzy.ps1') -SyncIcon }

if ($Start) {
  $file = Join-Path $PSScriptRoot $FILES[$Start]
  if (Get-Tool $Start) { Write-Output "$Start 本來就在跑了"; exit 0 }
  if ($Start -eq '狂熱') {
    Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$file`""
  } else {
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Output '沒有安裝 Node.js'; exit 1 }
    $env:BIRB_NOTIFY = '1' # 盯魚有結果時跳視窗通知
    Start-Process node -WindowStyle Minimized -ArgumentList "`"$file`""
  }
  Start-Sleep 4
  if ($Start -eq '狂熱') { Sync-Icon }
  if (Get-Tool $Start) { Write-Output "$Start 已打開"; exit 0 }
  Write-Output "$Start 沒有開起來"; exit 1
}
if ($Stop) {
  $running = Get-Tool $Stop
  if (-not $running) { Write-Output "$Stop 本來就沒在跑"; exit 0 }
  Stop-Process -Id $running.ProcessId -Force
  Start-Sleep 1
  if ($Stop -eq '狂熱') { Sync-Icon }
  if (Get-Tool $Stop) { Write-Output "$Stop 關不掉"; exit 1 }
  Write-Output "$Stop 已關掉"; exit 0
}
foreach ($name in $FILES.Keys) {
  $running = Get-Tool $name
  Write-Output "${name}：$(if ($running) { "在跑（$($running.CreationDate.ToString('M/d HH:mm')) 開始）" } else { '沒在跑' })"
}

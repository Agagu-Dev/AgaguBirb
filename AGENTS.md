# Birb 小工具：Codex 操作手冊

使用者在玩 Steam 遊戲 Birb（繁體中文版、Windows）。這個資料夾有現成的工具，可以查釣到什麼魚、在背景操作遊戲。**直接跑下面的指令，不要自己另外寫程式，也不要說「我沒辦法操作遊戲」「我查不到」。**

第一次使用先做最下面的「第一次檢查」。

## 怎麼跑

- 先切到這個資料夾，再執行下面的指令。`.ps1` 一律這樣跑：

  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File .\ui.ps1
  ```

  下面為了好讀，只寫 `ui.ps1 …`，實際執行時前面都要補上 `powershell -NoProfile -ExecutionPolicy Bypass -File .\`。
- **所有 `.ps1` 都要在沙盒外執行**，請向使用者要求核准。在沙盒裡會看不到遊戲視窗，出現「遊戲沒開，或這個程式在沙盒裡看不到遊戲視窗」時，如果遊戲明明開著，就是這個原因。
- 遊戲要開著。被別的視窗蓋住、縮到最小都可以。全程不會動到滑鼠鍵盤，也不會讓遊戲跳到前面。
- 使用者說什麼就做到完，做完用繁體中文（台灣用語）講結果。不要叫使用者自己照步驟按。

## 使用者說什麼 → 跑什麼

| 使用者說 | 執行 |
|---|---|
| 釣到什麼了？圖鑑進度？今天有新的閃光嗎？ | `node .\report.js` |
| 月光海蛇釣到沒？某條魚有幾隻？ | `node .\report.js 月光海蛇` |
| 還缺哪些魚？ | `node .\gull-dex.js --list` |
| 幫我盯著，抓到叫我 | `tools.ps1 -Start 盯魚` |
| 讓海鷗自動補圖鑑 | `tools.ps1 -Start 補圖鑑` |
| 叫海鷗去釣某條魚 | 見「叫海鷗釣指定的魚」 |
| 幫我領增益、刷合約 | 照「給Codex的安裝說明.md」第四節做 |
| 開／關自動狂熱 | `tools.ps1 -Start 狂熱`／`tools.ps1 -Stop 狂熱` |
| 哪些工具在跑？ | `tools.ps1` |
| 停掉盯魚、停掉補圖鑑 | `tools.ps1 -Stop 盯魚`、`tools.ps1 -Stop 補圖鑑` |
| 其他要在遊戲裡按的事 | 見「背景操作遊戲」 |

`tools.ps1 -Start` 之後隔一分鐘再跑一次 `tools.ps1`，確認還在跑。如果不見了，是 Codex 結束時把它一起關掉，請使用者改成雙擊 `start-watch.bat`（盯魚）、`start-gull.bat`（補圖鑑）或桌面的「自動狂熱開關」。

## 查釣到什麼魚

- 資料來自遊戲存檔，只讀不寫。遊戲約 2～7 分鐘存一次，所以剛釣到的要等幾分鐘才查得到。報告第一行有存檔時間，回答時要一起講。
- `report.js` 會列出圖鑑進度、最後一隻閃光、Hook Memory 目標，以及**從上次查詢到現在**釣到哪些魚。第一次查只會記下數量，第二次開始才有比較。
- 「主角自己釣到的最後一隻閃光」是主角釣的，「最後一隻閃光」可能是海鷗釣的。
- 「盯魚」盯的是遊戲裡 Hook Memory 設定的目標魚，抓到會跳 Windows 視窗通知，然後自己結束。它不會叫醒 Codex，所以使用者來問的時候，再跑一次 `report.js` 回答。

## 背景操作遊戲

固定四步：**看、按、再看、回報**。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\ui.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\ui.ps1 -Press auto-fishing-btn
powershell -NoProfile -ExecutionPolicy Bypass -File .\ui.ps1 -Key q
powershell -NoProfile -ExecutionPolicy Bypass -File .\ui.ps1 -Shot
```

1. 第一行列出畫面上現在有的按鈕，中括號裡是代號。加 `-Match 海鷗` 只列相關的，加 `-All` 連文字一起列。
2. 第二行按按鈕，用代號最準。沒有代號（中括號是空的）就填完整的名字。
3. 第三行送一個英文字母按鍵，例如 Q 開「目標」視窗。
4. 第四行截圖存成 `screen.png`，文字看不出來時再用。遊戲縮到最小時截不到。
5. 按完**一定再列一次**，確認真的變了才能說完成。沒變就再試一次，還是沒變就老實說，不要連續亂按。
6. 開了面板，做完要關掉，按代號結尾是 `-close-btn` 的那顆。

常用的代號：

| 代號 | 用途 |
|---|---|
| `auto-fishing-btn` | 自動釣魚，按一下切換，名字會顯示開啟或關閉 |
| `parrot-auto-btn` | 鸚鵡自動戰鬥，按一下切換 |
| `quest-merchant-close-btn` | 關掉按 Q 開的視窗 |

其他按鈕先列出來再按，不要猜代號。開關類的先看現在是開還是關，已經是使用者要的狀態就不要按。

## 叫海鷗釣指定的魚

會自動換路線，並按遊戲裡的「使用最佳裝備」。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\gull-equip.ps1 -Fish 海鱔 -Mode shiny -Gull 1 -Route 大橋
```

- `-Mode shiny` 是閃光版，`normal` 是普通版。`-Gull` 是第幾隻海鷗，可以寫 `1,2`。
- `-Route` 是釣魚的地方，用 `node .\gull-dex.js --list` 查；沒列出來的魚就用 `大橋`，回報「釣不到」時再問使用者。
- 加 `-Show` 只看機率，不換裝。
- 「補圖鑑」開著時它會把海鷗換回去，所以要先 `tools.ps1 -Stop 補圖鑑`，並告訴使用者。

## 結束代碼（ui、contract、gull-equip 共用）

| 代碼 | 意思 | 怎麼辦 |
|---|---|---|
| 0 | 成功 | 再看一次畫面確認 |
| 2 | 使用者正在玩、遊戲沒開，或在沙盒裡 | 正在玩就等停手一分鐘再試 |
| 3 | 沒有按 | 照後面寫的原因處理 |
| 4 | 增益格或合約格滿了 | 不要硬領，告訴使用者 |
| 1 | 失敗 | 看原因，再試一次還是不行就告訴使用者 |

## 不可以做的事

- 不改存檔、不改遊戲檔、不裝模組，也不把存檔傳到網路上。
- 賣魚、捐魚、花錢、放棄合約、重生，以及交出閃光魚或神話魚，都要**先問使用者**。`ui.ps1` 會擋下這類按鈕，使用者同意那一次才加 `-Force`。
- **不要自動領增益**，使用者開口才領。
- 不要關掉遊戲視窗。
- 沒有實際跑過、沒有看到結果，不要說「完成」。
- 改 `.ps1` 檔時要保留「UTF-8 有 BOM」，不然中文會變亂碼。

## 第一次檢查

照順序做，每一項都要看到右邊的結果，最後把結果列給使用者看。有一項不對就先停下來解決。

| 執行 | 應該看到 |
|---|---|
| `node -v` | 版本號。沒有就問使用者，同意後從 Node.js 官網裝 LTS 版 |
| `node .\report.js` | 圖鑑數字，跟使用者在遊戲裡看到的一樣（可能差幾分鐘） |
| `ui.ps1 -Match auto` | 列出 `auto-fishing-btn`，還有現在是開啟或關閉。遊戲裡還沒解鎖自動釣魚就不會有 |
| `ui.ps1 -Key q`，再 `ui.ps1 -Match quest-merchant` | 出現 `quest-merchant-close-btn`，代表背景按鍵有效 |
| `ui.ps1 -Press quest-merchant-close-btn` | 已按「關閉」 |
| `contract.ps1` | 列出合約格、增益格和每張合約。還沒解鎖魚類合約就跳過 |
| `tools.ps1` | 三個工具各自的狀態 |

「自動狂熱」的桌面開關，以及各工具更細的說明，在「給Codex的安裝說明.md」。

這套是在另一台電腦的 Birb v0.12.0 上測過的，遊戲改版後代號可能會變。

# Birb 小工具

Steam 遊戲 [Birb](https://store.steampowered.com/app/4364930) 的 Windows 小工具，互相獨立，可以只用一個。不改遊戲、不改存檔、不連網。

- **盯魚**：每分鐘讀一次存檔，抓到 Hook Memory 的目標魚，或魚類合約材料湊齊時，跳視窗通知。
- **海鷗補圖鑑**：找出圖鑑還缺的魚，自動叫海鷗去釣，換好路線和最佳裝備，釣到就換下一種。
- **自動領增益**：合約材料齊了、增益格有空，就自動領閃光機率和罕見以上機率。
- **自動狂熱**：海鷗的狂熱冷卻好就自動按一次，桌面有開關，圖示會跟著開／關換。

## 安裝

```powershell
git clone https://github.com/Agagu-Dev/AgaguBirb.git
```

**交給 Codex 裝**：在拉下來的資料夾開 Codex，跟它說：

> 讀「給Codex的安裝說明.md」，照著幫我裝好並檢查。

**自己裝**：

1. 雙擊 `install.bat`，桌面會出現「自動狂熱開關」。
2. 雙擊桌面的「自動狂熱開關」就能開或關。
3. 其他工具要先安裝 [Node.js](https://nodejs.org/) LTS 版。
4. 補圖鑑：雙擊 `start-gull.bat`，視窗不要關，關掉就停止。
5. 自動領增益：先在遊戲裡接一張合約並按「固定」，再雙擊 `start-contract.bat`，視窗不要關。
6. 盯魚：雙擊 `start-watch.bat`，視窗不要關。

在 Birb v0.12.0 上寫的，遊戲改版後可能要調整。

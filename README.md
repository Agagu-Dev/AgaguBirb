# Birb 小工具

Steam 遊戲 [Birb](https://store.steampowered.com/app/4364930) 的兩個 Windows 小工具，互相獨立，可以只用一個。不改遊戲、不改存檔、不連網。

- **盯魚**：每分鐘讀一次存檔，抓到 Hook Memory 的目標魚，或魚類合約材料湊齊時，跳視窗通知。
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
3. 要盯魚的話，先安裝 [Node.js](https://nodejs.org/) LTS 版，再雙擊 `start-watch.bat`，視窗不要關。

在 Birb v0.12.0 上寫的，遊戲改版後可能要調整。

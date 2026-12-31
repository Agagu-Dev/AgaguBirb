// 讀 Birb 存檔的共用程式，只讀不寫。watch.js 和 gull-dex.js 都用這份。
const fs = require('fs');
const path = require('path');

const SAVE_DIR = process.env.BIRB_SAVE_DIR
  || path.join(process.env.LOCALAPPDATA, 'com.birb.game/EBWebView/Default/Local Storage/leveldb');

// 存檔是 LevelDB log：每 32KB 一個區塊，每段前面有 7 bytes 標頭，要拿掉才是完整文字
function deframe(buf) {
  const parts = [];
  for (let block = 0; block < buf.length; block += 32768) {
    const end = Math.min(block + 32768, buf.length);
    let at = block;
    while (at + 7 <= end) {
      const size = buf.readUInt16LE(at + 4);
      const type = buf[at + 6];
      if (type < 1 || type > 4 || at + 7 + size > end) break;
      parts.push(buf.subarray(at + 7, at + 7 + size));
      at += 7 + size;
    }
  }
  return Buffer.concat(parts).toString('latin1').replace(/\0/g, '');
}

// 從文字裡取出某個鍵的陣列；取不到或不完整就回傳 null
function readArray(text, key) {
  const start = text.indexOf(`"${key}":[`);
  if (start < 0) return null;
  const from = start + key.length + 3;
  let depth = 0;
  let inString = false;
  for (let i = from; i < text.length; i++) {
    const c = text[i];
    if (inString) {
      if (c === '\\') i++;
      else if (c === '"') inString = false;
    } else if (c === '"') inString = true;
    else if (c === '[' || c === '{') depth++;
    else if ((c === ']' || c === '}') && --depth === 0) {
      try { return JSON.parse(text.slice(from, i + 1)); } catch { return null; }
    }
  }
  return null;
}

// 把每個 .log 檔拆成一筆一筆的存檔文字，回傳 [{ total, part, seagull }]。
// 海鷗的資料寫在釣魚資料前面，所以另外切出來
function readSaves(dir = SAVE_DIR) {
  const saves = [];
  for (const f of fs.readdirSync(dir)) {
    if (!f.endsWith('.log')) continue;
    const text = deframe(fs.readFileSync(path.join(dir, f)));
    const hits = [...text.matchAll(/"totalFishCaught":(\d+)/g)];
    hits.forEach((h, i) => {
      const before = text.slice(i ? hits[i - 1].index : 0, h.index);
      const gulls = before.lastIndexOf('"seagull":{');
      saves.push({
        total: Number(h[1]),
        part: text.slice(h.index, i + 1 < hits.length ? hits[i + 1].index : text.length),
        seagull: gulls < 0 ? '' : before.slice(gulls),
      });
    });
  }
  return saves;
}

module.exports = { SAVE_DIR, readArray, readSaves };

// Birb 盯魚：定時「只讀」存檔，目標魚抓到、或合約材料湊齊時就結束並印出結果。
// 不寫入遊戲資料夾、不連網、不碰遊戲程式。只需要 Node.js，不用安裝任何套件。
//
// 用法：node watch.js [存檔資料夾] [間隔秒數] [幾次沒更新算停住]
// 可用環境變數：
//   BIRB_TARGET  目標魚代號；不填就用遊戲裡 Hook Memory 目前設定的那隻
//   BIRB_NOTIFY  設成 1 時，結束前跳出 Windows 通知視窗
//   BIRB_STATUS  狀態檔位置，預設是同資料夾的 status.json
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

let target = process.env.BIRB_TARGET || null; // 沒指定的話，第一次讀到存檔時決定
const DIR = process.argv[2] ||
  path.join(process.env.LOCALAPPDATA, 'com.birb.game/EBWebView/Default/Local Storage/leveldb');
const INTERVAL = Number(process.argv[3] || 60) * 1000;
const STALL_POLLS = Number(process.argv[4] || 45); // 遊戲約 2～7 分鐘存一次，45 分鐘沒更新才算停住
const STATUS = process.env.BIRB_STATUS || path.join(__dirname, 'status.json');

const MESSAGES = {
  CAUGHT: '抓到目標魚了！',
  CAUGHT_SHINY: '抓到閃光目標魚了！',
  CAUGHT_BY_RESET: 'Hook Memory 歸零，應該抓到過目標魚，請進遊戲確認。',
  TARGET_CHANGED: 'Hook Memory 的目標被換掉或清除了。',
  NO_TARGET: '遊戲裡還沒設定 Hook Memory 的目標魚，設定好再重新執行。',
  CONTRACT_READY: '有一份魚類合約的材料湊齊了，可以領取。',
  PLAYER_STOPPED: '主角停止釣魚了（海鷗還在釣），請確認自動釣魚有沒有開。',
  STALLED: '存檔很久沒更新，遊戲可能關閉或停住了。',
  READ_ERROR: '連續讀不到存檔，請檢查存檔位置。',
};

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

// 讀出最新的一筆存檔（總釣魚數最大的那筆）；剛換檔時可能還沒有資料，回傳 null
function readSnapshot() {
  let best = null;
  for (const f of fs.readdirSync(DIR)) {
    if (!f.endsWith('.log')) continue;
    const text = deframe(fs.readFileSync(path.join(DIR, f)));
    const hits = [...text.matchAll(/"totalFishCaught":(\d+)/g)];
    hits.forEach((h, i) => {
      const total = Number(h[1]);
      if (best && total < best.total) return;
      const part = text.slice(h.index, i + 1 < hits.length ? hits[i + 1].index : text.length);
      const mem = part.match(/"memoryTargetId":(?:"([a-z0-9_]+)"|null),"memoryMisses":(\d+)/);
      const inventory = readArray(part, 'fishInventory');
      if (!mem || !inventory) return; // 還沒寫完整的存檔，等下一次
      const count = new Map(inventory.map((x) => [x.fishId, Number(x.count) || 0]));
      const locked = new Set(readArray(part, 'lockedFish') || []);
      const contracts = (readArray(part, 'acceptedContracts') || []).map((c) => ({
        id: c.id,
        reward: `${c.reward?.buffType} +${Math.round((c.reward?.value || 0) * 100)}%`,
        ready: (c.requirements || []).every((r) => {
          const id = r.shiny ? `${r.fishId}__shiny` : r.fishId;
          return !locked.has(id) && (count.get(id) || 0) >= r.count;
        }),
      }));
      const wanted = target || mem[1];
      // 每次沒抓到加的倍率，看遊戲裡鏡片的升級
      const step = /"lensCrafted":true/.test(part)
        ? 0.0002 + 0.00002 * Number(part.match(/"lensPolish":(\d+)/)?.[1] || 0) : 0.0001;
      best = {
        total,
        target: mem[1] || null,
        misses: Number(mem[2]),
        hookMemory: `x${(1 + Number(mem[2]) * step).toFixed(2)}`,
        owned: count.get(wanted) || 0,
        ownedShiny: count.get(`${wanted}__shiny`) || 0,
        contracts,
      };
    });
  }
  return best;
}

function judge(prev, now) {
  // 第一次讀到時，本來就有的魚不算剛抓到
  if (now.ownedShiny > (prev ? prev.ownedShiny : now.ownedShiny)) return 'CAUGHT_SHINY';
  if (now.owned > (prev ? prev.owned : now.owned)) return 'CAUGHT';
  if (!target) return 'NO_TARGET';
  if (now.target !== target) return 'TARGET_CHANGED';
  if (prev && now.misses < prev.misses) return 'CAUGHT_BY_RESET';
  // 只通知「剛湊齊」的合約；一開始就齊的可能是故意留著
  if (prev && now.contracts.some((c) => c.ready &&
    prev.contracts.some((p) => p.id === c.id && !p.ready))) return 'CONTRACT_READY';
  return null;
}

let prev = null;
let idle = 0;
let stuck = 0; // 總數有增加、Hook Memory 卻沒動，連續幾次
let errors = 0;

function finish(result, snap) {
  console.log(JSON.stringify({
    result, message: MESSAGES[result], time: new Date().toLocaleString('zh-TW'), snap, prev,
  }));
  if (process.env.BIRB_NOTIFY === '1') {
    const seconds = Number(process.env.BIRB_NOTIFY_SECONDS || 0); // 0 = 一直顯示到按確定
    spawnSync('powershell', ['-NoProfile', '-Command',
      `[void](New-Object -ComObject WScript.Shell).Popup('${MESSAGES[result]}', ${seconds}, 'Birb 盯魚', 4160)`]);
  }
  process.exit(0);
}

function poll() {
  let now = null;
  try {
    now = readSnapshot();
    errors = 0;
  } catch (e) {
    if (++errors >= 10) { console.error(e); finish('READ_ERROR', null); }
  }
  if (now && (!prev || now.total > prev.total)) {
    if (!target && now.target) {
      target = now.target;
      console.log(`開始盯：${target}`);
    }
    const result = judge(prev, now);
    if (result) finish(result, now);
    // 總數包含海鷗釣的，主角停了也會增加，所以要另外看 Hook Memory
    stuck = prev && now.misses === prev.misses ? stuck + 1 : 0;
    if (stuck >= 3) finish('PLAYER_STOPPED', now);
    prev = now;
    idle = 0;
  } else if (++idle >= STALL_POLLS) {
    finish('STALLED', now);
  }
  fs.writeFileSync(STATUS, JSON.stringify({
    checkedAt: new Date().toLocaleString('zh-TW'),
    latest: prev,
    idlePolls: idle,
  }, null, 2));
  setTimeout(poll, INTERVAL);
}
poll();

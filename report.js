// Birb 釣魚報告：回答「釣到什麼了」「某條魚釣到沒」。只讀存檔，不碰遊戲。
// 遊戲約 2～7 分鐘存一次，所以結果會晚幾分鐘。
//
// 用法：node report.js            圖鑑進度、最後的閃光、今天新解鎖、跟上次查詢比多了什麼
//       node report.js 月光海蛇   查一種魚有沒有解鎖、有幾隻
const fs = require('fs');
const path = require('path');
const { SAVE_DIR, readArray, readSaves } = require('./save');
const { fish: FISH } = require('./fish.json');

const LAST = path.join(__dirname, 'report-last.json');
const LOG = path.join(__dirname, 'gull-dex.log');
const BY_ID = new Map(FISH.map((f) => [f.id, f]));
const time = (ms) => new Date(Number(ms)).toLocaleString('zh-TW');
const nameOf = (id) => {
  const base = id.replace(/__shiny$/, '');
  return `${id.endsWith('__shiny') ? '閃光' : ''}${BY_ID.get(base)?.name || base}`;
};

// 最後釣到的閃光：[魚, 時間]。最新一筆存檔可能還沒寫完，所以往前找到有寫時間的那一筆
function readShiny(saves) {
  for (const { part } of [...saves].sort((a, b) => b.total - a.total)) {
    const id = (key) => part.match(new RegExp(`"${key}":"(\\w+)"`))?.[1];
    // 每隻海鷗也各有一個同名的時間，後面緊接著主角時間的那個才是整體的
    const at = part.match(/"lastShinyFishCaughtAt":(\d+)[^,]*,"lastPlayerShinyFishCaughtAt":(\d+)/);
    if (at) return { last: [id('lastShinyFishCaughtId'), at[1]], mine: [id('lastPlayerShinyFishCaughtId'), at[2]] };
  }
  return null;
}

function readState() {
  let best = null;
  const saves = readSaves();
  const logs = fs.readdirSync(SAVE_DIR).filter((f) => f.endsWith('.log'));
  const savedAt = Math.max(0, ...logs.map((f) => fs.statSync(path.join(SAVE_DIR, f)).mtimeMs));
  for (const { total, part } of saves) {
    if (best && total < best.total) continue;
    const inventory = readArray(part, 'fishInventory');
    const fish = readArray(part, 'discoveredFish');
    const shiny = readArray(part, 'discoveredShinyFish');
    if (!inventory || !fish || !shiny) continue; // 還沒寫完整的存檔
    const find = (key) => part.match(new RegExp(`"${key}":"?([\\w.]+)`))?.[1];
    best = {
      total,
      savedAt,
      count: Object.fromEntries(inventory.map((x) => [x.fishId, Number(x.count) || 0])),
      fish,
      shiny,
      target: find('memoryTargetId'),
      misses: find('memoryMisses'),
    };
  }
  if (best) best.shinyCatch = readShiny(saves);
  return best;
}

// 兩次查詢之間多了什麼；隻數變少是賣掉或交合約，不列
function compare(before, now) {
  const added = Object.entries(now.count).map(([id, n]) => [id, n - (before.count[id] || 0)]).filter(([, n]) => n > 0).sort((a, b) => b[1] - a[1]);
  return {
    shiny: added.filter(([id]) => id.endsWith('__shiny')),
    normal: added.filter(([id]) => !id.endsWith('__shiny')),
    newFish: now.fish.filter((id) => !before.fish.includes(id)),
    newShiny: now.shiny.filter((id) => !before.shiny.includes(id)),
  };
}

function findFish(text) {
  const word = text.replace(/^閃光/, '');
  const exact = FISH.filter((f) => f.name === word);
  return exact.length ? exact : FISH.filter((f) => f.name.includes(word));
}

module.exports = { compare, findFish, nameOf, readShiny };
if (require.main !== module) return;

const now = readState();
if (!now) { console.log('還沒讀到完整存檔，讓遊戲開著，過幾分鐘再試。'); process.exit(1); }
console.log(`存檔時間 ${time(now.savedAt)}（之後釣到的還看不到）`);

const word = process.argv.slice(2).join('').trim();
if (word) {
  const found = findFish(word);
  if (!found.length) console.log(`沒有叫「${word}」的魚，名字要跟遊戲圖鑑一樣。`);
  for (const f of found.slice(0, 10)) {
    const line = (label, unlocked, own) => `${label}${unlocked ? '已解鎖' : '還沒釣到'}，現在有 ${own || 0} 隻`;
    console.log(`${f.name}：${line('普通版', now.fish.includes(f.id), now.count[f.id])}；${line('閃光版', now.shiny.includes(f.id), now.count[`${f.id}__shiny`])}`);
  }
  process.exit(0);
}

console.log(`圖鑑：普通 ${now.fish.length}/${FISH.length}，閃光 ${now.shiny.length}/${FISH.length}`);
if (now.target) console.log(`主角的 Hook Memory 目標：${nameOf(now.target)}，已經釣了 ${now.misses} 隻別的魚`);
if (!now.shinyCatch) console.log('最後一隻閃光：存檔裡還讀不到，過幾分鐘再查');
else {
  const { last, mine } = now.shinyCatch;
  if (last[0]) console.log(`最後一隻閃光（含海鷗）：${nameOf(last[0])}，${time(last[1])}`);
  if (mine[0]) console.log(`主角自己釣到的最後一隻閃光：${nameOf(mine[0])}，${time(mine[1])}`);
}

// 補圖鑑開著時才有這些紀錄
if (fs.existsSync(LOG)) {
  const lines = fs.readFileSync(LOG, 'utf8').split('\n');
  // 日期後面的空白有時是特殊的窄空白，所以只比日期那一段
  const date = new Date().toLocaleDateString('zh-TW');
  const today = lines.filter((l) => l.split(/\s/)[0] === date && l.includes('新解鎖'));
  console.log(`今天補圖鑑記錄到的新解鎖 ${today.length} 種${today.length ? `：${today.map((l) => l.replace(/^.*?新解鎖(閃光)?：/, '$1').replace(/（.*/, '')).join('、')}` : ''}`);
  for (const gulls of ['1', '1,2', '3']) {
    const start = lines.map((l) => l.includes('開始補圖鑑')).lastIndexOf(true);
    const job = lines.slice(start).filter((l) => l.includes(`海鷗 ${gulls} →`)).pop();
    if (job) console.log(`海鷗 ${gulls} 號最近的目標：${job.match(/→ (.+?)：/)[1]}`);
  }
}

let before = null;
try { before = JSON.parse(fs.readFileSync(LAST, 'utf8')); } catch { /* 第一次查 */ }
if (!before) console.log('第一次查，已經記下現在的數量，下次再查就會列出這段時間釣到什麼。');
else if (before.total === now.total) console.log(`跟上次查詢（${time(before.savedAt)} 的存檔）是同一份存檔，還沒有新資料。`);
else {
  const diff = compare(before, now);
  const list = (items, most) => `${items.slice(0, most).map(([id, n]) => `${nameOf(id)} ${n} 隻`).join('、')}${items.length > most ? `…共 ${items.length} 種` : ''}`;
  console.log(`\n從 ${time(before.savedAt)} 到現在：`);
  console.log(`  圖鑑新解鎖：${[...diff.newFish.map(nameOf), ...diff.newShiny.map((id) => nameOf(`${id}__shiny`))].join('、') || '沒有'}`);
  console.log(`  釣到的閃光：${diff.shiny.length ? list(diff.shiny, 30) : '沒有'}`);
  console.log(`  釣到最多的：${diff.normal.length ? list(diff.normal, 10) : '沒有'}`);
}
const { total, savedAt, count, fish, shiny } = now;
fs.writeFileSync(LAST, JSON.stringify({ total, savedAt, count, fish, shiny }));

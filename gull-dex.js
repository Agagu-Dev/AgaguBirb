// Birb 海鷗補圖鑑：只讀存檔找出圖鑑缺的魚，叫海鷗去釣，釣到就自動換下一種。
// 換裝是按遊戲圖鑑裡的「使用最佳裝備」（gull-equip.ps1），不改遊戲、不改存檔、不買東西。
//
// 用法：node gull-dex.js          開始自動補
//       node gull-dex.js --list   只列出缺哪些魚，不碰遊戲
//       node gull-dex.js --plan   只列出海鷗接下來會先釣哪些，不碰遊戲
//       node gull-dex.js --target 建議主角（Hook Memory）先釣哪些，由簡單到難，不碰遊戲
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const { readArray, readSaves } = require('./save');
const { fish: FISH, rods: RODS } = require('./fish.json');

const POLL_MS = 60000;
const MAX_FAILS = 5;
const RETRY_MS = 6 * 3600 * 1000; // 現在釣不到的魚，6 小時後再試
const RANK = { common: 0, uncommon: 1, rare: 2, epic: 3, legendary: 4, mythic: 5 };
const HOOKS = { hook_cursed: ['common', 3], hook_bronze: ['uncommon', 2], hook_iron: ['rare', 2.5], hook_gold: ['epic', 3], hook_diamond: ['legendary', 4] };
const GULL_FLOORS = [1, 2, 4, 6];
const LOG = path.join(__dirname, 'gull-dex.log');

// 海鷗要去的路線；海鷗去不了的地方回傳 null
function routeOf(f) {
  if (f.only) return f.only;
  if (f.place) return null;
  if (f.floor) return GULL_FLOORS.includes(f.floor) ? `第 ${f.floor} 層` : null;
  return '大橋';
}

// 最新一筆存檔裡需要的部分；剛換檔還沒資料時回傳 null
function readState() {
  let best = null;
  for (const { total, part, seagull } of readSaves()) {
    if (best && total < best.total) continue;
    const fish = readArray(part, 'discoveredFish');
    const shiny = readArray(part, 'discoveredShinyFish');
    const gulls = readArray(seagull, 'gulls');
    if (!fish || !shiny || !gulls) continue; // 還沒寫完整的存檔，等下一次
    best = {
      total,
      fish: new Set(fish),
      shiny: new Set(shiny),
      gulls,
      migration: Number(seagull.match(/"migrationCount":(\d+)/)?.[1] || 0),
      tiers: (readArray(part, 'ownedRods') || []).map((id) => RODS[id] ?? 0),
      hooks: readArray(part, 'unlockedHooks') || [],
      baits: (readArray(part, 'baitInventory') || []).filter((b) => b.count > 0).map((b) => b.baitId),
    };
  }
  return best;
}

// 粗估每釣一次是這條魚的機率，只用來排先後；真正的機率和裝備以遊戲畫面為準
function estimate(f, state, minRank) {
  // 鳥巢河除了專屬的魚，也會釣到所有河流魚
  const near = f.only ? (x) => x.type === f.type : (x) => routeOf(x) === routeOf(f) && x.type === f.type;
  const pool = FISH.filter((x) => near(x) && RANK[x.rarity] >= minRank);
  const boost = Math.max(1, ...Object.entries(HOOKS)
    .filter(([id, [rarity]]) => rarity === f.rarity && state.hooks.includes(id)).map(([, [, times]]) => times));
  let best = 0;
  for (const tier of new Set(state.tiers.length ? state.tiers : [0])) {
    // 遠征魚看稀有度要求釣竿階級，其他的魚看自己的 minTier
    const blocked = (x) => (x.floor ? tier < Math.min(8, RANK[x.rarity] * 2) : x.minTier > tier + 1);
    const weight = (x) => (blocked(x) ? 0 : x.weight * (x.minTier > tier ? 0.15 : 1)
      * (x.rarity === 'common' ? 1 : 5) * (x.rarity === f.rarity ? boost : 1));
    const sum = pool.reduce((total, x) => total + weight(x), 0);
    if (sum) best = Math.max(best, weight(f) / sum);
  }
  if (f.rarity === 'common') best *= 0.4; // 海鷗會重抽低稀有度的魚
  const hasBait = f.floor || state.baits.some((id) => id.replace(/^shiny_/, '').replace(/^bait_/, '').startsWith(f.type.slice(0, 4)));
  return hasBait ? best : best / 12;
}

// 缺的魚由好釣到難釣排；普通版沒有的先釣普通版，閃光版大約再乘 1/200
function rankMissing(state, minRank) {
  return FISH.filter((f) => routeOf(f) && RANK[f.rarity] >= minRank && !state.shiny.has(f.id))
    .map((f) => {
      const mode = state.fish.has(f.id) ? 'shiny' : 'normal';
      return { ...f, mode, score: estimate(f, state, minRank) * (mode === 'shiny' ? 1 / 200 : 1) };
    })
    .filter((f) => f.score > 0)
    .sort((a, b) => b.score - a.score);
}

// 主角自己釣時，缺的魚由好釣到難釣排，第 10 層和礦山也算進去。同一個釣點的魚一起比
function rankForPlayer(state) {
  const spot = (f) => f.place || (f.only ? f.only : `${routeOf(f)}/${f.floor ? '' : f.type}`);
  const deep = (f) => f.floor || f.place === '第 10 層';
  const tier = Math.max(0, ...state.tiers);
  const odds = (f) => {
    const usable = (x) => (deep(x) ? tier >= Math.min(8, RANK[x.rarity] * 2) : (x.minTier || 0) <= tier + 1);
    if (!usable(f)) return 0;
    const pool = FISH.filter((x) => spot(x) === spot(f) && usable(x));
    return f.weight / pool.reduce((sum, x) => sum + x.weight, 0);
  };
  return FISH.filter((f) => !state.shiny.has(f.id)).map((f) => {
    const mode = state.fish.has(f.id) ? 'shiny' : 'normal';
    return { ...f, mode, where: f.place || routeOf(f), odds: odds(f), score: odds(f) * (mode === 'shiny' ? 1 / 200 : 1) };
  }).sort((a, b) => b.score - a.score);
}

const isDone = (job, state) => (job.mode === 'shiny' ? state.shiny : state.fish).has(job.id) || state.shiny.has(job.id);

// 第 3 隻海鷗是「專家」，只釣稀有以上，所以自己一組
function gullGroups(state) {
  const groups = [{ gulls: state.migration >= 3 ? '1,2' : '1', minRank: 0 }];
  if (state.migration >= 30) groups.push({ gulls: '3', minRank: RANK.rare });
  return groups;
}

// 挑下一種：跳過暫時釣不到的，也盡量不要跟另一組重複
function pickNext(state, minRank, skipped, busyId) {
  const open = rankMissing(state, minRank).filter((f) => !skipped.has(`${f.id}/${f.mode}`));
  return open.find((f) => f.id !== busyId) || open[0] || null;
}

module.exports = { routeOf, estimate, rankMissing, isDone, gullGroups, pickNext, rankForPlayer, FISH };
if (require.main !== module) return;

const label = (f) => `${f.name}${f.mode === 'shiny' ? '（閃光）' : ''}`;
function say(message) {
  const line = `${new Date().toLocaleString('zh-TW')} ${message}`;
  console.log(line);
  fs.appendFileSync(LOG, `${line}\n`);
}
function finish(code, message) {
  say(`${code} ${message}`);
  const script = `[void](New-Object -ComObject WScript.Shell).Popup('${message.replace(/'/g, "''")}', 0, 'Birb 海鷗補圖鑑', 4160)`;
  spawnSync('powershell', ['-NoProfile', '-EncodedCommand', Buffer.from(script, 'utf16le').toString('base64')], { windowsHide: true });
  process.exit(code === 'DEX_DONE' ? 0 : 1);
}

if (process.argv.includes('--list') || process.argv.includes('--plan') || process.argv.includes('--target')) {
  const state = readState();
  if (!state) { console.log('還沒讀到完整存檔，讓遊戲開著，過幾分鐘再試。'); process.exit(1); }
  console.log(`普通 ${state.fish.size}/${FISH.length}，閃光 ${state.shiny.size}/${FISH.length}，海鷗 ${gullGroups(state).map((g) => g.gulls).join(',').split(',').length} 隻`);
  if (process.argv.includes('--target')) {
    const all = rankForPlayer(state);
    const can = all.filter((f) => f.score > 0);
    const line = (f) => `  ${label(f)}：${f.where}，${{ common: '普通', uncommon: '罕見', rare: '稀有', epic: '史詩', legendary: '傳說', mythic: '神話' }[f.rarity]}，這個釣點基礎機率約 1/${Math.max(1, Math.round(1 / f.odds)).toLocaleString('en-US')}`;
    console.log(`\n主角先釣（由簡單到難，去不了的地方就選下一隻）：\n${can.slice(0, 10).map(line).join('\n')}`);
    console.log(`\n最難的，留到最後，先不要設成目標：\n${can.slice(-5).reverse().map(line).join('\n')}`);
    if (can.length < all.length) console.log(`\n還有 ${all.length - can.length} 種要更好的釣竿才釣得到。`);
    console.log('\n基礎機率沒算裝備和加成，只用來比哪隻比較簡單；閃光版要再乘上閃光機率。');
  } else if (process.argv.includes('--plan')) {
    for (const g of gullGroups(state)) {
      console.log(`\n海鷗 ${g.gulls} 接下來：\n  ${rankMissing(state, g.minRank).slice(0, 10).map((f) => `${label(f)} ${routeOf(f)}`).join('\n  ')}`);
    }
  } else {
    for (const [title, have] of [['缺普通版', state.fish], ['缺閃光版', state.shiny]]) {
      const missing = FISH.filter((f) => !have.has(f.id));
      const places = {};
      for (const f of missing) (places[routeOf(f) ? `海鷗可釣・${routeOf(f)}` : `要主角自己釣・${f.place}`] ??= []).push(f.name);
      console.log(`\n${title} ${missing.length} 種`);
      for (const [place, names] of Object.entries(places)) console.log(`  ${place}（${names.length}）：${names.join('、')}`);
    }
  }
  process.exit(0);
}

// 結束代碼：0 換好了、2 現在不能動（遊戲沒開或正在玩）、3 這條魚現在釣不到、其他是失敗
function equip(job, gulls) {
  const run = spawnSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(__dirname, 'gull-equip.ps1'),
    '-Fish', job.name, '-Mode', job.mode, '-Gull', gulls, '-Route', routeOf(job)], { encoding: 'utf8', timeout: 90000, windowsHide: true });
  const lines = `${run.stdout || ''}${run.stderr || ''}`.split(/\r?\n/).filter(Boolean);
  return { code: run.status, text: lines.join('；').slice(0, 400) };
}

const jobs = {}; // 每組海鷗目前在釣的
const skipped = new Map();
let known = null;
let fails = 0;
let lastWait = '';

function assign(group, state) {
  const other = Object.entries(jobs).find(([gulls]) => gulls !== group.gulls)?.[1];
  for (let tries = 0; tries < 4; tries++) {
    const next = pickNext(state, group.minRank, skipped, other?.id);
    if (!next) return;
    const result = equip(next, group.gulls);
    if (result.code === 0) {
      fails = 0;
      lastWait = '';
      jobs[group.gulls] = { ...next, hadBait: false, savedAt: state.total };
      say(`海鷗 ${group.gulls} → ${label(next)}：${result.text}`);
      return;
    }
    if (result.code === 2) {
      if (lastWait !== result.text) say(`WAIT ${result.text}`);
      lastWait = result.text;
      return;
    }
    if (result.code !== 3) {
      say(`RETRY ${label(next)}：${result.text}`);
      if (++fails >= MAX_FAILS) finish('DEX_FAILED', `連續 ${fails} 次換裝失敗，已停止。詳細原因在 gull-dex.log。`);
      return;
    }
    skipped.set(`${next.id}/${next.mode}`, Date.now());
    say(`SKIP ${label(next)} 現在釣不到：${result.text}`);
  }
}

// 魚餌用完時海鷗會空手釣，重新換一次裝備，讓遊戲挑還有的
function outOfBait(group, state) {
  const job = jobs[group.gulls];
  if (state.total <= job.savedAt) return false;
  const has = group.gulls.split(',').some((n) => state.gulls[n - 1]?.equippedBaitId);
  if (has) job.hadBait = true;
  return job.hadBait && !has;
}

function step() {
  const state = readState();
  if (!state) return;
  if (known) {
    for (const [key, title] of [['fish', '新解鎖'], ['shiny', '新解鎖閃光']]) {
      for (const id of state[key]) if (!known[key].has(id)) say(`${title}：${FISH.find((f) => f.id === id)?.name || id}（${state[key].size}/${FISH.length}）`);
    }
  }
  known = state;
  for (const [key, at] of skipped) if (Date.now() - at > RETRY_MS) skipped.delete(key);
  if (!rankMissing(state, 0).length && !FISH.some((f) => routeOf(f) && !state.shiny.has(f.id))) finish('DEX_DONE', '海鷗能釣的魚，普通和閃光都補齊了！');
  for (const group of gullGroups(state)) {
    const job = jobs[group.gulls];
    if (job && !isDone(job, state)) {
      if (!outOfBait(group, state)) continue;
      say(`魚餌用完了：${label(job)}，重新換裝`);
    }
    assign(group, state);
  }
}

say('開始補圖鑑，視窗不要關；要停就把視窗關掉。');
let errors = 0;
function loop() {
  try {
    step();
    errors = 0;
  } catch (error) {
    if (++errors >= 10) finish('DEX_FAILED', `連續讀不到存檔：${error.message}`);
  }
  setTimeout(loop, POLL_MS);
}
loop();

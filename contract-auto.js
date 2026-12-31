// Birb 自動領增益：只讀存檔看合約，想要的增益材料齊了、增益格有空就自動領；告示板上馬上能領的也先接下來。
// 按按鈕的部分在 contract.ps1。不會放棄合約、不會刷新、不會花莫內塔幣，也不會換掉生效中的增益。
//
// 用法：node contract-auto.js          開始自動領
//       node contract-auto.js --plan   只看現在會做什麼，不碰遊戲
// 設定（可省略）：同資料夾的 contract-settings.json
//   { "want": ["shiny_chance_mult", "fishing_luck_mult"], "shinyOk": false }
//   want 是想要的增益，前面的優先；shinyOk 是可不可以自動交出閃光魚
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const { readArray, readSaves } = require('./save');
const { fish: FISH } = require('./fish.json');

const POLL_MS = 60000;
const MAX_FAILS = 5;
const LOG = path.join(__dirname, 'contract-auto.log');
const SETTINGS = path.join(__dirname, 'contract-settings.json');
const BY_ID = new Map(FISH.map((f) => [f.id, f]));
const BUFFS = {
  shiny_chance_mult: '閃光機率', fishing_luck_mult: '罕見以上機率', reel_speed_mult: '釣魚速度', xp_mult: '莫內塔幣', expedition_skill_point_mult: '技能點',
};

function readSettings() {
  const defaults = { want: ['shiny_chance_mult', 'fishing_luck_mult'], shinyOk: false };
  return fs.existsSync(SETTINGS) ? { ...defaults, ...JSON.parse(fs.readFileSync(SETTINGS, 'utf8')) } : defaults;
}

// 最新一筆存檔的合約、增益和魚；還沒寫完整就回傳 null
function readState() {
  let best = null;
  for (const { total, part } of readSaves()) {
    if (best && total < best.total) continue;
    const accepted = readArray(part, 'acceptedContracts');
    const inventory = readArray(part, 'fishInventory');
    if (!accepted || !inventory) continue;
    const from = part.indexOf('"activeContractBuffs":{');
    const buffs = from < 0 ? '' : part.slice(from, part.indexOf('}]}', from) + 3 || undefined);
    best = {
      total,
      accepted,
      offers: readArray(part, 'contractOffers') || [],
      locked: new Set(readArray(part, 'lockedFish') || []),
      count: new Map(inventory.map((x) => [x.fishId, Number(x.count) || 0])),
      buffEnds: part.startsWith('"activeContractBuffs":{}', from) ? [] : [...buffs.matchAll(/"expiresAt":(\d+)/g)].map((m) => Number(m[1])),
    };
  }
  return best;
}

// 跟 contract.ps1 列表中括號裡的字一樣，用來指定是哪張合約
const nameOf = (r) => `${r.shiny ? '閃光' : ''}${BY_ID.get(r.fishId)?.name || r.fishId}`;
const keyOf = (contract) => contract.requirements.map((r) => `${nameOf(r)}/${r.count}`).join('+');

// 不能自動交的原因；可以交就回傳空字串
function blockedBy(contract, state, settings) {
  for (const r of contract.requirements) {
    const id = r.shiny ? `${r.fishId}__shiny` : r.fishId;
    const own = state.count.get(id) || 0;
    if (state.locked.has(id)) return `${nameOf(r)} 被鎖定`;
    if (own < r.count) return `${nameOf(r)} 還缺 ${r.count - own} 隻`;
    if (own === r.count) return `${nameOf(r)} 交完會剩 0 隻`;
    if (r.shiny && !settings.shinyOk) return `要交 ${nameOf(r)}，沒有同意自動交閃光魚`;
    if (!BY_ID.has(r.fishId) || BY_ID.get(r.fishId).rarity === 'mythic') return `${nameOf(r)} 是神話魚，或不認得的魚`;
  }
  return '';
}

// 想要的合約依「設定順序 → 倍率」排
function wanted(list, state, settings) {
  return list.filter((c) => settings.want.includes(c.reward?.buffType)).sort((a, b) => (
    settings.want.indexOf(a.reward.buffType) - settings.want.indexOf(b.reward.buffType) || b.reward.value - a.reward.value));
}

// 決定現在該做什麼：先領，再接。limit 是合約格和增益格的上限（依聲望 2～4）
function decide(state, settings, limit, now = Date.now()) {
  const ready = (c) => !blockedBy(c, state, settings);
  const active = state.buffEnds.filter((end) => end > now).length;
  const claim = active < limit && wanted(state.accepted, state, settings).find(ready);
  if (claim) return { action: 'Claim', contract: claim };
  const accept = state.accepted.length < limit && wanted(state.offers, state, settings).find(ready);
  return accept ? { action: 'Accept', contract: accept } : null;
}

const describe = (c) => `${BUFFS[c.reward.buffType] || c.reward.buffType} X${(1 + c.reward.value).toFixed(2)}（${keyOf(c)}）`;

module.exports = { blockedBy, decide, keyOf, readState };
if (require.main !== module) return;

function say(message) {
  const line = `${new Date().toLocaleString('zh-TW')} ${message}`;
  console.log(line);
  fs.appendFileSync(LOG, `${line}\n`);
}
function popup(message) {
  const script = `[void](New-Object -ComObject WScript.Shell).Popup('${message.replace(/'/g, "''")}', 0, 'Birb 自動領增益', 4160)`;
  spawnSync('powershell', ['-NoProfile', '-EncodedCommand', Buffer.from(script, 'utf16le').toString('base64')], { windowsHide: true });
}

if (process.argv.includes('--plan')) {
  const state = readState();
  if (!state) { console.log('還沒讀到完整存檔，讓遊戲開著，過幾分鐘再試。'); process.exit(1); }
  const settings = readSettings();
  const ends = state.buffEnds.filter((end) => end > Date.now()).sort();
  console.log(`想要：${settings.want.map((w) => BUFFS[w] || w).join('、')}；自動交閃光魚：${settings.shinyOk ? '可以' : '不可以'}`);
  console.log(`生效中的增益 ${ends.length} 個${ends.length ? `，最早 ${new Date(ends[0]).toLocaleString('zh-TW')} 結束` : ''}`);
  for (const [title, list] of [['已接', state.accepted], ['告示板', state.offers]]) {
    for (const c of list) console.log(`${title} ${describe(c)}：${settings.want.includes(c.reward.buffType) ? blockedBy(c, state, settings) || '可以自動交' : '不是想要的增益'}`);
  }
  const next = decide(state, settings, 4);
  console.log(`現在會做：${next ? `${next.action === 'Claim' ? '領取' : '接取'} ${describe(next.contract)}` : '沒有事，繼續等'}`);
  process.exit(0);
}

let limit = 4;
let doneAt = -1; // 做完動作後，要等更新的存檔才看得到結果
let fails = 0;
let lastNote = '';
function note(message) { if (message !== lastNote) say(message); lastNote = message; }

function step() {
  const state = readState();
  if (!state || state.total <= doneAt) return;
  const settings = readSettings();
  const next = decide(state, settings, limit);
  if (!next) return;
  const args = ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(__dirname, 'contract.ps1'), `-${next.action}`, keyOf(next.contract)];
  if (settings.shinyOk) args.push('-ShinyOk');
  const run = spawnSync('powershell', args, { encoding: 'utf8', timeout: 110000, windowsHide: true });
  const text = `${run.stdout || ''}${run.stderr || ''}`.split(/\r?\n/).filter(Boolean).join('；').slice(0, 400);
  if (run.status === 0) {
    fails = 0;
    lastNote = '';
    doneAt = state.total;
    say(text);
    if (text.includes('領完了')) popup('增益已領取。已接的合約都領完了，請再到魚市場接一張並按「固定」，工具才能繼續用。');
  } else if (run.status === 2) {
    note(`WAIT ${text}`);
  } else if (run.status === 4) {
    const slots = text.match(/(\d+)\/(\d+)/);
    if (slots) limit = Number(slots[2]);
    doneAt = state.total;
    note(`FULL ${text}`);
  } else {
    doneAt = state.total;
    note(`RETRY ${describe(next.contract)}：${text}`);
    if (++fails >= MAX_FAILS) {
      say(`CONTRACT_FAILED 連續 ${fails} 次沒成功，已停止`);
      popup(`自動領增益連續 ${fails} 次沒成功，已停止。${text}`);
      process.exit(1);
    }
  }
}

say('開始自動領增益，視窗不要關；要停就把視窗關掉。');
let errors = 0;
function loop() {
  try {
    step();
    errors = 0;
  } catch (error) {
    if (++errors >= 10) { say(`CONTRACT_FAILED ${error.message}`); popup(`自動領增益已停止：${error.message}`); process.exit(1); }
  }
  setTimeout(loop, POLL_MS);
}
loop();

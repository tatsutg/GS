/* GS Data Check app window. Talks to server.py (same origin, X-Token from the page URL). Views: Overview, Units, Equips,
   Quests (banner cards + boss stats / gimmicks), Compare servers, New game data. Ctrl K = palette. */
'use strict';
const TOKEN = new URLSearchParams(location.search).get('t') || '';
const $ = s => document.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const M = { ok: '✓', bad: '✕', warn: '!', na: '–' };
const EL = ['', 'Fire', 'Water', 'Earth', 'Light', 'Dark'], EL_C = ['#64748b', '#ef4444', '#3b82f6', '#22c55e', '#facc15', '#a855f7'];
const AIL = ['Poison', 'Blind', 'Seal', 'Paralysis', 'Disease', 'Faint', 'Freeze', 'Burn'];
const RAR_ORDER = ['Ascension', 'Awoken', '6★', '5★', '4★', '3★', '2★', '1★'];
const KIND_NAME = { units: 'Units', equips: 'Equips', quests: 'Quests' };
const S = {
  region: localStorage.getItem('dc.region') || 'Japan', view: localStorage.getItem('dc.view') || 'overview',
  data: null, sel: null, q: '', loading: false, f: {}, cmpTab: 'diff', covKind: 'units', job: null,
};
for (const k of ['units', 'equips', 'quests']) S.f[k] = { rar: new Set(), chk: {}, only: k !== 'equips' || true, sort: 'prob' };

async function api(path, body) {
  const r = await fetch(path, { method: body ? 'POST' : 'GET', headers: { 'X-Token': TOKEN, 'Content-Type': 'application/json' }, body: body ? JSON.stringify(body) : undefined });
  const j = await r.json().catch(() => ({ error: 'bad reply (' + r.status + ')' }));
  if (!r.ok || j.error) throw new Error(j.error || r.status);
  return j;
}
const lvl = r => Object.values(r.cells).some(c => c[0] === 'bad') ? 'bad' : r.prob ? 'warn' : 'ok';
const rows = k => (S.data && S.data[k]) || [];
const findRow = (kind, id) => rows(kind).find(r => r.id === String(id));
const fmt = n => n == null ? '–' : n >= 1e6 ? (n / 1e6).toFixed(n % 1e6 ? 1 : 0) + 'M' : n >= 1e3 ? (n / 1e3).toFixed(n % 1e3 ? 1 : 0) + 'k' : String(n);
const ago = t => { const s = Date.now() / 1000 - t; return s < 3600 ? Math.max(1, Math.round(s / 60)) + ' min ago' : s < 86400 ? Math.round(s / 3600) + ' h ago' : Math.round(s / 86400) + ' d ago'; };
function toast(title, text, onclick, ms = 6000) {
  const t = $('#toast'); t.innerHTML = `<b>${esc(title)}</b><span>${esc(text || '')}</span>`; t.hidden = false;
  t.onclick = () => { t.hidden = true; onclick && onclick(); };
  clearTimeout(toast.h); toast.h = setTimeout(() => t.hidden = true, ms);
}

/* ------------------------------------------------------------------ load + chrome */
async function load(fresh) {
  S.loading = true; $('#foot').innerHTML = '<span class="spin"></span> Checking ' + S.region + '…';
  if (!S.data) $('#view').innerHTML = '<div class="empty"><span class="spin"></span><b>Reading the data…</b></div>';
  try {
    S.data = await api(`/api/check?region=${S.region}${fresh ? '&fresh=1' : ''}`);
  } catch (e) { $('#view').innerHTML = `<div class="err">Could not read the data: ${esc(e.message)}</div>`; S.loading = false; return; }
  S.loading = false;
  if (S.sel) S.sel = findRow(S.sel.kind, S.sel.id) || null;
  chrome(); render();
  if (S.sel) openPanel(S.sel); else closePanel();
}
function chrome() {
  const d = S.data, t = d.tot;
  for (const k of ['units', 'equips', 'quests']) $('#n-' + k).textContent = t[k].bad || '';
  document.querySelectorAll('#region button').forEach(b => b.classList.toggle('on', b.dataset.v === S.region));
  document.querySelectorAll('#nav a').forEach(a => a.classList.toggle('on', a.dataset.v === S.view));
  const built = new Date(d.built * 1000);
  $('#foot').innerHTML = `${S.region} data built ${built.toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}<br>
    ${t.units.n.toLocaleString()} units · ${t.equips.n.toLocaleString()} equips · ${t.quests.n.toLocaleString()} quests<br>Checked in ${d.took} s`;
}
function go(view, opts = {}) {
  S.view = view; localStorage.setItem('dc.view', view);
  if (opts.prob && S.f[view]) { S.f[view].chk = { [opts.prob]: 'miss' }; S.f[view].only = true; }
  if (!opts.keepSel && S.sel && S.sel.kind !== view) closePanel();
  chrome(); render(); $('#view').scrollTop = 0;
}

/* ------------------------------------------------------------------ filters (sidebar) */
function filtersHtml(kind) {
  const f = S.f[kind], all = rows(kind);
  const rar = {}; all.forEach(r => rar[r.rar] = (rar[r.rar] || 0) + 1);
  const order = Object.keys(rar).sort((a, b) => (RAR_ORDER.indexOf(a) + 1 || 99) - (RAR_ORDER.indexOf(b) + 1 || 99) || a.localeCompare(b));
  const cols = S.data.cols[kind], tc = S.data.tot[kind].col;
  const probCount = c => (tc[c].bad || 0) + (tc[c].warn || 0);
  return `<div><div class="lbl">${kind === 'quests' ? 'Category' : 'Rarity'}</div><div class="chips">
      <button class="chip ${f.rar.size ? '' : 'on'}" data-f="rar" data-v="">All</button>
      ${order.map(v => `<button class="chip ${f.rar.has(v) ? 'on' : ''}" data-f="rar" data-v="${esc(v)}">${esc(v)}<small>${rar[v]}</small></button>`).join('')}</div></div>
    <div><div class="lbl">Has it or not ${Object.keys(f.chk).length ? '<button class="lnk" data-f="chk" data-v="">clear</button>' : ''}</div>
      ${cols.filter(c => tc[c].ok && probCount(c) || f.chk[c]).map(c => `<div class="hf"><span>${c}</span><div class="seg3">
        ${[['', 'Any', ''], ['has', 'Has', tc[c].ok || 0], ['miss', 'Missing', probCount(c)]].map(([v, t, n]) =>
          `<button class="${(f.chk[c] || '') === v ? 'on' : ''} ${v}" data-f="chk" data-c="${c}" data-v="${v}" title="${c}: ${t.toLowerCase()}${v ? ' (' + n + ')' : ''}">${v ? t + ' <small>' + n + '</small>' : t}</button>`).join('')}</div></div>`).join('')}</div>
    <div class="tog ${f.only ? 'on' : ''} ${Object.keys(f.chk).length ? 'off' : ''}" data-f="only" title="Ignored while a Has / Missing filter is set"><i></i>Only with problems</div>`;
}
$('#filters').addEventListener('click', e => {
  const b = e.target.closest('[data-f]'); if (!b) return;
  const f = S.f[S.view], k = b.dataset.f, v = b.dataset.v;
  if (k === 'only') f.only = !f.only;
  else if (k === 'chk') { if (!b.dataset.c) f.chk = {}; else if (v) f.chk[b.dataset.c] = v; else delete f.chk[b.dataset.c]; }
  else if (!v) f[k].clear();
  else f[k].has(v) ? f[k].delete(v) : f[k].add(v);
  render();
});
function filtered(kind) {
  const f = S.f[kind], q = S.q.trim().toLowerCase();
  let out = rows(kind).filter(r =>
    (!f.rar.size || f.rar.has(r.rar)) &&
    (!Object.keys(f.chk).length ? (!f.only || r.prob) : Object.entries(f.chk).every(([c, v]) => v === 'has' ? r.cells[c][0] === 'ok' : ['bad', 'warn'].includes(r.cells[c][0]))) &&
    (!q || (r.name + ' ' + r.jpname + ' ' + r.id + ' ' + r.base).toLowerCase().includes(q)));
  const by = {
    prob: (a, b) => b.prob - a.prob || (lvl(a) === 'bad' ? -1 : 0) - (lvl(b) === 'bad' ? -1 : 0) || (+b.base || 0) - (+a.base || 0),
    new: (a, b) => (+b.base || +b.id) - (+a.base || +a.id), name: (a, b) => a.name.localeCompare(b.name),
    date: (a, b) => (b.date || '').localeCompare(a.date || ''),
  }[f.sort];
  return out.sort(by);
}

/* ------------------------------------------------------------------ views */
function render() {
  const v = S.view, kinds = ['units', 'equips', 'quests'];
  $('#filters').innerHTML = kinds.includes(v) ? filtersHtml(v) : '';
  const titles = { overview: ['Overview', `Everything the site shows for ${S.region}`], units: ['Units', 'Art, icon, rarity and one bar per check'],
    equips: ['Equips', 'Icon tiles · badge = problems'], quests: ['Quests', 'Whole banners · boss stats and gimmicks in the side panel'],
    compare: ['Compare servers', 'What Japan has that Global does not, and numbers that differ'], update: ['New game data', 'New units and everything the site needs for them'] };
  $('#title').textContent = titles[v][0]; $('#sub').textContent = titles[v][1];
  if (!S.data) return;
  ({ overview: vOverview, units: vUnits, equips: vEquips, quests: vQuests, compare: vCompare, update: vUpdate })[v]();
}
function actions(html) { $('#actions').innerHTML = html; }
function listBar(kind, n) {
  const f = S.f[kind];
  return `<div class="bar"><b>${n.toLocaleString()} ${KIND_NAME[kind].toLowerCase()}</b> · ${rows(kind).length.toLocaleString()} in ${S.region}
    <select id="sort" aria-label="Sort">${[['prob', 'Most problems'], ['new', 'Newest'], ['name', 'Name'], ['date', 'Release date']].map(([k, t]) => `<option value="${k}" ${f.sort === k ? 'selected' : ''}>${t}</option>`).join('')}</select></div>`;
}
function bindList(kind, list) {
  const s = $('#sort'); if (s) s.onchange = () => { S.f[kind].sort = s.value; render(); };
  const fixable = list.filter(r => r.steps.length);
  actions(`<button class="btn" id="recheck">⟳ Re-check</button><button class="btn p" id="fixShown" ${fixable.length ? '' : 'disabled'}>✦ Fix all shown (${fixable.length})</button>`);
  $('#recheck').onclick = () => load(true);
  $('#fixShown').onclick = () => confirmRun(fixable.flatMap(r => r.steps), `${fixable.length} shown ${kind}`);
}
const CAP = 600;   // cards drawn at once; search / filters narrow the rest
function more(n) { return n > CAP ? `<div class="empty">${(n - CAP).toLocaleString()} more — search or filter to narrow</div>` : ''; }
function noneHtml() { return '<div class="empty"><b>Nothing here</b>No rows match these filters. Clear the Has / Missing filters or turn off “Only with problems” to see more.</div>'; }

function unitCard(r) {
  const bad = S.data.cols.units.filter(c => r.cells[c][0] === 'bad'), w = S.data.cols.units.filter(c => r.cells[c][0] === 'warn');
  return `<div class="u ${S.sel && S.sel.id === r.id ? 'sel' : ''}" data-k="units" data-id="${r.id}" tabindex="0">
    <div class="pic">${r.art ? `<img class="art" loading="lazy" src="${r.art}" alt="">` : `<div class="none"><em>▨</em>No art in game files yet</div>`}
      ${r.icon ? `<div class="ic"><img loading="lazy" src="${r.icon}" alt=""></div>` : ''}<div class="badge ${lvl(r)}">${r.prob || '✓'}</div>
      <div class="rar ${esc(r.rar)}">${esc(r.rar)}</div></div>
    <div class="meta"><div class="nm" title="${esc(r.name)}">${esc(r.name)}</div><div class="idl"><span>${r.id}</span><span>${(r.date || '').slice(0, 10)}</span></div>
      <div class="dots" title="${S.data.cols.units.map(c => c + ': ' + r.cells[c][0]).join(' · ')}">${S.data.cols.units.map(c => `<i class="${r.cells[c][0]}"></i>`).join('')}</div>
      <div class="tags">${bad.map(c => `<span class="tag">${c}</span>`).join('')}${w.map(c => `<span class="tag w">${c}</span>`).join('')}</div></div></div>`;
}
function vUnits() {
  const list = filtered('units');
  $('#view').innerHTML = listBar('units', list.length) + (list.length ? `<div class="grid">${list.slice(0, CAP).map(unitCard).join('')}</div>` + more(list.length) : noneHtml());
  bindList('units', list);
}
function vEquips() {
  const list = filtered('equips');
  $('#view').innerHTML = listBar('equips', list.length) + (list.length ? `<div class="eq">${list.slice(0, CAP).map(r => `
    <div class="e ${S.sel && S.sel.id === r.id ? 'sel' : ''}" data-k="equips" data-id="${r.id}" tabindex="0">${r.icon ? `<img loading="lazy" src="${r.icon}" alt="">` : '<div class="ph">▨</div>'}
      <div class="badge ${lvl(r)}">${r.prob || '✓'}</div><div class="nm">${esc(r.name)}</div><div class="st6">${'★'.repeat(parseInt(r.rar) || 0)}</div></div>`).join('')}</div>` + more(list.length) : noneHtml());
  bindList('equips', list);
}
function questCard(r) {
  return `<div class="q ${S.sel && S.sel.id === r.id ? 'sel' : ''}" data-k="quests" data-id="${r.id}" tabindex="0">
    <div class="bn">${r.icon ? `<img loading="lazy" src="${r.icon}" alt="">` : `<div class="nob">${esc(r.name)}</div>`}</div>
    <div class="in"><div class="row"><div class="nm" title="${esc(r.name)}">${esc(r.name)}</div><span class="cat">${esc(r.rar)}</span></div>
    <div class="row sm"><span>ID ${r.id} · ${r.nq} quests${r.date ? ' · since ' + r.date : ''}</span>
      <div class="faces">${(r.boss || []).slice(0, 4).map(b => b.img ? `<img loading="lazy" src="${b.img}" title="${esc(b.n)}" alt="">` : '').join('')}</div></div>
    <div class="pills">${S.data.cols.quests.map(c => { const v = r.cells[c]; return v[0] === 'na' ? '' : `<span class="pl ${v[0]}">${M[v[0]]} ${c}${v[1] && v[0] !== 'ok' ? ' · ' + esc(v[1]) : ''}</span>`; }).join('')}</div></div></div>`;
}
function vQuests() {
  const list = filtered('quests');
  $('#view').innerHTML = listBar('quests', list.length) + (list.length ? `<div class="qgrid">${list.slice(0, 300).map(questCard).join('')}</div>` + (list.length > 300 ? `<div class="empty">${list.length - 300} more — search or filter to narrow</div>` : '') : noneHtml());
  bindList('quests', list);
}
$('#view').addEventListener('click', e => {
  const c = e.target.closest('[data-k][data-id]');
  if (c && !e.target.closest('button')) { const r = findRow(c.dataset.k, c.dataset.id); if (r) { S.sel = r; document.querySelectorAll('.sel').forEach(x => x.classList.remove('sel')); c.classList.add('sel'); openPanel(r); } }
});
$('#view').addEventListener('keydown', e => { if (e.key === 'Enter' && e.target.matches('[data-k][data-id]')) e.target.click(); });

/* ------------------------------------------------------------------ overview */
const COL_FIX = { Icon: 'sync', Art: 'sync', 'SP Art': 'sync', Banner: 'sync', Chapter: 'sync', Enemies: 'sync', Items: 'sync' };
const COL_WHY = {
  Icon: 'not in the game files yet · a sync copies them once they are', Art: 'not in the game files yet · a sync copies them once they are',
  Voice: 'extract with build_all_voices', Sprite: 'rebuild sprite_manifest', Upgrade: 'rebuild unit_upgrade', Hero: 'add the protagonist card',
  Subs: 'lines without English · type them in Edit', English: 'JP-only text · type it in Edit', Lore: 'lore not out yet in the game data',
  'SP Art': 'files or manifest missing', Items: 'drop / reward icons not in the game files', Boss: 'portrait only · pick the boss ids in Edit',
  Gimmick: 'gimmick lines still in Japanese · translate in Edit', Quests: 'dungeon without quests', Banner: 'banner file missing', Chapter: 'chapter art missing', Enemies: 'enemy icons missing',
};
const EDIT_COLS = new Set(['Subs', 'English', 'Gimmick', 'Boss']);
const ring = (p, c) => { const r = 38, L = 2 * Math.PI * r; return `<svg class="ring" viewBox="0 0 92 92" aria-hidden="true"><circle cx="46" cy="46" r="${r}" fill="none" stroke="#222936" stroke-width="9"/>
  <circle cx="46" cy="46" r="${r}" fill="none" stroke="${c}" stroke-width="9" stroke-linecap="round" stroke-dasharray="${L * p} ${L}" transform="rotate(-90 46 46)"/>
  <text x="46" y="51" text-anchor="middle" fill="#e8ebf1" font-size="17" font-weight="600" font-family="Segoe UI">${Math.floor(p * 100)}%</text></svg>`; };
function groups() {
  const out = [];
  for (const k of ['units', 'equips', 'quests']) for (const c of S.data.cols[k]) {
    const rs = rows(k).filter(r => ['bad', 'warn'].includes(r.cells[c][0]));
    if (!rs.length) continue;
    const steps = rs.flatMap(r => (r.csteps || {})[c] || []);
    out.push({ k, c, rs, steps, bad: rs.some(r => r.cells[c][0] === 'bad') });
  }
  return out.sort((a, b) => (b.bad - a.bad) || (b.steps.length > 0) - (a.steps.length > 0) || b.rs.length - a.rs.length);
}
async function vOverview() {
  const t = S.data.tot, hour = new Date().getHours();
  const hi = hour < 12 ? 'Good morning' : hour < 18 ? 'Good afternoon' : 'Good evening';
  $('#title').textContent = `${hi} — ${t.units.bad ? t.units.bad + ' units need you' : 'all units look complete'}`;
  const G = groups(), fixAll = G.filter(g => g.steps.length).flatMap(g => g.steps);
  actions(`<button class="btn g" id="chg" hidden></button><button class="btn p" id="fixAll" ${fixAll.length ? '' : 'disabled'}>✦ Fix everything fixable</button>`);
  $('#fixAll').onclick = () => confirmRun(fixAll, 'everything fixable in ' + S.region);
  const kp = [['units', 'Units', '#4cc2ff'], ['equips', 'Equips', '#7c5cff'], ['quests', 'Quests', '#3ddc84']];
  const ck = S.covKind, col = t[ck].col, n = t[ck].n;
  $('#view').innerHTML = `<div class="kpis">${kp.map(([k, name, c]) => { const x = t[k], p = 1 - x.bad / x.n;
      return `<div class="k" style="--glow:${c}" data-go="${k}" tabindex="0">${ring(p, c)}<div><h4>${name}</h4><div class="big">${x.n.toLocaleString()}</div>
        <div class="s"><b>${x.bad}</b> with problems · ${(x.n - x.bad).toLocaleString()} complete</div></div></div>`; }).join('')}</div>
    <div class="cols"><div class="box"><h3>Coverage by check <div class="tabs2" id="covTabs">${kp.map(([k, name]) => `<button data-v="${k}" class="${k === ck ? 'on' : ''}">${name}</button>`).join('')}</div></h3>
      ${Object.entries(col).map(([c, v]) => { const w = s => (v[s] || 0) / n * 100, miss = (v.bad || 0) + (v.warn || 0);
        return `<div class="hb" data-go="${ck}" data-prob="${c}" title="${c}: ${v.ok || 0} ok · ${v.warn || 0} warning · ${v.bad || 0} missing · ${v.na || 0} not needed"><b>${c}</b>
          <div class="track"><i class="ok" style="width:${w('ok')}%"></i><i class="warn" style="width:${w('warn')}%"></i><i class="bad" style="width:${w('bad')}%"></i><i class="na" style="width:${w('na')}%"></i></div>
          <span>${miss ? miss + ' to fix' : 'all good'}</span></div>`; }).join('')}
      <div class="legend"><span><i style="background:#3ddc84"></i>OK</span><span><i style="background:#ffc24b"></i>Warning</span><span><i style="background:#ff5f6d"></i>Missing</span><span><i style="background:#262d3a"></i>Not needed</span></div></div>
    <div class="box"><h3>Needs attention <span>grouped by what fixes it</span></h3>
      ${G.slice(0, 7).map((g, i) => `<div class="att"><div class="av">${g.rs.slice(0, 4).map(r => r.icon ? `<img src="${r.icon}" alt="">` : `<i>${esc((r.name || '?')[0])}</i>`).join('')}</div>
        <div class="t"><b>${g.c} · ${g.rs.length} ${KIND_NAME[g.k].toLowerCase()}</b><span>${esc(COL_WHY[g.c] || '')} · ${esc(g.rs.slice(0, 3).map(r => r.name).join(', '))}${g.rs.length > 3 ? '…' : ''}</span></div>
        ${g.steps.length ? `<button class="btn s ${COL_FIX[g.c] ? '' : 'p'}" data-g="${i}">${COL_FIX[g.c] ? 'Sync' : 'Fix ' + g.rs.length}</button>` : `<button class="btn s" data-go="${g.k}" data-prob="${g.c}">${EDIT_COLS.has(g.c) ? 'Edit' : 'Show'}</button>`}</div>`).join('') || '<div class="empty"><b>Nothing to do</b>Every check passes.</div>'}
      <h3 style="margin-top:14px">Problems over the last checks <span id="trend"></span></h3><div class="spark" id="spark"><div class="empty" style="padding:20px">…</div></div></div></div>
    <div class="box" style="margin-top:16px"><h3>Recent activity <span>latest commits in GS, GS-voice and WEB-DEV</span></h3><div class="tl" id="tl"><span class="spin"></span></div></div>`;
  $('#covTabs').onclick = e => { const b = e.target.closest('button'); if (b) { S.covKind = b.dataset.v; vOverview(); } };
  $('#view').querySelectorAll('[data-g]').forEach(b => b.onclick = () => { const g = G[+b.dataset.g]; confirmRun(g.steps, `${g.c} for ${g.rs.length} ${g.k}`); });
  try {
    const o = await api('/api/overview?region=' + S.region);
    if (S.view !== 'overview') return;
    const h = o.history, tot = x => x.bad.units + x.bad.equips + x.bad.quests, mx = Math.max(1, ...h.map(tot));
    $('#spark').innerHTML = h.length > 1 ? h.map(x => `<div title="${x.t.replace('T', ' ')} · ${tot(x)} with problems"><i style="height:${Math.max(4, tot(x) / mx * 100)}%"></i><small>${x.t.slice(5, 10)}</small></div>`).join('')
      : '<div class="empty" style="padding:20px">The trend starts after the next check (one point per check that changed something).</div>';
    if (h.length > 1) $('#trend').textContent = `${tot(h[0])} → ${tot(h[h.length - 1])}`;
    $('#tl').innerHTML = o.activity.slice(0, 8).map(a => `<div><i class="${a.repo}"></i><b title="${esc(a.msg)}">${esc(a.msg)}</b><span>${a.repo} ${a.hash} · ${ago(a.t)}</span></div>`).join('');
    const n = Object.values(o.changes).reduce((s, f) => s + f.length, 0);
    if (n) { const b = $('#chg'); b.hidden = false; b.textContent = `✓ ${n} changed file${n > 1 ? 's' : ''} to commit`; b.onclick = () => showChanges(o.changes); }
  } catch (e) { $('#tl').innerHTML = `<div class="err">${esc(e.message)}</div>`; }
}
function showChanges(ch) {
  modal(`<header><h2>Uncommitted changes</h2><div>Files the fixes (or you) changed. Commit them in GitHub Desktop.</div></header>
    <div class="mbody">${Object.entries(ch).map(([repo, f]) => `<div class="sec">${repo} · ${f.length}</div><div class="code">${f.slice(0, 60).map(esc).join('\n')}${f.length > 60 ? '\n…' : ''}</div>`).join('')}</div>
    <footer><button class="btn" data-close>Close</button></footer>`);
}
$('#view').addEventListener('click', e => { const g = e.target.closest('[data-go]'); if (g && !e.target.closest('[data-g]')) go(g.dataset.go, { prob: g.dataset.prob }); });

/* ------------------------------------------------------------------ compare */
async function vCompare() {
  actions('');
  $('#view').innerHTML = '<div class="empty"><span class="spin"></span><b>Comparing Japan and Global…</b></div>';
  try { S.cmp = S.cmp || await api('/api/compare'); } catch (e) { $('#view').innerHTML = `<div class="err">${esc(e.message)}</div>`; return; }
  if (S.view !== 'compare') return;
  const c = S.cmp, q = S.q.trim().toLowerCase(), m = r => !q || (r.name + r.id + r.base).toLowerCase().includes(q);
  const face = r => r.icon ? `<img loading="lazy" src="${r.icon}" alt="">` : '<div class="noi"></div>';
  $('#view').innerHTML = `<div class="cmp">
    <div class="box"><h3>Japan only <span>${c.units_only.length} units · ${c.equips_only.length} equips · come to Global later</span></h3>
      <div class="tabs2" id="ct" style="margin-bottom:8px"><button data-v="u" class="${S.cmpTab !== 'e' ? 'on' : ''}">Units</button><button data-v="e" class="${S.cmpTab === 'e' ? 'on' : ''}">Equips</button></div>
      ${(S.cmpTab === 'e' ? c.equips_only : c.units_only).filter(m).sort((a, b) => (+b.base) - (+a.base)).slice(0, 300).map(r => `<div class="cr" data-ck="${S.cmpTab === 'e' ? 'equips' : 'units'}" data-cid="${r.id}">${face(r)}
        <div class="t">${esc(r.name)}<span>${r.id} · ${esc(r.rar)}</span></div><span class="only">JP only</span></div>`).join('')}</div>
    <div class="box"><h3>Numbers that differ <span>${c.units_diff.length} units · Japan is often rebalanced first</span></h3>
      ${c.units_diff.filter(m).sort((a, b) => (+b.base) - (+a.base)).slice(0, 300).map(r => `<div class="cr" data-ck="units" data-cid="${r.id}">${face(r)}<div class="t">${esc(r.name)}
        <div class="dl">${r.diff.map(d => `<b>${esc(d[0])}</b><span><em>GL ${esc(d[1])}</em> → <strong>JP ${esc(d[2])}</strong></span>`).join('')}</div></div></div>`).join('')}</div></div>`;
  $('#ct').onclick = e => { const b = e.target.closest('button'); if (b) { S.cmpTab = b.dataset.v; vCompare(); } };
  $('#view').querySelectorAll('[data-cid]').forEach(el => el.onclick = () => {
    if (S.region !== 'Japan') return toast('Switch to Japan', 'These rows are Japan data: pick Japan in the sidebar to open them.');
    const r = findRow(el.dataset.ck, el.dataset.cid); if (r) { S.sel = r; openPanel(r); }
  });
}

/* ------------------------------------------------------------------ new game data */
async function vUpdate() {
  actions('');
  $('#view').innerHTML = '<div class="empty"><span class="spin"></span><b>Looking for new game data…</b></div>';
  let u; try { u = S.upd = await api('/api/update?region=' + S.region); } catch (e) { $('#view').innerHTML = `<div class="err">${esc(e.message)}</div>`; return; }
  if (S.view !== 'update') return;
  const R = u.units.map(x => findRow('units', x.id) ? Object.assign({}, findRow('units', x.id), { changelog: x.changelog }) : x);
  const st = (r, cs) => { const s = cs.map(c => r.cells[c][0]); return s.includes('bad') ? 'bad' : s.includes('warn') ? 'warn' : s.every(x => x === 'na') ? 'na' : 'ok'; };
  const P = [['Files', ['Icon', 'Art']], ['Sprites', ['Sprite']], ['Voices', ['Voice']], ['Subtitles', ['Subs']], ['Upgrade', ['Upgrade']], ['Hero card', ['Hero']]];
  const steps = R.flatMap(r => r.steps || []);
  const names = R.map(r => r.name);
  actions(`<button class="btn" id="cpCl">Copy changelog draft</button><button class="btn p" id="runUpd" ${steps.length ? '' : 'disabled'}>▶ Run the whole update</button>`);
  const srcT = u.src_t ? new Date(u.src_t * 1000).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : '';
  $('#sub').textContent = u.src ? `Game data on ${u.src.slice(0, 2)} · newest file ${srcT} · ${u.why}` : `No game data drive found · ${u.why}`;
  const done = (r, cs) => cs.every(c => ['ok', 'na'].includes(r.cells[c][0]));
  const cl = R.filter(r => r.cells).map(r => {
    const bits = [done(r, ['Sprite']) && 'battle sprites', done(r, ['Voice']) && r.cells.Voice[0] === 'ok' && `${r.cells.Voice[1]} voice lines`, r.cells.Hero[0] === 'ok' && 'Protagonist card'].filter(Boolean);
    return `  ['n', '<b>${esc(r.name)}</b>: ${bits.join(', ') || 'unit page'}.'],`;
  }).join('\n');
  const day = new Date().toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
  const clText = `{ d: '${day}', t: 'New ${S.region === 'Japan' ? 'JP ' : ''}units: ${names.slice(0, 3).join(', ')}${names.length > 3 ? '…' : ''}', c: '#f97316', p: '…', x: [\n${cl}\n]},`;
  const ch = u.changes, n = Object.values(ch).reduce((s, f) => s + f.length, 0);
  const tops = f => [...new Set(f.map(p => p.split('/').slice(0, p.startsWith('dlc/') ? 3 : 2).join('/')))].slice(0, 4).join(' · ');
  $('#view').innerHTML = `
    <div class="hello ${u.fresh_data ? '' : 'calm'}"><div><div class="big">${u.fresh_data ? 'The game data on the drive is newer than the site data' : R.length ? `${esc(names.slice(0, 2).join(' and '))}${names.length > 2 ? ` and ${names.length - 2} more` : ''}` : 'No new units'}</div>
      <span>${u.fresh_data ? 'Run “(1) Update game data - GUI.bat” first (it decrypts the DB and rebuilds), then re-check here.' : 'Everything the site needs, in order. Steps that need you (missing art, translations) wait for you.'}</span></div>
      <div class="new">${R.slice(0, 4).map(r => r.icon ? `<img src="${r.icon}" title="${esc(r.name)}" alt="">` : '').join('')}</div></div>
    <div class="pipe"><div class="pr h"><div>Unit</div>${P.map(p => `<div>${p[0]}</div>`).join('')}<div>Changelog</div></div>
      ${R.map(r => r.cells ? `<div class="pr"><div class="pu" data-uid="${r.id}">${r.icon ? `<img src="${r.icon}" alt="">` : '<div class="noi"></div>'}<div>${esc(r.name)}<span>${r.id}</span></div></div>
        ${P.map(([, cs]) => { const s = st(r, cs), sh = cs.map(c => r.cells[c][1]).filter(Boolean).join(' · ');
          return `<div class="node ${s}"><i>${M[s]}</i>${esc(s === 'ok' ? (sh || 'done') : s === 'na' ? 'not needed' : sh || 'missing')}</div>`; }).join('')}
        <div class="node ${r.changelog ? 'ok' : 'warn'}"><i>${r.changelog ? '✓' : '!'}</i>${r.changelog ? 'listed' : 'not yet'}</div></div>` : '').join('') || '<div class="empty">No units to show.</div>'}</div>
    <div class="two"><div class="box"><h3>Changelog draft <span>for WEB-DEV/changelog.html · edit before saving</span></h3><div class="code" id="clDraft">${esc(clText)}</div></div>
      <div class="box"><h3>Commit plan <span>${n} changed files · nothing is pushed from here</span></h3><div class="code">${Object.entries(ch).map(([repo, f]) =>
        `<span class="kw">${repo.padEnd(9)}</span> ${esc(tops(f))} <span class="m">(${f.length} file${f.length > 1 ? 's' : ''})</span>`).join('\n') || '<span class="m">Nothing to commit.</span>'}
${names.length ? `\n<span class="s">"New ${S.region === 'Japan' ? 'JP ' : ''}units ${esc(R.map(r => r.base + ' ' + r.name).join(', '))}"</span>` : ''}</div></div></div>`;
  $('#cpCl').onclick = () => navigator.clipboard.writeText(clText).then(() => toast('Copied', 'Changelog draft is on the clipboard.'));
  $('#runUpd').onclick = () => confirmRun(steps, 'the new units');
  $('#view').querySelectorAll('[data-uid]').forEach(el => el.onclick = () => { const r = findRow('units', el.dataset.uid); if (r) { S.sel = r; openPanel(r); } });
}

/* ------------------------------------------------------------------ side panel */
function closePanel() { $('#panel').hidden = true; S.sel = null; document.querySelectorAll('.sel').forEach(x => x.classList.remove('sel')); }
async function openPanel(r) {
  const p = $('#panel'); p.hidden = false;
  const o = { bad: 0, warn: 1, ok: 2, na: 3 };
  const chk = [...r.lines].sort((a, b) => o[a[0]] - o[b[0]]).map(l => `<div class="chk"><div class="st ${l[0]}">${M[l[0]]}</div><b>${esc(l[1])}</b><span>${esc(l[2])}</span></div>`).join('');
  const head = r.kind === 'quests'
    ? `<div class="hero qb">${r.icon ? `<img class="big" src="${r.icon}" alt="">` : ''}<button class="close" title="Close">✕</button></div><div class="qtitle"><h2>${esc(r.name)}</h2><div>${r.id} · ${esc(r.rar)} · ${r.prob} problem${r.prob === 1 ? '' : 's'}</div></div>`
    : `<div class="hero">${r.art ? `<img class="big" src="${r.art}" alt="">` : ''}${r.icon ? `<div class="ic"><img src="${r.icon}" alt=""></div>` : ''}<button class="close" title="Close">✕</button>
       <div class="t"><h2>${esc(r.name)}</h2><div>${r.id} · ${esc(r.rar)} · ${r.prob} problem${r.prob === 1 ? '' : 's'}</div></div></div>`;
  p.innerHTML = `${head}<div class="pbody" id="pbody">
      ${r.kind === 'quests' ? '<div class="sec">Bosses</div><div id="bosses"><span class="spin"></span></div>' : ''}
      <div class="sec">Checklist</div>${chk}
      <div class="sec">Fix plan</div><div id="plan"><span class="spin"></span></div>
      ${r.kind === 'units' && r.cells.Voice[0] === 'ok' ? '<div class="sec">Voice lines <span class="lnk" id="vAll">play all</span></div><div class="vlist" id="voices"><span class="spin"></span></div>' : ''}
    </div>
    <div class="pfoot"><button class="btn p" id="pFix" disabled>▶ Run fix</button><button class="btn" id="pEdit">✎ Edit</button><button class="btn" id="pSite">↗ Site</button><button class="btn" id="pDir" title="Open folder">📁</button></div>`;
  p.querySelector('.close').onclick = closePanel;
  $('#pSite').onclick = () => api('/api/open', { url: r.link });
  $('#pDir').onclick = () => api('/api/open', { path: decodeURIComponent((r.icon || r.art || '').split('p=')[1] || '') });
  $('#pEdit').onclick = () => openEditor(r);
  $('#pFix').onclick = () => confirmRun(r.steps, `${r.id} ${r.name}`);
  try {
    const pl = r.steps.length ? (await api('/api/plan', { steps: r.steps })).steps : [];
    if (S.sel !== r) return;
    $('#plan').innerHTML = pl.length ? `<div class="steps">${pl.map((t, i) => `<div class="step"><div class="n">${i + 1}</div><div>${esc(t)}</div></div>`).join('')}</div>`
      : `<div class="note">${r.prob ? 'Nothing a script can fix: these need a hand edit (✎ Edit) or the next game data.' : 'Nothing to fix.'}</div>`;
    $('#pFix').disabled = !pl.length;
    if (!pl.length && r.kind === 'quests' && r.cells.Boss && r.cells.Boss[0] === 'warn') {   // no script can place a boss: send Run fix to the Altema match in Edit
      $('#pFix').disabled = false; $('#pFix').textContent = '✎ Place boss';
      $('#pFix').title = 'Boss stats come from the server, not a file: Edit › paste the Altema page › Match with game rows';
      $('#pFix').onclick = () => openEditor(r);
    }
  } catch (e) { $('#plan').innerHTML = `<div class="err">${esc(e.message)}</div>`; }
  if (r.kind === 'units' && r.cells.Voice[0] === 'ok') loadVoices(r);
  if (r.kind === 'quests') loadBosses(r);
}
async function loadVoices(r) {
  try {
    const v = await api('/api/voices?base=' + r.base);
    if (S.sel !== r) return;
    const a = $('#audio');
    $('#voices').innerHTML = v.map((x, i) => x.url ? `<button class="vb" data-i="${i}" title="${esc(x.jp)}${x.en ? '\n' + esc(x.en) : ''}">▶ ${esc(x.label)}</button>` : '').join('') || '<div class="note">No clip files found.</div>';
    $('#voices').onclick = e => { const b = e.target.closest('.vb'); if (!b) return; document.querySelectorAll('.vb.on').forEach(x => x.classList.remove('on')); b.classList.add('on'); a.src = v[+b.dataset.i].url; a.play(); };
    $('#vAll').onclick = () => { let i = 0; const ok = v.filter(x => x.url); const next = () => { if (i < ok.length && S.sel === r) { a.src = ok[i++].url; a.play(); } }; a.onended = next; next(); };
  } catch (e) { $('#voices').innerHTML = `<div class="err">${esc(e.message)}</div>`; }
}
function bossHtml(b) {
  if (!b.hp) return `<div class="boss">${b.img ? `<img src="${b.img}" alt="">` : '<div class="noi"></div>'}<div><div class="bn2">${esc(b.n)}</div><div class="hint">No stats (portrait only)</div></div></div>`;
  const ail = (b.ail || []).map((v, i) => `<span class="${v >= 100 ? 'lo' : v === 0 ? 'hi' : ''}" title="${AIL[i]} resistance ${v}%">${AIL[i]} ${v >= 100 ? 'immune' : v + '%'}</span>`).join('');
  const ja = /[぀-ヿ一-鿿]/;
  return `<div class="boss">${b.img ? `<img src="${b.img}" alt="">` : '<div class="noi"></div>'}<div>
    <div class="bn2"><span class="el" style="background:${EL_C[b.el || 0]}" title="${EL[b.el || 0] || 'No element'}"></span>${esc(b.n)}<small>enemy ${b.e || '?'} · Lv ${b.lv}</small></div>
    <div class="stats"><div><b>${fmt(b.hp)}</b><span>HP</span></div><div><b>${fmt(b.atk)}</b><span>ATK</span></div><div><b>${fmt(b.def)}</b><span>DEF</span></div><div><b>${fmt(b.brk)}</b><span>Break</span></div></div>
    ${ail ? `<div class="ail">${ail}</div>` : ''}
    ${(b.mech || []).length ? `<div class="mech">${b.mech.map(m => `<div class="${ja.test(m[0]) ? 'ja' : ''}">${esc(m[0])}${m[1] ? '' : '<small>later in the fight</small>'}</div>`).join('')}</div>` : ''}</div></div>`;
}
async function loadBosses(r) {
  try {
    const d = await api(`/api/quest?region=${S.region}&id=${r.id}`);
    if (S.sel !== r) return;
    S.qd = d;
    const note = q => q.note ? `<div class="qnote ${q.note[0]}">${q.note[0] === 'ok' ? '✓ Exact match' : '! Needs confirmation'} · ${esc(q.note[1])}</div>` : '';
    $('#bosses').innerHTML = d.quests.length ? d.quests.map(q => `<div class="qst"><header>${esc(q.n)}<span>${q.id}</span></header>${note(q)}
      ${q.boss.length ? q.boss.map(bossHtml).join('') : '<div class="boss"><div></div><div class="hint">No boss stats mapped. ✎ Edit › Boss placement.</div></div>'}</div>`).join('') : '<div class="note">No quests.</div>';
  } catch (e) { $('#bosses').innerHTML = `<div class="err">${esc(e.message)}</div>`; }
}

/* ------------------------------------------------------------------ modal, run + job dock */
function modal(html) {
  const m = $('#modal'); $('#mbox').innerHTML = html; m.hidden = false;
  m.querySelectorAll('[data-close]').forEach(b => b.onclick = () => m.hidden = true);
  const f = m.querySelector('input,textarea'); f && f.focus();
}
$('#modal').addEventListener('mousedown', e => { if (e.target.id === 'modal') $('#modal').hidden = true; });
async function confirmRun(steps, what) {
  if (S.job) return toast('A fix is running', 'Wait for it to finish first.');
  let pl; try { pl = (await api('/api/plan', { steps })).steps; } catch (e) { return toast('Could not plan', e.message); }
  if (!pl.length) return toast('Nothing to run', 'The problems left need a hand edit or new game data.');
  modal(`<header><h2>Run fix for ${esc(what)}</h2><div>These scripts run one after another and stop at the first failure.</div></header>
    <div class="mbody"><div class="steps" style="margin-top:10px">${pl.map((t, i) => `<div class="step"><div class="n">${i + 1}</div><div>${esc(t)}</div></div>`).join('')}</div>
    <p class="hint" style="margin-top:10px">They write repo files (GS, GS-voice, WEB-DEV). Nothing is committed or pushed: review and commit afterwards.</p></div>
    <footer><button class="btn" data-close>Cancel</button><button class="btn p" id="go">▶ Run ${pl.length} step${pl.length > 1 ? 's' : ''}</button></footer>`);
  $('#go').onclick = async () => {
    $('#modal').hidden = true;
    try { await api('/api/run', { steps, what }); } catch (e) { return toast('Not started', e.message); }
    watchJob();
  };
}
async function watchJob() {
  const d = $('#dock'), log = $('#dockLog'); let n = 0;
  d.hidden = false; d.className = 'dock'; log.innerHTML = ''; S.job = true;
  for (;;) {
    let j; try { j = await api('/api/job?since=' + n); } catch (e) { $('#dockText').textContent = 'Lost the job: ' + e.message; break; }
    n = j.n;
    for (const [tag, text] of j.lines) { const s = document.createElement('span'); s.className = tag; s.textContent = text + '\n'; log.appendChild(s); }
    log.scrollTop = log.scrollHeight;
    const total = j.steps.length || 1;
    $('#dockText').textContent = j.running ? `Fixing ${j.what} · step ${j.step} of ${total} · ${j.steps[j.step - 1] || ''}` : j.ok ? `Done: ${j.what} · re-checking…` : `Stopped: ${j.what} · open the log`;
    $('#dockBar').style.width = (j.running ? (j.step - 0.5) / total * 100 : 100) + '%';
    if (!j.running) { d.classList.add(j.ok ? 'done' : 'fail'); if (!j.ok) log.hidden = false; break; }
    await new Promise(r => setTimeout(r, 600));
  }
  S.job = null; S.cmp = null;
  await load(true);
  toast('Fix finished', 'Data re-checked. Commit the changes when they look right.');
}
$('#dockToggle').onclick = () => $('#dockLog').hidden = !$('#dockLog').hidden;
$('#dockClose').onclick = () => $('#dock').hidden = true;

/* ------------------------------------------------------------------ editor */
async function openEditor(r) {
  let info; try { info = await api(`/api/editinfo?region=${S.region}&kind=${r.kind}&id=${r.id}`); } catch (e) { return toast('Cannot edit', e.message); }
  const tz = r.rk === 'jp' ? 'JST' : 'Pacific';
  let body = '';
  if (r.kind !== 'quests') body += `<div class="sec">Release date · ${r.rk === 'jp' ? 'Japan' : 'Global'}</div>
    <div class="fld"><label>Date<small>YYYY-MM-DD or YYYY-MM-DD HH:MM (${tz})</small></label><input id="eDate" value="${esc(info.date)}" placeholder="2026-12-13 15:00"></div>`;
  if (info.en.length) body += `<div class="sec">English for JP-only text</div><div class="hint">One box per name or sentence, the way the English build looks it up. Blank = skip.</div>
    ${info.en.map((x, i) => `<div class="fld"><label>${esc(x[0])}<small>${esc(x[1])}</small></label><input data-en="${i}"></div>`).join('')}`;
  if (info.menu.length || info.battle.length) body += `<div class="sec">Subtitles without English</div>
    ${info.menu.map((x, i) => `<div class="hint">${esc(x[0])} · fill every line or none</div>${x[1].map((jp, j) => `<div class="fld"><label>${esc(jp)}</label><input data-menu="${i}" data-j="${j}"></div>`).join('')}`).join('')}
    ${info.battle.map((x, i) => `<div class="hint">${esc(x[0])} · battle line, heard by speech recognition</div>
      <div class="fld"><label>Japanese<small>fix it if misheard</small></label><input data-bfix="${i}" value="${esc(x[1])}"></div>
      <div class="fld"><label>English</label><input data-ben="${i}"></div>`).join('')}`;
  if (r.kind === 'quests') {
    const d = S.qd && S.qd.id === r.id ? S.qd : await api(`/api/quest?region=${S.region}&id=${r.id}`);
    const bosses = d.quests.flatMap(q => q.boss.filter(b => b.e).map(b => [q, b]));
    body += info.boss_ja.length ? `<div class="sec">Gimmick translations · ${info.boss_ja.length} lines</div><div class="hint">Saved in tools/boss_text_ja2en.json. Both servers use it.</div>
      ${info.boss_ja.map((jp, i) => `<div class="fld"><label>${esc(jp)}</label><input data-bt="${i}"></div>`).join('')}` : '';
    body += `<div class="sec">Add a gimmick the game files do not carry</div><div class="hint">Saved in tools/quest_boss_hand.json (mech_add), shown on that boss on the site.</div>
      <div class="fld"><label>Boss</label><select id="mBoss">${bosses.map(([q, b]) => `<option value="${b.e}">${esc(q.n)} · ${esc(b.n)} (${b.e})</option>`).join('') || '<option value="">no boss with an enemy id</option>'}</select></div>
      <div class="fld"><label>English</label><input id="mEn" placeholder="Physical Damage Negated"></div>
      <div class="fld"><label>Japanese<small>optional, shown in 日本語 mode</small></label><input id="mJp"></div>
      <div class="sec">Boss placement</div><div class="hint">The game data does not say which enemy is in which stage, so match these boss rows (id tied to this dungeon) to a source such as Altema: HP and resistances must agree. Click a quest box, then click a row to add it. Saved in quest_boss_hand.json for ${S.region === "Japan" ? "the Japan" : "the Global"} server only (boss_fix); switch server to place the other.</div>
      <div class="fld"><label>Altema page<small>open the page in your browser, Ctrl+A, Ctrl+C, paste here</small></label><div><textarea id="altTxt" rows="3" placeholder="Paste the whole Altema page for this dungeon"></textarea>
        <div class="nrow"><button class="btn" id="altGo" type="button">Match with game rows</button><span class="hint" id="altMsg"></span></div></div></div>
      <div class="cands">${(d.cands || []).map(c => `<button class="cand" data-cid="${c.id}" title="${AIL.map((a, i) => a + ' ' + c.ail[i] + '%').join(' · ')}">
        ${c.img ? `<img src="${c.img}" alt="">` : '<i></i>'}<span><b>${esc(c.n)}</b> <small>${c.id} · Lv ${c.lv}</small><br>HP ${(+c.hp).toLocaleString()} · ATK ${fmt(c.atk)} · DEF ${fmt(c.def)} · <em>${c.ail.join('/')}</em></span>
        ${c.used ? `<small class="used">${esc(c.used)}</small>` : ''}</button>`).join('') || '<div class="note">No boss rows carry this dungeon\'s or its quests\' ids: the stats are not in the game data.</div>'}</div>
      <div class="hint">Resist order: poison / blind / seal / paralysis / disease / faint / freeze / burn.</div>
      ${d.quests.map(q => `<div class="fld"><label>${esc(q.n)}<small>${q.id}</small></label><div><input data-bf="${q.id}" data-was="${q.boss.map(b => b.e).filter(Boolean).join(', ')}" value="${q.boss.map(b => b.e).filter(Boolean).join(', ')}" placeholder="enemy ids">
        <div class="hint" data-bfi="${q.id}"></div>
        <div class="nrow"><input data-bn="${q.id}" data-was="${esc(q.note ? q.note[0] + '|' + q.note[1] : '')}" value="${esc(q.note ? q.note[1] : '')}" placeholder="Source check, e.g. Altema HP 7,000,000, resists 10/20/150/… = 200080903">
          <label class="ex"><input type="checkbox" data-bx="${q.id}" ${q.note && q.note[0] === 'ok' ? 'checked' : ''}> exact match</label></div></div></div>`).join('')}
      <div class="hint">Exact match (HP and every resistance the same) = confirmed. Not exact = saved as Needs confirmation and shown on the Boss check.</div>`;
  }
  if ((r.steps || []).some(s => s[0] === 'hero')) body += `<div class="sec">Protagonist card</div><div class="note">Missing in modal.js: ▶ Run fix adds it.</div>`;
  if (!body) body = '<div class="note" style="margin-top:12px">Nothing to edit by hand for this one.</div>';
  modal(`<header><h2>Edit ${esc(r.name)}</h2><div>${r.id} · blank boxes are skipped · Save writes the files, then the rebuild they need runs</div></header>
    <div class="mbody">${body}</div><footer><span class="msg" id="eMsg"></span><button class="btn" data-close>Cancel</button><button class="btn p" id="eSave">Save + rebuild</button></footer>`);
  let lastBf = $('#mbox').querySelector('[data-bf]');
  $('#mbox').querySelectorAll('[data-bf]').forEach(inp => inp.addEventListener('focus', () => lastBf = inp));
  $('#mbox').querySelectorAll('[data-cid]').forEach(c => c.onclick = () => {
    if (!lastBf) return;
    const ids = lastBf.value.split(/[ ,]+/).filter(Boolean);
    if (!ids.includes(c.dataset.cid)) ids.push(c.dataset.cid);
    lastBf.value = ids.join(', '); lastBf.dispatchEvent(new Event('change')); lastBf.focus();
  });
  if ($('#altGo')) $('#altGo').onclick = async () => {
    const msg = $('#altMsg'); msg.textContent = '…';
    try {
      const m = await api('/api/altema', { region: S.region, id: r.id, text: $('#altTxt').value });
      m.quests.forEach(x => {
        const f = $(`[data-bf="${x.qid}"]`);
        if (x.exact && f) { f.value = x.ids.join(', '); f.dispatchEvent(new Event('change')); }
        if ($(`[data-bn="${x.qid}"]`)) $(`[data-bn="${x.qid}"]`).value = x.note;
        if ($(`[data-bx="${x.qid}"]`)) $(`[data-bx="${x.qid}"]`).checked = x.exact;
      });
      const ok = m.quests.filter(x => x.exact).length;
      msg.textContent = m.found ? `${m.found} quests read: ${ok} exact, ${m.quests.length - ok} need confirmation. Check, then Save + rebuild.` : 'No quest boss tables found in the pasted text.';
    } catch (e) { msg.textContent = e.message; }
  };
  $('#mbox').querySelectorAll('[data-bf]').forEach(inp => inp.onchange = async () => {
    const out = $(`[data-bfi="${inp.dataset.bf}"]`), ids = inp.value.split(/[ ,]+/).filter(Boolean);
    out.textContent = '…';
    const got = await Promise.all(ids.map(id => api(`/api/enemy?region=${S.region}&id=${id}`).catch(e => ({ error: e.message }))));
    out.innerHTML = got.map((g, i) => g.error ? `<span style="color:var(--bad)">${esc(ids[i])}: not found</span>` : `${g.id}: HP ${fmt(g.hp)} · ATK ${fmt(g.attack)} · DEF ${fmt(g.deffence)}${g.is_boss ? ' · boss' : ''}`).join('<br>');
  });
  $('#eSave').onclick = async () => {
    const v = s => [...$('#mbox').querySelectorAll(s)];
    const b = { kind: r.kind, id: r.id, region: S.region, rk: r.rk };
    const date = $('#eDate'); if (date && date.value.trim() && date.value.trim() !== info.date) b.date = date.value.trim();
    b.en = v('[data-en]').map(i => [info.en[+i.dataset.en][1], i.value]);
    b.menu = info.menu.map((x, i) => [x[1], v(`[data-menu="${i}"]`).map(e => e.value)]);
    b.battle = info.battle.map((x, i) => [x[1], $(`[data-bfix="${i}"]`).value, $(`[data-ben="${i}"]`).value]);
    b.bossText = v('[data-bt]').map(i => [info.boss_ja[+i.dataset.bt], i.value]);
    const me = $('#mEn'); if (me && me.value.trim() && $('#mBoss').value) b.mechAdd = { [$('#mBoss').value]: [[me.value.trim(), $('#mJp').value.trim()]] };
    b.bossNote = {}; v('[data-bn]').forEach(i => { const ok = $(`[data-bx="${i.dataset.bn}"]`).checked, now = (ok ? 'ok' : 'pending') + '|' + i.value.trim();
      if (i.value.trim() ? now !== i.dataset.was : i.dataset.was) b.bossNote[i.dataset.bn] = [ok, i.value.trim()]; });
    b.bossFix = {}; v('[data-bf]').forEach(i => { const now = i.value.split(/[ ,]+/).filter(Boolean).join(', '); if (now !== i.dataset.was) b.bossFix[i.dataset.bf] = now.split(', ').filter(Boolean); });
    try {
      const res = await api('/api/edit', b);
      if (!res.done.length) { $('#modal').hidden = true; return toast('Nothing changed', 'All boxes were blank.'); }
      $('#modal').hidden = true; toast('Saved', res.done.join(' · '));
      confirmRun(res.steps, `${r.name} (after edit)`);
    } catch (e) { $('#eMsg').textContent = e.message; }
  };
}

/* ------------------------------------------------------------------ palette */
const pal = { items: [], i: 0 };
function openPal() { $('#pal').hidden = false; const i = $('#palIn'); i.value = ''; palFill(''); i.focus(); }
function closePal() { $('#pal').hidden = true; }
function palFill(q) {
  q = q.trim().toLowerCase();
  const hl = s => q ? esc(s).replace(new RegExp('(' + q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + ')', 'ig'), '<mark>$1</mark>') : esc(s);
  const items = [];
  if (q) for (const k of ['units', 'equips', 'quests']) {
    rows(k).filter(r => (r.name + ' ' + r.jpname + ' ' + r.id + ' ' + r.base).toLowerCase().includes(q)).slice(0, k === 'units' ? 6 : 4)
      .forEach(r => items.push({ g: KIND_NAME[k], img: r.icon, t: hl(r.name), s: `${r.id} · ${r.rar} · ${r.prob ? r.prob + ' problem' + (r.prob > 1 ? 's' : '') : 'all good'}`, r }));
  }
  const top = items.find(x => x.r);
  if (top) {
    const r = top.r, nm = esc(r.name);
    if (r.steps.length) items.push({ g: 'Actions', sy: '▶', t: `Fix everything for ${nm}`, s: 'runs the fix plan', run: () => confirmRun(r.steps, `${r.id} ${r.name}`), key: '⇧ ↵' });
    items.push({ g: 'Actions', sy: '↗', t: `Open ${nm} on the dev site`, s: r.link.replace('https://', ''), run: () => api('/api/open', { url: r.link }), key: 'Ctrl ↵' });
    items.push({ g: 'Actions', sy: '✎', t: `Edit ${nm}`, s: 'release date, English, subtitles, boss gimmicks', run: () => openEditor(r) });
    if (r.kind === 'units' && r.cells.Voice[0] === 'ok') items.push({ g: 'Actions', sy: '♪', t: `Play ${nm}'s voice lines`, s: `GS-voice/${r.base}`, run: async () => { S.sel = r; await openPanel(r); setTimeout(() => $('#vAll') && $('#vAll').click(), 400); } });
  }
  const cmds = [['◎', 'Go to Overview', () => go('overview')], ['◆', 'Go to Units', () => go('units')], ['⬡', 'Go to Equips', () => go('equips')], ['⚑', 'Go to Quests', () => go('quests')],
    ['⇄', 'Compare servers', () => go('compare')], ['✦', 'New game data', () => go('update')], ['⟳', 'Re-check now', () => load(true)],
    ['🌐', `Switch to ${S.region === 'Japan' ? 'Global' : 'Japan'}`, () => setRegion(S.region === 'Japan' ? 'Global' : 'Japan')]];
  cmds.filter(c => !q || c[1].toLowerCase().includes(q)).forEach(c => items.push({ g: 'Commands', sy: c[0], t: hl(c[1]), s: '', run: c[2] }));
  pal.items = items; pal.i = 0;
  let g = '';
  $('#palList').innerHTML = items.map((x, i) => (x.g !== g ? `<div class="pgrp">${(g = x.g)}</div>` : '') +
    `<div class="it ${i === 0 ? 'on' : ''}" data-i="${i}">${x.img ? `<img src="${x.img}" alt="">` : `<div class="sy">${x.sy || '?'}</div>`}<div class="t">${x.t}<span>${esc(x.s)}</span></div>${x.key ? `<kbd>${x.key}</kbd>` : ''}</div>`).join('') || '<div class="empty">No match</div>';
}
function palPick(i, mode) {
  const x = pal.items[i]; if (!x) return; closePal();
  if (x.r) {
    if (mode === 'fix') return x.r.steps.length ? confirmRun(x.r.steps, `${x.r.id} ${x.r.name}`) : toast('Nothing to run', 'Needs a hand edit or new game data.');
    if (mode === 'site') return api('/api/open', { url: x.r.link });
    if (S.view !== x.r.kind) go(x.r.kind, { keepSel: true });
    S.sel = x.r; openPanel(x.r);
    const el = document.querySelector(`[data-k="${x.r.kind}"][data-id="${x.r.id}"]`); el && (el.scrollIntoView({ block: 'center' }), el.classList.add('sel'));
  } else x.run();
}
$('#palIn').addEventListener('input', e => palFill(e.target.value));
$('#palIn').addEventListener('keydown', e => {
  const n = pal.items.length;
  if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); pal.i = (pal.i + (e.key === 'ArrowDown' ? 1 : -1) + n) % n; document.querySelectorAll('.it').forEach(x => x.classList.toggle('on', +x.dataset.i === pal.i)); document.querySelector('.it.on')?.scrollIntoView({ block: 'nearest' }); }
  else if (e.key === 'Enter') { e.preventDefault(); palPick(pal.i, e.shiftKey ? 'fix' : e.ctrlKey ? 'site' : ''); }
  else if (e.key === 'Escape') closePal();
});
$('#palList').addEventListener('click', e => { const it = e.target.closest('.it'); if (it) palPick(+it.dataset.i); });
$('#pal').addEventListener('mousedown', e => { if (e.target.id === 'pal') closePal(); });
$('#searchBtn').onclick = openPal;
document.addEventListener('keydown', e => {
  if ((e.ctrlKey && e.key.toLowerCase() === 'k') || (e.key === '/' && !e.target.matches('input,textarea,select'))) { e.preventDefault(); openPal(); }
  else if (e.key === 'Escape') { if (!$('#modal').hidden) $('#modal').hidden = true; else if (!$('#pal').hidden) closePal(); else if (!$('#panel').hidden) closePanel(); }
  else if (e.key === 'F5') { e.preventDefault(); load(true); }
});

/* ------------------------------------------------------------------ start */
function setRegion(v) { if (v === S.region) return; S.region = v; localStorage.setItem('dc.region', v); S.sel = null; S.data = null; S.cmp = null; closePanel(); load(false); }
$('#region').onclick = e => { const b = e.target.closest('button'); if (b) setRegion(b.dataset.v); };
$('#nav').onclick = e => { const a = e.target.closest('a[data-v]'); if (a) go(a.dataset.v); };
(async () => {
  const P = new URLSearchParams(location.search);   // deep links: ?view=quests&sel=492&q=… (also used for screenshots)
  if (P.get('region')) S.region = P.get('region');
  if (P.get('view')) S.view = P.get('view');
  if (P.get('q')) S.q = P.get('q');
  if (P.get('chk') && S.f[S.view]) P.get('chk').split(',').forEach(x => { const [c, v] = x.split(':'); S.f[S.view].chk[c] = v; });   // e.g. chk=Boss:has
  await load(false);
  if (P.get('sel')) { const k = ['units', 'equips', 'quests'].includes(S.view) ? S.view : 'units', r = findRow(k, P.get('sel')); if (r) { S.sel = r; render(); openPanel(r); } }
  if (P.get('pal')) { openPal(); $('#palIn').value = P.get('pal'); palFill(P.get('pal')); }
  if (P.get('edit') && S.sel) openEditor(S.sel);
  try {   // heads-up when the drive has newer game data than the site, and how many units are new since the last check
    const u = await api('/api/update?region=' + S.region);
    if (u.why.startsWith('new since') && u.units.length) $('#n-update').textContent = u.units.length, $('#n-update').className = 'new';
    if (u.fresh_data) toast('New game data on ' + (u.src || '').slice(0, 2), 'The drive has newer files than the site data. Click to see what is new.', () => go('update'), 12000);
  } catch (e) { /* drive missing: nothing to say */ }
})();

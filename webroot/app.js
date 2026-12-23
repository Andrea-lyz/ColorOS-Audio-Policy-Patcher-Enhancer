'use strict';
// Web page of the module inside KernelSU. All changes go through common/webui.sh.
const ksu = window.ksu;
const $ = id => document.getElementById(id);

let moduleDir = '/data/adb/modules/coloros_music_enhance';
try { moduleDir = JSON.parse(ksu.moduleInfo()).moduleDir || moduleDir; } catch { }

let calls = 0;
// ksu.exec holds the whole page until the command has ended, so that a switch cannot even move; ksu.spawn does
// not. It passes the output on line by line, each line costs a little.
function exec(command) {
  return new Promise((resolve, reject) => {
    const name = `cme_${++calls}`;
    const end = (code, out, err) => {
      setTimeout(() => delete window[name], 1000);      // spawn reports a failure twice
      if (code === 0) resolve(out); else reject(new Error((err || '').trim() || '没有成功，请查看模块日志'));
    };
    const out = [], err = [];
    const stream = lines => ({ emit: (event, line) => { if (event === 'data') lines.push(line); } });
    try {
      if (ksu.spawn) {
        window[name] = {
          stdout: stream(out), stderr: stream(err),
          emit: (event, code) => { if (event === 'exit') end(code, out.join('\n'), err.join('\n')); },
        };
        ksu.spawn(command, '[]', '{}', name);
      } else {
        window[name] = end;
        ksu.exec(command, '{}', name);
      }
    } catch { delete window[name]; reject(new Error('请在 KernelSU 管理器里打开')); }
  });
}
// Arguments are only package names, numbers and fixed words; common/webui.sh checks them again.
const module = (...args) => exec(`sh '${moduleDir}/common/webui.sh' ${args.join(' ')}`);

// One change at a time, in the order they were made. The page shows a change at once and is ahead of the module
// until the last one is through; only then load() may take over what the module says.
let queue = Promise.resolve();
let changes = 0, waiting = 0, reread = false;
// args may be a function that says at its turn what is left to do, or nothing. Resolves to whether it worked.
function change(args, done) {
  changes++;
  waiting++;
  queue = queue.then(async () => {
    let ok = true;
    try {
      const now = typeof args === 'function' ? args() : args;
      if (now) await module(...now);
      if (done) toast(done);
    } catch (error) {
      ok = false;
      reread = true;
      toast(error.message);
    }
    waiting--;
    if (reread) await load();
    return ok;
  });
  return queue;
}

let toastTimer;
function toast(text) {
  $('toast').textContent = text;
  $('toast').classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $('toast').classList.remove('show'), 2600);
}

function el(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (key in node) node[key] = value; else node.setAttribute(key, value);
  }
  node.append(...children);
  return node;
}

// ---- links ----
const LINKS = {
  github: ['https://github.com/Andrea-lyz'],
  coolapk: ['coolmarket://u/675530', 'https://www.coolapk.com/u/675530'],
  repo: ['https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer'],
  releases: ['https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases'],
  issues: ['https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/issues'],
  license: ['https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/blob/main/LICENSE'],
  dolby: ['https://github.com/Andrea-lyz/dolby-pjz110-fix'],
  nomount: ['https://github.com/maxsteeel/nomount'],
};
// The first address is for the app, the second one for when it is not installed. "am start" does not
// always report a failure in its exit code.
function openLink(name) {
  const start = url => `! am start -a android.intent.action.VIEW -d '${url}' 2>&1 | grep -q Error`;
  exec(`{ ${LINKS[name].map(start).join('; } || { ')}; }`).catch(() => toast('没有能打开它的应用'));
}

// ---- app names and icons ----
const labels = new Map();
const BLANK = 'data:image/svg+xml,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 42 42"><path d="M17 28V14l11-2v14" fill="none" stroke="#a09d92" stroke-width="2"/><circle cx="14" cy="28" r="3" fill="#a09d92"/><circle cx="25" cy="26" r="3" fill="#a09d92"/></svg>');
function readLabels(packages) {
  const missing = packages.filter(p => !labels.has(p));
  if (!missing.length) return;
  try {
    for (const info of JSON.parse(ksu.getPackagesInfo(JSON.stringify(missing)))) {
      if (info.packageName) labels.set(info.packageName, info.appLabel || info.packageName);
    }
  } catch { }
  for (const p of missing) if (!labels.has(p)) labels.set(p, p);
}
const label = p => labels.get(p) || p;
function setIcon(img, p) {
  img.className = '';
  img.onerror = () => { img.onerror = null; img.src = BLANK; img.className = 'blank'; };
  img.src = `ksu://icon/${p}`;
  return img;
}
const icon = p => setIcon(el('img', { alt: '', loading: 'lazy' }), p);

// ---- controls ----
const decibel = v => `${v > 0 ? '+' : v < 0 ? '−' : ''}${Math.abs(v)} dB`;

function segments(name, options, value, choose) {
  const box = el('div', { className: 'segments', role: 'radiogroup', 'aria-label': name });
  for (const [key, text] of options) {
    box.append(el('button', {
      type: 'button', role: 'radio', 'aria-checked': String(key === value), textContent: text,
      onclick(event) {
        if (event.currentTarget.getAttribute('aria-checked') === 'true') return;
        for (const b of box.children) b.setAttribute('aria-checked', String(b === event.currentTarget));
        choose(key);
      },
    }));
  }
  return box;
}

function slider(name, value, commit) {
  const output = el('output', {});
  const input = el('input', { type: 'range', min: -12, max: 12, step: 1, 'aria-label': name });
  const show = () => {
    const v = Number(input.value), at = (v + 12) / 24 * 100;
    // the thumb's centre does not reach the ends of the track
    const x = `calc(${at}% + ${(12 - at * .24).toFixed(2)}px)`;
    input.style.setProperty('--from', v < 0 ? x : '50%');
    input.style.setProperty('--to', v < 0 ? '50%' : x);
    output.textContent = decibel(v);
    input.setAttribute('aria-valuetext', decibel(v));
  };
  input.value = value;
  input.oninput = show;
  input.onchange = () => commit(input.value);     // keyboard and screen reader
  show();

  // A finger that scrolls the page or just rests here must not move the slider: it follows a sideways
  // drag, by the distance moved. When the page starts to scroll the browser sends pointercancel.
  const track = el('div', { className: 'track' }, input);
  let drag;
  const stop = keep => {
    if (!drag) return;
    const { active, from } = drag;
    drag = null;
    track.classList.remove('dragging');
    if (!active) return;
    if (!keep) { input.value = from; show(); }
    if (input.value !== from) commit(input.value);
  };
  track.onpointerdown = event => {
    if (event.isPrimary && event.button === 0) drag = { x: event.clientX, y: event.clientY, from: input.value, active: false };
  };
  track.onpointermove = event => {
    if (!drag || !event.isPrimary) return;
    const x = event.clientX - drag.x, y = event.clientY - drag.y;
    if (!drag.active) {
      if (Math.abs(x) < 8 || Math.abs(x) < Math.abs(y) * 1.5) return;
      drag.active = true;
      drag.x = event.clientX;
      track.setPointerCapture(event.pointerId);
      track.classList.add('dragging');
      return;
    }
    input.value = Number(drag.from) + Math.round(x / (track.clientWidth - 24) * 24);
    show();
  };
  track.onpointerup = () => stop(true);
  track.onpointercancel = () => stop(false);
  return el('div', { className: 'slider' }, track, output);
}

// Volume choice with a slider that is only there when a number is chosen.
function volumeControl(name, modes, value, commit) {
  const box = el('div', { className: 'volume' });
  const isNumber = v => v !== 'global' && v !== 'off';
  let number = isNumber(value) ? value : '0';
  const draw = current => {
    box.querySelector('.slider')?.remove();
    if (isNumber(current)) box.append(slider(name, current, v => { number = v; commit(v); }));
  };
  box.append(segments(name, modes, isNumber(value) ? 'number' : value, mode => {
    const next = mode === 'number' ? number : mode;
    draw(next);
    commit(next);
  }));
  draw(value);
  return box;
}

// ---- state ----
let state = { apps: [], playing: [], policy: [], stereo: {}, own: {} };
function parse(text) {
  const result = { apps: [], playing: [], policy: [], stereo: {}, own: {} };
  for (const line of text.split('\n')) {
    if (line.startsWith('app|')) {
      const [, name, route, volume, id] = line.split('|');
      result.apps.push({ name, route, volume, id });
    } else if (line.startsWith('play|')) {
      const [, uid, output, format, rate, volume, device] = line.split('|');
      result.playing.push({ uid: Number(uid) % 100000, output, format, rate: Number(rate), volume, device });
    } else if (line.startsWith('policy|')) {
      const [, name, stereo, own] = line.split('|');
      result.policy.push(name);
      result.stereo[name] = stereo;
      result.own[name] = own;
    } else if (line.includes('=')) {
      // "policy|" lines are the list, "policy=" is its status
      result[line.slice(0, line.indexOf('=')).replace(/^policy$/, 'policyStatus')] = line.slice(line.indexOf('=') + 1);
    }
  }
  return result;
}

const working = () => state.record === 'active';

function drawApps() {
  const list = $('apps');
  list.replaceChildren();
  if (!state.apps.length) {
    list.append(el('div', { className: 'card empty' }, el('p', { textContent: '还没有添加播放器' }),
      el('button', { className: 'primary', type: 'button', textContent: '添加播放器', onclick: pickPlayer })));
    return;
  }
  readLabels(state.apps.map(a => a.name));
  const first = state.apps.filter(a => a.name === pinned);
  for (const app of [...first, ...state.apps.filter(a => a.name !== pinned)]) list.append(appCard(app));
}

// Cards are folded. The player that is playing when the page is opened comes first, unfolded.
const unfolded = new Set();
let pinned;
function pinPlaying() {
  if (pinned !== undefined) return;
  pinned = state.playing.map(p => state.apps.find(a => Number(a.id) === p.uid)).find(Boolean)?.name || '';
  if (pinned) unfolded.add(pinned);
}

// Players such as Tidal keep one output for songs of the same format that follow each other.
const ROUTE_SAVED = '已保存，手动切歌后生效';

const TRASH = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M9 7V4.500h6V7M6.500 7l.8 12.500h9.400L17.500 7M10.200 11v5M13.800 11v5"/></svg>';

function appCard(app) {
  const summary = el('p', { className: 'note' });
  const summarise = () => {
    summary.textContent = [app.route === 'default' ? '默认' : app.route === 'all' && state.lab === '1' ? '全部直通' : '直通',
      app.volume === 'global' ? '音量跟随通用' : app.volume === 'off' ? '音量不补偿' : `音量 ${decibel(Number(app.volume))}`].join(' · ');
  };
  summarise();
  const save = done => { summarise(); change(['app', app.name, app.route, app.volume], done); };
  const note = el('p', { className: 'note' });
  const explain = () => {
    note.textContent = !app.id ? '没有安装，重新装上后重启一次即可。'
      : app.route === 'default' ? '照系统原样。播放器自己申请直通时（如椒盐音乐的 Direct PCM）仍会直通。'
      : '';
    note.hidden = !note.textContent;
  };
  explain();
  // Only with the experimental option: which songs go direct.
  const rates = el('div', { className: 'field' }, el('span', { textContent: '扬声器上哪些歌曲直通' }));
  const drawRates = () => {
    rates.hidden = state.lab !== '1' || app.route === 'default';
    rates.replaceChildren(rates.firstChild, segments('扬声器上哪些歌曲直通', [['direct', '88.2 kHz 起'], ['all', '所有采样率']], app.route, route => {
      app.route = route;
      save(ROUTE_SAVED);
    }));
  };
  drawRates();
  const top = el('button', { className: 'app-top', type: 'button' }, icon(app.name),
    el('div', { className: 'app-title' }, el('h3', { textContent: label(app.name) }), summary));
  const remove = el('button', {
    className: 'remove-app', type: 'button',
    onclick() {
      state.apps = state.apps.filter(a => a !== app);
      unfolded.delete(app.name);
      drawApps();
      change(['remove', app.name], `已移除 ${label(app.name)}`);
    },
  });
  remove.innerHTML = `${TRASH}移除播放器`;
  const body = el('div', {},
    el('div', { className: 'field' }, el('span', { textContent: '走法' }),
      segments('走法', [['default', '默认'], ['direct', '直通']], app.route === 'default' ? 'default' : 'direct', route => {
        app.route = route;
        explain();
        drawRates();
        save(ROUTE_SAVED);
      }), note),
    rates,
    el('div', { className: 'field' }, el('span', { textContent: '直通时的音量补偿' }),
      volumeControl(`${label(app.name)} 音量补偿`, [['global', '跟随通用'], ['number', '单独调'], ['off', '不补偿']], app.volume,
        volume => { app.volume = volume; save(); })));
  if (app.name === TIDAL && state.tidal && state.tidal !== 'none') body.append(tidalSwitch());
  body.append(remove);
  const card = el('article', { className: 'card app' }, top, el('div', { className: 'app-body' }, body));
  const fold = () => {
    card.classList.toggle('open', unfolded.has(app.name));
    top.setAttribute('aria-expanded', String(unfolded.has(app.name)));
  };
  top.onclick = () => {
    if (!unfolded.delete(app.name)) unfolded.add(app.name);
    fold();
  };
  fold();
  return card;
}

// Only on Tidal's own card.
const TIDAL = 'com.aspiro.tidal';
function tidalSwitch() {
  const other = state.tidal === 'other';
  return el('label', { className: 'row extra' },
    el('div', {}, el('h3', { textContent: '24 位输出' }), el('p', {
      className: 'note',
      textContent: other ? 'Tidal 里已有别的开关覆盖，为免弄丢它们，这里不改。'
        : 'Tidal 默认把 24 位歌曲截成 16 位再播放，打开后完整输出。切换时会关掉 Tidal。',
    })),
    el('input', {
      type: 'checkbox', role: 'switch', checked: state.tidal === 'on', disabled: other,
      onchange(event) {
        state.tidal = event.currentTarget.checked ? 'on' : 'off';
        change(['tidal', state.tidal], `已${state.tidal === 'on' ? '打开' : '关闭'}，重新打开 Tidal 即可`);
      },
    }));
}

function drawCommon() {
  $('common-volume').replaceChildren(volumeControl('直通音量', [['number', '自动'], ['off', '不补偿']], state.volume, value => {
    state.volume = value;
    change(['volume', value]);
  }));
  $('direct').checked = state.direct === '1';
  $('resampler').checked = state.resampler === '1';
  $('scope').textContent = state.lab === '1' ? '不走直通的：杜比和多声道的歌曲，以及有线耳机和蓝牙。'
    : '不走直通的：杜比和多声道的歌曲、扬声器上 44.1 / 48 kHz 的歌曲，以及有线耳机和蓝牙。';
}

function drawNow() {
  // Sounds of the system itself have no app and are not shown.
  const nameOf = uid => state.apps.find(a => Number(a.id) === uid)?.name || (uid >= 10000 && uids.get(uid));
  const app = state.playing.find(p => nameOf(p.uid));
  $('now').hidden = !app;
  if (!app) return;
  const name = nameOf(app.uid);
  readLabels([name]);
  $('now-name').textContent = label(name);
  if ($('now-icon').dataset.name !== name) {
    $('now-icon').dataset.name = name;
    setIcon($('now-icon'), name);
  }
  const direct = app.output === 'direct_pcm_out', offload = app.output === 'compress_offload_out';
  const bits = { PCM_16_BIT: '16 位', PCM_24_BIT_PACKED: '24 位', PCM_8_24_BIT: '24 位', PCM_32_BIT: '32 位', PCM_FLOAT: '浮点' }[app.format];
  const volume = Number(app.volume);
  $('now-detail').textContent = [`${app.rate / 1000} kHz`, bits,
    direct && Number.isFinite(volume) ? `${volume.toFixed(1).replace('-', '−')} dB` : ''].filter(Boolean).join(' · ');
  $('now-tag').textContent = direct ? '直通' : offload ? '硬件解码' : '混音';
  $('now-tag').className = direct ? 'tag on' : 'tag';
}

// ---- system effects ----
const MODELS = {
  heytap: ['com.heytap.music', '音乐', '系统自带的音乐播放器。'],
  qqmusic: ['com.tencent.qqmusic', 'QQ音乐', '默认，以前的版本一直用它。'],
  netease: ['com.netease.cloudmusic', '网易云音乐', '和 QQ音乐基本相同。'],
};
const RESTART = '已保存，重启后生效';
function policyChange(args) {
  drawEffect();
  reread = true;
  change(args).then(ok => { if (ok && !waiting && Number(state.policypending)) toast(RESTART); });
}

// What the module has for each app. Tapping a switch several times in a row only sends the last position.
let saved = {};
function stereoChange(name) {
  reread = true;
  change(() => {
    if (saved[name] === state.stereo[name]) return null;
    saved[name] = state.stereo[name];
    return ['stereo', name, saved[name]];
  }).then(ok => {
    if (!ok || waiting) return;
    toast(Number(state.policypending) ? RESTART : `已${state.stereo[name] === '1' ? '打开' : '关闭'}，手动切歌后生效`);
  });
}

// What the system's own policies have for an app: full, part or nothing. It is the same until the next boot.
const stock = new Map();
async function readStock() {
  try {
    for (const line of (await module('stock')).split('\n')) {
      const [kind, support, names] = line.split('|');
      if (kind === 'stock') for (const name of names.split(' ')) stock.set(name, support);
    }
    if (state.version) drawEffect();
  } catch { }
}
const SUPPORT = { full: '系统已支持，原有设置不变', part: '系统支持一部分，缺的照模板补上' };

function stereoSwitch(name) {
  return el('label', { className: 'row stereo' },
    el('span', { textContent: '双声道空间音频' },
      ...(state.own[name] === 'holo' ? [el('small', { textContent: '关闭时仍参与系统的全息音频' })] : [])),
    el('input', {
      type: 'checkbox', role: 'switch', checked: state.stereo[name] === '1', disabled: !(name in state.stereo),
      'aria-label': `${label(name)} 双声道空间音频`,
      onchange(event) {
        state.stereo[name] = event.currentTarget.checked ? '1' : '0';
        stereoChange(name);
      },
    }));
}

function drawEffect() {
  const text = state.policyStatus || '重启后显示状态';
  $('policy-status').textContent = text;
  $('policy-dot').className = text === '策略已就绪' ? 'good' : '';
  readLabels(state.policy);
  $('policy-apps').replaceChildren(...state.policy.flatMap(name => [el('div', { className: 'item' }, icon(name),
    el('span', {}, el('b', { textContent: label(name) }), el('small', { textContent: name }),
      ...(stock.has(name) ? [el('small', { textContent: SUPPORT[stock.get(name)] })] : [])),
    el('button', {
      className: 'remove', type: 'button', innerHTML: TRASH, 'aria-label': `移除 ${label(name)}`,
      onclick() {
        if (state.policy.length === 1) { toast('至少要留一个应用'); return; }
        state.policy = state.policy.filter(n => n !== name);
        policyChange(['policy', 'remove', name]);
      },
    })), stereoSwitch(name)]));
  $('templates').replaceChildren(...Object.entries(MODELS).map(([key, [name, title, note]]) => el('button', {
    className: 'item', type: 'button', role: 'radio', 'aria-checked': String(state.template === key),
    onclick() {
      if (state.template === key) return;
      state.template = key;
      policyChange(['template', key]);
    },
  }, icon(name), el('span', {}, el('b', { textContent: title }), el('small', { textContent: note })))));
}

function drawRestart() {
  const direct = Boolean(state.record) && (state.record === 'off') === (state.direct === '1');
  for (const [page, needed] of [['direct', direct], ['effect', Number(state.policypending) === 1]]) {
    const box = document.querySelector(`#page-${page} .restart`);
    box.hidden = !needed;
    if (!needed) continue;
    // two taps, so that a slip does not reboot the phone
    const button = el('button', { className: 'primary', type: 'button', textContent: '重启' });
    let timer;
    button.onclick = () => {
      if (timer) { exec('svc power reboot || reboot').catch(error => toast(error.message)); return; }
      button.textContent = '再点一次重启';
      timer = setTimeout(() => { timer = 0; button.textContent = '重启'; }, 3000);
    };
    box.replaceChildren(el('span', { textContent: '有改动，重启后生效' }), button);
  }
}

function drawAbout() {
  $('lab').checked = state.lab === '1';
  if (state.version) $('version').textContent = `当前 ${state.version}`;
  $('system').textContent = (state.system || '').replace('_', ' · ');
  $('dolby').textContent = state.dolby ? `已装 ${state.dolby}` : '';
  $('dolby').hidden = !state.dolby;
}

// Only what is new: drawing a list again would cut off the movement of the switch that was just tapped.
function draw(isNew) {
  $('status').textContent = state.status || '';
  $('dot').className = working() ? 'good' : state.record === 'off' ? '' : 'bad';
  if (isNew('apps', 'lab', 'tidal')) drawApps();
  if (isNew('volume', 'direct', 'resampler', 'lab')) drawCommon();
  drawNow();
  if (isNew('policy', 'stereo', 'own', 'template', 'policyStatus')) drawEffect();
  if (isNew('record', 'direct', 'policypending')) drawRestart();
  drawAbout();
}

async function load() {
  if (waiting) { reread = true; return; }
  reread = false;
  const before = changes;
  try {
    const next = parse(await module('state'));
    if (changes !== before) { await load(); return; }       // out of date already
    const first = !state.version, fresh = new Set();
    for (const key in next) {
      if (first || JSON.stringify(next[key]) !== JSON.stringify(state[key])) fresh.add(key); else next[key] = state[key];
    }
    state = next;
    saved = { ...state.stereo };
    pinPlaying();
    draw((...keys) => keys.some(key => fresh.has(key)));
  } catch (error) {
    $('status').textContent = error.message;
    $('dot').className = 'bad';
  }
}

// Names for players that are not in the list
const uids = new Map();
async function readUids() {
  try {
    for (const app of (await exec("awk '{printf \"%s %s;\", $1, $2} END {print \"\"}' /data/system/packages.list")).split(';')) {
      const [name, uid] = app.split(' ');
      if (name) uids.set(Number(uid) % 100000, name);
    }
  } catch { }
}

let refreshing = false;
async function refresh() {
  if (refreshing || document.hidden || $('page-direct').hidden) return;
  refreshing = true;
  try {
    state.playing = parse(await module('playing')).playing;
    drawNow();
  } catch { }
  refreshing = false;
}

// ---- adding an app ----
const PLAYERS = ['com.salt.music', 'com.aspiro.tidal', 'com.apple.android.music', 'com.spotify.music', 'com.qobuz.music',
  'com.amazon.mp3', 'com.tencent.qqmusic', 'com.netease.cloudmusic', 'com.kugou.android', 'cmccwm.mobilemusic', 'com.heytap.music',
  'com.maxmpz.audioplayer', 'com.neutroncode.mp', 'com.extreamsd.usbaudioplayerpro', 'com.hiby.music', 'com.luna.music',
  'com.roon.mobile', 'com.google.android.apps.youtube.music', 'com.foobar2000.foobar2000', 'org.videolan.vlc'];
let installed;
let picking;      // what the open list is for: { title, has, add, tag }
async function readInstalled() {
  if (installed) return;
  let names;
  try { names = JSON.parse(ksu.listPackages('all')); } catch {
    names = (await exec('pm list packages')).split('\n').map(l => l.replace('package:', '').trim()).filter(Boolean);
  }
  const info = [];
  try { info.push(...JSON.parse(ksu.getPackagesInfo(JSON.stringify(names)))); } catch { }
  for (const i of info) if (i.packageName) labels.set(i.packageName, i.appLabel || i.packageName);
  const system = new Set(info.filter(i => i.isSystem).map(i => i.packageName));
  // package names are pasted into a command line
  installed = names.filter(n => /^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$/.test(n) && (!system.has(n) || PLAYERS.includes(n)))
    .sort((a, b) => label(a).localeCompare(label(b), 'zh-CN'));
}

function drawResults() {
  const query = $('search').value.trim().toLowerCase();
  const found = installed.filter(n => !picking.has(n) && (label(n).toLowerCase().includes(query) || n.toLowerCase().includes(query)));
  const row = name => el('button', { className: 'result', type: 'button', onclick: () => { closePicker(); picking.add(name); } },
    icon(name), el('span', {}, el('b', { textContent: label(name) }), el('small', { textContent: name })),
    ...(picking.tag?.(name) ? [el('em', { className: 'tag', textContent: picking.tag(name) })] : []));
  const players = found.filter(n => PLAYERS.includes(n)), others = found.filter(n => !PLAYERS.includes(n));
  const nodes = [];
  if (players.length) nodes.push(el('p', { className: 'group', textContent: '常见播放器' }), ...players.map(row));
  if (others.length) nodes.push(el('p', { className: 'group', textContent: players.length ? '其他应用' : '应用' }), ...others.map(row));
  if (!nodes.length) nodes.push(el('p', { className: 'empty', textContent: '没有找到' }));
  $('results').replaceChildren(...nodes);
}

const pickPlayer = () => openPicker({ title: '添加播放器', has: n => state.apps.some(a => a.name === n), add: addApp });
const pickEffect = () => openPicker({
  title: '添加应用', has: n => state.policy.includes(n),
  add(name) {
    state.policy = [...state.policy, name];
    delete state.stereo[name];            // not known before the module has it
    policyChange(['policy', 'add', name]);
  },
  tag: n => ({ full: '系统已支持', part: '部分支持' })[stock.get(n)],
});

async function openPicker(purpose) {
  picking = purpose;
  $('picker-title').textContent = purpose.title;
  $('search').value = '';
  $('results').replaceChildren(el('p', { className: 'empty', textContent: '正在读取应用…' }));
  $('picker').showModal();
  history.pushState({ picker: true }, '');
  await new Promise(done => setTimeout(done, 30));
  try { await readInstalled(); drawResults(); } catch (error) { toast(error.message); }
}
function closePicker() { if ($('picker').open) history.back(); }

function addApp(name) {
  const app = { name, route: 'direct', volume: 'global', id: '0' };
  state.apps.push(app);
  unfolded.add(name);
  drawApps();
  $('apps').lastElementChild.scrollIntoView({ block: 'center', behavior: 'smooth' });
  change(['app', name, app.route, app.volume], `${label(name)} 已设为直通，手动切歌后生效`);
}

$('add').onclick = pickPlayer;
$('policy-add').onclick = pickEffect;
for (const b of document.querySelectorAll('[data-link]')) b.onclick = () => openLink(b.dataset.link);
for (const b of document.querySelectorAll('.dock button')) {
  b.onclick = () => {
    for (const other of document.querySelectorAll('.dock button')) {
      const current = other === b;
      if (current) other.setAttribute('aria-current', 'page'); else other.removeAttribute('aria-current');
      $(`page-${other.dataset.page}`).hidden = !current;
    }
    document.body.scrollTo(0, 0);
    refresh();
  };
}
$('close').onclick = closePicker;
$('search').oninput = () => installed && drawResults();
$('picker').onclick = event => { if (event.target === $('picker')) closePicker(); };
$('picker').oncancel = event => { event.preventDefault(); closePicker(); };
window.addEventListener('popstate', () => $('picker').close());
$('direct').onchange = () => {
  state.direct = $('direct').checked ? '1' : '0';
  drawRestart();
  change(['direct', state.direct], RESTART);
};
$('resampler').onchange = () => {
  state.resampler = $('resampler').checked ? '1' : '0';
  change(['resampler', state.resampler], '已保存，手动切歌后生效');
};
$('lab').onchange = () => {
  state.lab = $('lab').checked ? '1' : '0';
  drawApps();
  drawCommon();
  change(['lab', state.lab], state.lab === '1' ? '已打开，去“直通”页给播放器选“所有采样率”' : '已关闭，手动切歌后生效');
};

load();
readUids().then(drawNow);
readStock();
setInterval(refresh, 4000);
document.addEventListener('visibilitychange', refresh);

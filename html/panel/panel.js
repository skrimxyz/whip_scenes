const panel = document.getElementById('panel');
const input = document.getElementById('text');
const count = document.getElementById('count');
const aim = document.getElementById('aim');
const next = document.getElementById('next');
const tabs = [...document.querySelectorAll('.sc-tab')];
const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : null;
let max = 120;
let isOpen = false;
let step = 'edit';
let mode = 'face';
let editing = false;
let reporting = false;
let purpose = 'edit';
const title = document.getElementById('title');
const stay = document.getElementById('stay');
const left = document.getElementById('left');
const removeBtn = document.getElementById('remove');
const pickVerb = document.getElementById('pickVerb');
let minutes = 0;

// colour: ready swatches, plus one of your own picked in HSV; brightness never goes under V_MIN (readable on the plate)
const PRESETS = ['#ffffff', '#ffd166', '#ff9f5a', '#ff6b6b', '#ff7eb6', '#b18cff', '#6cb8ff', '#5fe0b0'];
const V_MIN = 0.35;
const swatches = document.getElementById('swatches');
const picker = document.getElementById('picker');
const sv = document.getElementById('sv');
const hueBar = document.getElementById('hue');
const svKnob = document.getElementById('svKnob');
const hueKnob = document.getElementById('hueKnob');
const hexIn = document.getElementById('hex');
const chip = document.getElementById('chip');
const bgSet = document.getElementById('bgs');
const BG_NAMES = { dark: 'Dark', none: 'None', paper: 'Paper', note: 'Sticky note', tape: 'Tape', sign: 'Metal sign',
    chalk: 'Chalkboard', caution: 'Caution', police: 'Police tape', cardboard: 'Cardboard', receipt: 'Receipt',
    wood: 'Wooden plank', danger: 'Danger sign', screen: 'Screen' };
let bgs = Object.keys(BG_NAMES);
let bgKey = 'dark';
const fontBtn = document.getElementById('fontBtn');
const fontMenu = document.getElementById('fontMenu');
const fontList = document.getElementById('fontList');
const FONT_NAMES = { clean: 'Clean', condensed: 'Condensed', poster: 'Poster', serif: 'Serif', typewriter: 'Typewriter',
    handwritten: 'Handwritten', modern: 'Modern', soft: 'Soft', sport: 'Sport', signage: 'Signage', headline: 'Headline',
    marker: 'Marker', doodle: 'Doodle', comic: 'Comic', elegant: 'Elegant' };
let fonts = Object.keys(FONT_NAMES);
let font = 'clean';
let size = 'medium';
let style = 0;
let align = 'center';
let maxLines = 3;
const alignBtns = [...document.querySelectorAll('.sc-align')];
const styleBtns = [...document.querySelectorAll('.sc-style')];
const sizeBtns = [...document.querySelectorAll('.sc-size')];
let color = '#ffffff';
let hsv = { h: 0, s: 0, v: 1 };
let own = null;

const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const toHex = (r, g, b) => '#' + [r, g, b].map((x) => Math.round(x).toString(16).padStart(2, '0')).join('');

function hsvToHex({ h, s, v }) {
    const f = (n) => { const k = (n + h / 60) % 6; return v - v * s * Math.max(0, Math.min(k, 4 - k, 1)); };
    return toHex(f(5) * 255, f(3) * 255, f(1) * 255);
}

function hexToHsv(hex) {
    const r = parseInt(hex.slice(1, 3), 16) / 255, g = parseInt(hex.slice(3, 5), 16) / 255, b = parseInt(hex.slice(5, 7), 16) / 255;
    const max = Math.max(r, g, b), d = max - Math.min(r, g, b);
    let h = 0;
    if (d) h = 60 * (max === r ? ((g - b) / d) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4);
    return { h: (h + 360) % 360, s: max ? d / max : 0, v: max };
}

const readable = (hex) => /^#[0-9a-f]{6}$/i.test(hex) && hexToHsv(hex).v >= V_MIN - 0.005;

function paint() {
    panel.style.setProperty('--c', color);
    input.style.color = color;
    sv.style.setProperty('--h', hsv.h);
    svKnob.style.left = `${hsv.s * 100}%`;
    svKnob.style.top = `${(1 - (hsv.v - V_MIN) / (1 - V_MIN)) * 100}%`;
    hueKnob.style.left = `${hsv.h / 360 * 100}%`;
    hueKnob.style.setProperty('--c', `hsl(${hsv.h}, 100%, 50%)`);
    if (document.activeElement !== hexIn) hexIn.value = color.slice(1).toUpperCase();
    hexIn.parentElement.classList.remove('bad');
    const isPreset = PRESETS.includes(color);
    if (!isPreset) own = color;
    [...swatches.children].forEach((b) => b.classList.toggle('on', b.dataset.c ? b.dataset.c === color : !isPreset));
    ownBtn.style.setProperty('--c', own || 'var(--ui-surface-solid)');
}

function setColor(hex, from) {
    color = hex.toLowerCase();
    if (from !== 'hsv') hsv = hexToHsv(color);
    paint();
    post('color', { color });
}

PRESETS.forEach((c) => {
    const b = document.createElement('button');
    b.className = 'sc-swatch';
    b.dataset.c = c;
    b.style.setProperty('--c', c);
    b.addEventListener('click', () => { ownToggle(false); setColor(c); input.focus(); });
    swatches.appendChild(b);
});
const ownBtn = document.createElement('button');
ownBtn.className = 'sc-swatch own';
ownBtn.title = 'Your own colour';
swatches.appendChild(ownBtn);

function ownToggle(on) {
    picker.classList.toggle('open', on);
    ownBtn.classList.toggle('open', on);
}
ownBtn.addEventListener('click', () => {
    const on = !picker.classList.contains('open');
    ownToggle(on);
    if (on && own && own !== color) setColor(own);
    else if (on && PRESETS.includes(color)) { hsv = { h: hsv.h, s: Math.max(hsv.s, 0.6), v: 1 }; setColor(hsvToHex(hsv), 'hsv'); }
    if (!on) input.focus();
});

function drag(el, move) {
    el.addEventListener('pointerdown', (e) => {
        el.setPointerCapture(e.pointerId);
        move(e);
        const onMove = (ev) => move(ev);
        const up = () => {
            el.removeEventListener('pointermove', onMove);
            el.removeEventListener('pointerup', up);
            input.focus();
        };
        el.addEventListener('pointermove', onMove);
        el.addEventListener('pointerup', up);
    });
}
drag(sv, (e) => {
    const r = sv.getBoundingClientRect();
    hsv.s = clamp((e.clientX - r.left) / r.width, 0, 1);
    hsv.v = 1 - clamp((e.clientY - r.top) / r.height, 0, 1) * (1 - V_MIN);
    setColor(hsvToHex(hsv), 'hsv');
});
drag(hueBar, (e) => {
    const r = hueBar.getBoundingClientRect();
    hsv.h = clamp((e.clientX - r.left) / r.width, 0, 1) * 359.9;
    setColor(hsvToHex(hsv), 'hsv');
});
hexIn.addEventListener('input', () => {
    const v = hexIn.value.replace(/[^0-9a-f]/gi, '').slice(0, 6);
    hexIn.value = v.toUpperCase();
    const ok = v.length === 6 && readable('#' + v);
    hexIn.parentElement.classList.toggle('bad', v.length === 6 && !ok);
    if (ok) setColor('#' + v);
});
hexIn.addEventListener('blur', () => { hexIn.value = color.slice(1).toUpperCase(); hexIn.parentElement.classList.remove('bad'); });

function post(name, body) {
    if (!resource) return;
    fetch(`https://${resource}/${name}`, { method: 'POST', body: JSON.stringify(body || {}) }).catch(() => {});
}

function scale() {
    document.documentElement.style.setProperty('--ui-scale', String(Math.min(window.innerHeight / 1440, window.innerWidth / 2560)));
}

function counted() {
    const n = [...input.value].length;
    count.textContent = `${n} / ${max}`;
    count.classList.toggle('full', n >= max);
    next.disabled = input.value.trim() === '';
}

function setMode(m) {
    mode = m === 'flat' ? 'flat' : 'face';
    tabs.forEach((t) => t.classList.toggle('on', t.dataset.mode === mode));
}

let lastAim = false;

function heading() {
    if (step === 'pick') return purpose === 'report' ? 'Report a scene' : 'Edit a scene';
    return reporting ? 'Report scene' : editing ? 'Edit scene' : 'Scene';
}

function setStep(s, why) {
    step = s === 'place' || s === 'pick' ? s : 'edit';
    if (step === 'pick') purpose = why === 'report' ? 'report' : 'edit';
    pickVerb.textContent = purpose === 'report' ? 'report' : 'edit';
    panel.classList.toggle('placing', step !== 'edit');
    panel.classList.toggle('picking', step === 'pick');
    title.textContent = heading();
    if (step === 'place') setAim(lastAim);
    input.disabled = step !== 'edit';
    if (step !== 'edit') menu(false);
    if (step === 'edit') setTimeout(() => input.focus(), 30);
}

function setAim(ok) {
    lastAim = !!ok;
    aim.textContent = ok ? 'Shown where you look' : 'Look at a spot near you';
    aim.classList.toggle('ok', !!ok);
}

function setPick(ok) {
    if (purpose === 'report') aim.textContent = ok ? 'Click to report this scene' : 'Look at someone else\'s scene';
    else aim.textContent = ok ? 'Your scene: click to edit it' : 'Look at one of your scenes';
    aim.classList.toggle('ok', !!ok);
}

const PERMANENT = -1;
const span = (m) => m === PERMANENT ? 'Permanent' : m % 60 ? `${m}m` : `${m / 60}h`;
const later = (m) => m === PERMANENT ? 'permanent' : m < 60 ? `${m} min left` : `${Math.floor(m / 60)} h ${m % 60 ? `${m % 60} min ` : ''}left`;

function setMinutes(m) {
    minutes = m;
    [...stay.children].forEach((b) => b.classList.toggle('on', Number(b.dataset.m) === minutes));
}

// new scene: the durations the server allows, the last one picked (or the longest timed); editing: Keep first, as it is
function buildStay(list, m, rest) {
    const all = (Array.isArray(list) ? list : []).filter((x) => Number.isInteger(x) && (x > 0 || x === PERMANENT));
    const longest = all.filter((x) => x > 0).pop() || 0;
    if (editing) all.unshift(0);
    stay.textContent = '';
    all.forEach((x) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'sc-stay-opt';
        b.dataset.m = String(x);
        b.textContent = x === 0 ? 'Keep' : span(x);
        b.title = x === 0 ? 'As long as it has left' : x === PERMANENT ? 'Until it is removed' : `${span(x)} from now`;
        b.addEventListener('click', () => { setMinutes(x); post('minutes', { minutes: x }); input.focus(); });
        stay.appendChild(b);
    });
    left.textContent = editing && Number.isInteger(rest) ? later(rest) : '';
    setMinutes(all.includes(m) ? m : editing ? 0 : longest);
}

function arm(on) {
    removeBtn.classList.toggle('armed', on);
    removeBtn.textContent = on ? 'Sure? Remove' : 'Remove';
}

function buildFonts() {
    fontList.textContent = '';
    fonts.forEach((key) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'sc-font-opt';
        b.dataset.key = key;
        const name = document.createElement('span');
        name.className = 'sc-font-name';
        name.dataset.font = key;
        name.textContent = FONT_NAMES[key] || key;
        const tick = document.createElement('span');
        tick.className = 'sc-font-tick';
        b.append(name, tick);
        b.addEventListener('click', () => { setFont(key); post('font', { font }); menu(false); input.focus(); });
        fontList.appendChild(b);
    });
}

function setFont(key) {
    font = fonts.includes(key) ? key : 'clean';
    input.dataset.font = font;
    [...fontList.children].forEach((b) => b.classList.toggle('on', b.dataset.key === font));
}

function setStyle(n) {
    style = Number.isInteger(n) && n >= 0 && n <= 7 ? n : 0;
    styleBtns.forEach((b) => b.classList.toggle('on', (style & Number(b.dataset.bit)) !== 0));
    input.classList.toggle('bold', (style & 1) !== 0);
    input.classList.toggle('italic', (style & 2) !== 0);
    input.classList.toggle('underline', (style & 4) !== 0);
}

function setAlign(a) {
    align = a === 'left' || a === 'right' ? a : 'center';
    alignBtns.forEach((b) => b.classList.toggle('on', b.dataset.align === align));
    input.style.textAlign = reporting ? '' : align;
}

// the box grows a line for each line of text, up to maxLines
function fitLines() {
    input.rows = Math.max(1, Math.min(maxLines, input.value.split('\n').length));
}

function flipStyle(bit) {
    setStyle(style ^ bit);
    post('style', { style });
}

function buildBgs() {
    bgSet.textContent = '';
    bgs.forEach((key) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'sc-bg';
        b.dataset.bg = key;
        b.title = BG_NAMES[key] || key;
        const a = document.createElement('span');
        a.textContent = 'Aa';
        b.appendChild(a);
        b.addEventListener('click', () => { setBg(key); post('background', { bg: bgKey }); input.focus(); });
        bgSet.appendChild(b);
    });
}

function setBg(key) {
    bgKey = bgs.includes(key) ? key : 'dark';
    [...bgSet.children].forEach((b) => b.classList.toggle('on', b.dataset.bg === bgKey));
}

function setSize(s) {
    size = sizeBtns.some((b) => b.dataset.size === s) ? s : 'medium';
    sizeBtns.forEach((b) => b.classList.toggle('on', b.dataset.size === size));
}

function menu(on) {
    fontMenu.classList.toggle('open', on);
    fontBtn.classList.toggle('open', on);
}

fontBtn.addEventListener('click', (e) => { e.preventDefault(); menu(!fontMenu.classList.contains('open')); });
document.addEventListener('pointerdown', (e) => {
    if (fontMenu.classList.contains('open') && !fontMenu.contains(e.target) && !fontBtn.contains(e.target)) menu(false);
});

function open(o) {
    const { max: limit, mode: m, colors, color: c, font: f, fonts: list, size: s, text } = o;
    editing = o.edit === true;
    reporting = o.report === true;
    panel.classList.toggle('editing', editing);
    panel.classList.toggle('reporting', reporting);
    next.textContent = reporting ? 'Send report' : editing ? 'Save' : 'Place it';
    input.placeholder = reporting ? 'What is wrong with this scene?' : 'What is happening here?';
    arm(false);
    buildStay(o.durations, o.minutes, o.left);
    if (Array.isArray(o.backgrounds) && o.backgrounds.length) bgs = o.backgrounds.filter((k) => typeof k === 'string');
    buildBgs();
    setBg(o.bg);
    setSize(s);
    setStyle(reporting ? 0 : o.style);
    maxLines = reporting ? 1 : Number.isInteger(o.lines) ? o.lines : 3;
    if (Array.isArray(list) && list.length) fonts = list.filter((k) => typeof k === 'string');
    buildFonts();
    setFont(f);
    menu(false);
    max = limit || 120;
    input.maxLength = max * 2;
    input.value = editing && typeof text === 'string' ? [...text].slice(0, max).join('') : '';
    if (reporting) input.dataset.font = 'clean';
    setAlign(o.align);
    fitLines();
    setMode(m);
    panel.classList.toggle('nocolors', !colors);
    ownToggle(false);
    color = readable(c || '') ? c.toLowerCase() : '#ffffff';
    hsv = hexToHsv(color);
    paint();
    if (reporting) input.style.color = '';
    counted();
    setAim(false);
    isOpen = true;
    setStep('edit');
    title.textContent = heading();
    panel.classList.add('open');
}

function close() {
    isOpen = false;
    input.blur();
    panel.classList.remove('open', 'placing');
}

function goOn() {
    if (step === 'edit' && input.value.trim() !== '') post('next');
}

input.addEventListener('input', () => {
    const lines = input.value.split('\n');
    if (lines.length > maxLines) input.value = lines.slice(0, maxLines).join('\n');
    const chars = [...input.value];
    if (chars.length > max) input.value = chars.slice(0, max).join('');
    fitLines();
    counted();
    post('text', { text: input.value });
});

tabs.forEach((t) => t.addEventListener('click', () => {
    setMode(t.dataset.mode);
    post('mode', { mode });
    input.focus();
}));
next.addEventListener('click', goOn);
alignBtns.forEach((b) => b.addEventListener('click', () => { setAlign(b.dataset.align); post('align', { align }); input.focus(); }));
styleBtns.forEach((b) => b.addEventListener('click', () => { flipStyle(Number(b.dataset.bit)); input.focus(); }));
sizeBtns.forEach((b) => b.addEventListener('click', () => { setSize(b.dataset.size); post('size', { size }); input.focus(); }));
document.getElementById('cancel').addEventListener('click', () => post('close'));
document.getElementById('editBtn').addEventListener('click', () => post('pick', { purpose: 'edit' }));
document.getElementById('reportBtn').addEventListener('click', () => post('pick', { purpose: 'report' }));
removeBtn.addEventListener('click', () => {
    if (removeBtn.classList.contains('armed')) post('remove');
    else { arm(true); input.focus(); }
});

// Shift pressed and let go on its own (not for a capital letter or a click) turns the cursor off
let shiftAlone = false;
window.addEventListener('keyup', (e) => {
    if (e.key === 'Shift' && shiftAlone && isOpen && step === 'edit' && !reporting) post('cursor');
    if (e.key === 'Shift') shiftAlone = false;
});
document.addEventListener('pointerdown', () => { shiftAlone = false; });

window.addEventListener('keydown', (e) => {
    if (e.key === 'Shift') { if (!e.repeat) shiftAlone = true; return; }
    shiftAlone = false;
    if (!isOpen || step !== 'edit') return;
    const bit = { b: 1, i: 2, u: 4 }[e.key.toLowerCase()];
    if (e.ctrlKey && bit) { e.preventDefault(); if (!reporting) flipStyle(bit); return; }
    if (e.key === 'Enter' && e.shiftKey) {
        if (reporting || input.value.split('\n').length >= maxLines) e.preventDefault();
        return;
    }
    if (e.key === 'Enter') { e.preventDefault(); goOn(); }
    else if (e.key === 'Escape') { e.preventDefault(); if (fontMenu.classList.contains('open')) menu(false); else post('close'); }
    else if (e.key === 'Tab') { e.preventDefault(); if (!editing && !reporting) { setMode(mode === 'face' ? 'flat' : 'face'); post('mode', { mode }); } }
});

window.addEventListener('message', (e) => {
    const m = e.data || {};
    if (m.t === 'open') open(m);
    else if (m.t === 'close') close();
    else if (m.t === 'step') setStep(m.step, m.purpose);
    else if (m.t === 'mode') setMode(m.mode);
    else if (m.t === 'aim') { if (step === 'pick') lastAim = !!m.ok; else setAim(m.ok); }
    else if (m.t === 'pick') setPick(m.ok);
});

window.addEventListener('resize', scale);
scale();

if (!resource) {
    document.body.style.background = '#3a4250';
    open({ max: 120, mode: 'face', colors: true, color: '#ffffff', durations: [60, 360, 720, 1440, PERMANENT] });
    window.whipScenesDemo = { setStep, setAim, setPick, setMode, setColor, setSize, setStyle, open };
}

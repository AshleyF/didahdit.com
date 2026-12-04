// Browser APIs used by the bundled canvas, backed by the watchOS host.
const host = (name, ...args) => watchHost(JSON.stringify([name, ...args]));
const window = globalThis;
const devicePixelRatio = 1;
const location = { hash: '', search: '' };
var innerWidth = 0;
var innerHeight = 0;
let onload;
let onresize;
let onblur;

const localStorage = {
    getItem(key) { return host('get', key) ?? null; },
    setItem(key, value) { host('set', key, String(value)); },
    removeItem(key) { host('remove', key); }
};

class NoSleep {
    enable() {}
    disable() {}
}

class SpeechSynthesisUtterance {
    constructor(text) { this.text = text; }
}
var speechSynthesis = {
    speak(utterance) { if (utterance.text) host('speak', utterance.text); },
    get speaking() { return host('speaking'); }
};

function watchStopPlayback() {
    stopPhrase();
    _sounder.stop();
    ui.playing = ui.keying = false;
    ui.count = 0;
    redraw();
}

const timers = new Map();
let nextTimer = 0;
function schedule(callback, delay, repeat) {
    const id = ++nextTimer;
    timers.set(id, { callback, delay: Math.max(1, delay || 0), repeat });
    host('schedule', id, timers.get(id).delay);
    return id;
}
function setTimeout(callback, delay) { return schedule(callback, delay, false); }
function setInterval(callback, delay) { return schedule(callback, delay, true); }
function clearTimeout(id) {
    if (timers.delete(id)) host('cancel', id);
}
const clearInterval = clearTimeout;
function watchTimer(id) {
    const timer = timers.get(id);
    if (!timer) return;
    if (timer.repeat) host('schedule', id, timer.delay);
    else timers.delete(id);
    timer.callback();
}

let commands = [];
let path = [];
const context = {
    font: 'normal 10px sans-serif',
    fillStyle: '#000',
    strokeStyle: '#000',
    lineWidth: 1,
    scale() {}, // The site uses an identity scale.
    fillRect(...args) { commands.push(['rect', this.fillStyle, ...args]); },
    fillText(text, x, y, horizontalScale = 1) {
        if (text && Number.isFinite(x) && Number.isFinite(y)) {
            commands.push(['text', this.fillStyle, this.font, text, x, y, horizontalScale]);
        }
    },
    measureText(text) { return host('measure', this.font, text); },
    beginPath() { path = []; },
    moveTo(...args) { path.push(['move', ...args]); },
    lineTo(...args) { path.push(['line', ...args]); },
    arcTo(...args) { path.push(['arcTo', ...args]); },
    arc(...args) { path.push(['arc', ...args]); },
    closePath() { path.push(['close']); },
    fill() { commands.push(['fill', this.fillStyle, path.slice()]); },
    stroke() { commands.push(['stroke', this.strokeStyle, path.slice(), this.lineWidth]); },
    beginClip() { commands.push(['clip', '', path.slice()]); },
    endClip() { commands.push(['restore', '']); }
};

function watchHeaderWidth(x) {
    // watchOS draws its clock above the canvas at the trailing edge.
    return Math.max(1, innerWidth - (innerWidth >= 200 ? 64 : 56) - x);
}

function watchHeaderText(ctx, label, x, top, height, color, weight = 'normal') {
    ctx.font = weight + ' 100px sans-serif';
    const sample = ctx.measureText(label);
    const size = 100 * height / Math.max(1, sample.actualBoundingBoxAscent + sample.actualBoundingBoxDescent);
    ctx.font = weight + ' ' + size + 'px sans-serif';
    ctx.fillStyle = color;
    const metrics = ctx.measureText(label);
    const right = Math.max(1, metrics.actualBoundingBoxRight);
    const scale = Math.min(1, watchHeaderWidth(x) / right);
    const baseline = top + (height + metrics.actualBoundingBoxAscent - metrics.actualBoundingBoxDescent) / 2;
    ctx.fillText(label, x, baseline, scale);
}

const surface = {
    width: 0,
    height: 0,
    style: {},
    getContext() {
        commands = [];
        return context;
    },
    getBoundingClientRect() {
        return { left: 0, top: 0, width: this.width, height: this.height };
    }
};
const document = {
    hidden: false,
    body: { style: {}, addEventListener() {} },
    getElementById() { return surface; }
};

function watchResize(width, height) {
    const first = !innerWidth;
    innerWidth = width;
    innerHeight = height;
    if (first) {
        onload();
        // Use the site's touch path immediately. The watch audio host doesn't
        // require the browser's first-mouse-event audio unlock.
        surface.onmousedown({ clientX: -1, clientY: -1, preventDefault() {} });
        surface.onmouseup({ clientX: -1, clientY: -1, preventDefault() {} });
    } else {
        resizeRedrawCanvas();
    }
}

function watchTouch(down, x, y) {
    const pointer = { clientX: x, clientY: y };
    if (down) surface.ontouchstart({ touches: [pointer], preventDefault() {} });
    else surface.ontouchend({ changedTouches: [pointer], preventDefault() {} });
}

function watchVisibility(active) {
    document.hidden = !active;
    if (document.onvisibilitychange) document.onvisibilitychange();
}

function watchFrame() { return JSON.stringify(commands); }

function watchButtonBounds(name, x, y, width, screenWidth, padding, buttonSize) {
    const ultra = screenWidth >= 200;
    switch (name) {
        case 'content':
            if (ultra) {
                x = 13;
                y += 10;
            }
            break;
        case 'lesson':
            if (ultra) {
                x = Math.max(x, 13 + buttonSize + 8);
                y += 10;
            }
            width = watchHeaderWidth(x);
            break;
        case 'settings':
            y += Math.max(2, padding / 4);
            // Fall through so the two controls share the same centerline.
        case 'phraseNum':
            y += 24;
            break;
        case 'prevLesson':
            x += 8;
            width -= 8;
            break;
        case 'nextLesson':
            width -= 8;
            break;
    }
    return { x, y, width };
}

function watchExtendEdgeHit(button, width) {
    switch (button.name) {
        case 'content':
        case 'prevLesson':
            button.left = 0;
            break;
        case 'settings':
        case 'nextLesson':
            button.right = width;
            break;
    }
}

function watchSettingsLabel(ctx, label, x, top, width, height, color) {
    let size = Math.min(17, height);
    ctx.font = 'normal ' + size + 'px sans-serif';
    ctx.fillStyle = color;
    let metrics = ctx.measureText(label);
    if (metrics.actualBoundingBoxRight * 0.8 > width) {
        size = Math.max(13, size * width / (metrics.actualBoundingBoxRight * 0.8));
        ctx.font = 'normal ' + size + 'px sans-serif';
        metrics = ctx.measureText(label);
    }
    const scale = Math.min(1, width / Math.max(1, metrics.actualBoundingBoxRight));
    const baseline = top + (height + metrics.fontBoundingBoxAscent - metrics.fontBoundingBoxDescent) / 2;
    ctx.fillText(label, x, baseline, scale);
}

// Watch-only canvas settings. Keep the site's setting actions and storage.
const practiceRedraw = redraw;
let panelOffset = 0;
let activePanel;
let watchGestureState;

function watchPanel(name) {
    return name === 'settings' || name === 'content' || name === 'lesson';
}

redraw = function () {
    if (activePanel !== ui.show) panelOffset = 0;
    activePanel = ui.show;
    practiceRedraw();
};

function drawWatchMenu(ctx, count, getId, getName, color, drawText, drawPanel) {
    const row = 30;
    const gutter = canvas.width >= 200 ? 18 : 12;
    const left = gutter;
    const right = canvas.width - gutter;
    const minimumTop = 47;
    const outerBottom = canvas.height - gutter;
    const total = count * row + 12;
    const viewport = Math.min(total, outerBottom - minimumTop);
    const top = minimumTop + (outerBottom - minimumTop - viewport) / 2;
    const bottom = top + viewport;
    const maxOffset = Math.max(0, total - viewport);
    panelOffset = Math.min(panelOffset, maxOffset);
    ui.dialog = { left, top, right, bottom };
    ui.buttons = [];

    ctx.fillStyle = '#0008';
    ctx.fillRect(0, top - 7, canvas.width, canvas.height - top + 7);
    drawPanel(left, top, right, bottom, 9, getDarkMode() ? '#222' : '#ddd');
    ctx.beginClip();
    for (let i = 0; i < count; i++) {
        const y = top + 6 + i * row - panelOffset;
        if (y + row <= top || y >= bottom) continue;
        drawText(getName(i), color, left + 10, y + 3, right - left - 21, row - 6, 'normal', false, 'left');
        ui.buttons.push({ name: 'menu_' + getId(i), left, right,
                          top: Math.max(y, top), bottom: Math.min(y + row, bottom) });
    }
    if (maxOffset) {
        ctx.fillStyle = getDarkMode() ? '#555' : '#aaa';
        ctx.fillRect(right - 4, top + viewport * panelOffset / total, 1, viewport * viewport / total);
    }
    ctx.endClip();
}

function watchGesture(phase, x, y) {
    if (phase === 'down') {
        watchGestureState = { x, y, offset: panelOffset, panel: watchPanel(ui.show), dragged: false };
        if (!watchGestureState.panel) watchTouch(true, x, y);
        return;
    }

    const gesture = watchGestureState;
    if (!gesture) return;
    if (phase === 'move') {
        if (!gesture.panel) return;
        if (Math.hypot(x - gesture.x, y - gesture.y) > 7) gesture.dragged = true;
        if (gesture.dragged) {
            panelOffset = Math.max(0, gesture.offset + gesture.y - y);
            redraw();
        }
        return;
    }

    watchGestureState = undefined;
    if (!gesture.panel) {
        watchTouch(false, gesture.x, gesture.y);
        return;
    }
    if (phase !== 'up' || gesture.dragged || Math.hypot(x - gesture.x, y - gesture.y) > 7) return;
    if (dismissDialog(x, y)) return;
    const button = ui.buttons.find(b => x >= b.left && x <= b.right && y >= b.top && y <= b.bottom);
    if (button?.name === 'watchSoundHelp') host('soundHelp');
    else if (button) touch(x, y);
}

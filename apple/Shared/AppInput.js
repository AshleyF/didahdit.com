// Touch handling for the bundled iPhone app.
function installAppInput(canvas, isFirstPress, clearKeyboardState) {
    const heldTouches = new Map();
    const keys = { leftKey: _debouncerLeft, rightKey: _debouncerRight };
    const initialTouch = canvas.ontouchstart;

    function releaseKeys() {
        heldTouches.clear();
        clearKeyboardState();
        _debouncerLeft.reset();
        _debouncerRight.reset();
        _keyer.reset();
        decoder.reset();
        keyedCharacter = '';
        stopAudio();
        if (_sounder.isStarted) {
            const now = _sounder.audioCtx.currentTime;
            for (const node of [_sounder.gainMain, _sounder.dingGain, _sounder.dongGain]) {
                node.gain.cancelScheduledValues(now);
                node.gain.setTargetAtTime(0, now, _sounder.ramp);
            }
            _sounder.t = now;
        }
        redraw();
    }

    globalThis.cancelAppInput = () => {
        cancelRepeat();
        stopPhrase();
        ui.keying = ui.playing = false;
        ui.count = 0;
        noSleep.disable();
        releaseKeys();
    };
    document.addEventListener('visibilitychange', () => {
        if (document.hidden) cancelAppInput();
    });
    window.addEventListener('pagehide', cancelAppInput);

    canvas.ontouchstart = event => {
        // Keep the site's first-interaction audio unlock via the synthesized mouse event.
        if (isFirstPress()) {
            initialTouch(event);
            return;
        }
        event.preventDefault();
        for (const finger of event.changedTouches) {
            const { x, y } = canvasPoint(finger);
            const paddle = ui.show == null && ui.buttons.find(button =>
                Object.hasOwn(keys, button.name) &&
                x >= button.left && x <= button.right && y >= button.top && y <= button.bottom);
            if (paddle) {
                if (!ui.playing) {
                    const key = keys[paddle.name];
                    heldTouches.set(finger.identifier, key);
                    key.key(true);
                    redraw();
                }
            } else {
                repeatTouch(x, y);
            }
        }
    };

    canvas.ontouchend = event => {
        if (isFirstPress()) return;
        event.preventDefault();
        cancelRepeat();
        for (const finger of event.changedTouches) {
            const key = heldTouches.get(finger.identifier);
            if (!key) continue;
            heldTouches.delete(finger.identifier);
            if (![...heldTouches.values()].includes(key)) key.key(false);
            redraw();
        }
    };

    canvas.ontouchcancel = event => {
        cancelRepeat();
        if ([...event.changedTouches].some(finger => heldTouches.has(finger.identifier))) releaseKeys();
    };
}

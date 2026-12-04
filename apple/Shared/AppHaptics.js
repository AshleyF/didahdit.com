// This runs only in the bundled app, after the site's inline script.
// Morse practice is media playback, including when the iPhone ringer is silent.
if (navigator.audioSession) navigator.audioSession.type = 'playback';

const appHaptics = (() => {
    const modes = ['Off', 'With tone', 'Taps only'];
    const storageKey = 'app_haptics';
    const send = (action, values) => window.webkit.messageHandlers.didahditHaptics.postMessage({ action, ...values });
    const sound = _sounder;
    let available = false;
    let playingPulse = false;

    function mode() {
        const saved = Number(localStorage.getItem(storageKey));
        return available && modes[saved] ? saved : 0;
    }

    function applyVolume() {
        if (sound.isStarted) sound.volume = mode() === 2 ? 0 : 1;
    }

    const originalStart = sound.start;
    sound.start = function () {
        const wasStarted = this.isStarted;
        originalStart.call(this);
        if (!wasStarted) applyVolume();
    };

    const originalPlay = sound.play;
    sound.play = function (duration) {
        if (mode()) {
            const delay = Math.max(0, this.time - this.audioCtx.currentTime);
            send('pulse', { duration, delay });
        }
        playingPulse = true;
        try {
            return originalPlay.call(this, duration);
        } finally {
            playingPulse = false;
        }
    };

    const originalTone = sound.tone;
    sound.tone = function (on) {
        if (mode() && !playingPulse) send(on ? 'keyDown' : 'keyUp');
        originalTone.call(this, on);
    };

    const originalStop = sound.stop;
    sound.stop = function () {
        send('stop');
        originalStop.call(this);
    };

    const originalStopPhrase = stopPhrase;
    stopPhrase = function () {
        send('stop');
        originalStopPhrase();
    };

    const originalSay = say;
    say = function (utterance) {
        if (mode() !== 2) originalSay(utterance);
    };

    return {
        setAvailable(value) {
            available = value;
            applyVolume();
            if (canvas) redraw();
        },
        get available() { return available; },
        get label() { return modes[mode()]; },
        get canDecrease() { return mode() > 0; },
        get canIncrease() { return mode() < modes.length - 1; },
        change(step) {
            if (!available) return;
            send('stop');
            localStorage.setItem(storageKey, String(Math.max(0, Math.min(modes.length - 1, mode() + step))));
            if (mode() === 2 && 'speechSynthesis' in window) speechSynthesis.cancel();
            applyVolume();
        }
    };
})();
globalThis.appHaptics = appHaptics;

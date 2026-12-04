// Keep the site's timing and scheduling contract while using the Watch speaker.
class Sounder {
    constructor() {
        this.isStarted = false;
        this.pitch = 600;
        this.t = 0;
        this.setSpeed(25, 25, 25);
    }
    start() { this.isStarted = true; }
    stop() {
        this.t = 0;
        host('stopAudio');
    }
    get time() {
        this.t = Math.max(this.t, host('time'));
        return this.t;
    }
    tone(on) { host('key', on, this.pitch); }
    play(duration) {
        const start = this.time;
        host('tone', this.pitch, duration, start);
        this.t = start + duration;
        return duration;
    }
    silence(duration) {
        this.t = this.time + duration;
        return duration;
    }
    ding() { host('chime', 660, host('time')); }
    dong() { host('chime', 440, host('time')); }
    setSpeed(wpm, farnsworth, wordsworth) { this.elementTiming = Timing(wpm, farnsworth, wordsworth); }
}

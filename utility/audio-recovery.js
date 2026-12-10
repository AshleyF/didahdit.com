class PlaybackAudioRecovery {
    stale = false;

    markStale(context, ...gains) {
        this.stale = true;
        if (!context || context.state === 'closed') return;

        const now = context.currentTime;
        for (const gain of gains) {
            gain.cancelScheduledValues(now);
            gain.setValueAtTime(0, now);
        }
    }

    createContext(previous) {
        try {
            const session = navigator.audioSession;
            if (session && this.stale && session.type === 'playback') {
                try {
                    session.type = 'auto';
                } catch {
                    // Still try requesting playback if the reset is rejected.
                }
            }
            if (session) session.type = 'playback';
        } catch {
            // Keep playing if the browser rejects the hint.
        }

        if (previous && previous.state !== 'closed') {
            // Don't await close. The new context must start in the Play gesture.
            previous.close().catch(() => {});
        }
        const Context = window.AudioContext || window.audioContext || window.webkitAudioContext;
        const context = new Context();
        this.stale = false;
        return context;
    }
}

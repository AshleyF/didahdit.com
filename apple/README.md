# Didahdit for iPhone and Apple Watch

Open `Didahdit.xcodeproj` and run the **Didahdit** scheme on iOS 17 or later or the **Didahdit Watch** scheme on watchOS 10 or later. The iPhone app embeds the Watch companion. Both targets use automatic signing under the RetroRPN development team.

The build packages the website from this checkout. Its canvas, hit testing, lessons, keyer, and playback run inside a full-screen WebKit view. The website itself remains separately publishable from the repository root.

On a haptic-capable iPhone, the existing settings dialog has a **Haptics** row with **Off**, **With tone**, and **Taps only**. The app plays each dit or dah as a continuous haptic pulse for the duration of its tone. **Taps only** mutes the site's tones and spoken answers.

The Watch target extracts the original inline script at build time. It uses the site's canvas layout, menus, hit testing, and bundled lessons with a full-screen Core Graphics renderer, native audio, and system speech. The Watch saves its settings locally. The Help control points to the online guide, and the on-screen paddles accept one touch at a time.

The Watch settings scroll vertically. Tap the practice screen outside the rounded settings panel to close it. For tone and voice playback, turn off Silent Mode in Watch Control Center. Didahdit shows sound help if audio startup fails or the system reports no usable output. The **Sound help** button in Watch settings is also available if playback is muted without an audio error. iPhone haptics use duration-controlled Core Haptics pulses.

Add **Didahdit** while editing a compatible Watch face to launch practice from a complication. The launcher supports circular, corner, rectangular, and inline positions.

The Watch embeds [QuickJS 2026-06-04](https://www.bellard.org/quickjs/) under the MIT license. The original source subset and license are in `Watch/QuickJS`.

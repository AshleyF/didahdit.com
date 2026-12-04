#!/bin/sh
set -eu

source_root="$SRCROOT/.."
website="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Website"
mkdir -p "$website"
for folder in script utility content docs icons; do
    rsync -r --delete --exclude=.DS_Store "$source_root/$folder/" "$website/$folder/"
done
cp "$SRCROOT/Shared/AppHaptics.js" "$website/AppHaptics.js"
cp "$SRCROOT/Shared/AppInput.js" "$website/AppInput.js"
awk '
    { sub(/<a href="https:\/\/didahdit\.com">DiDahDit App<\/a>/, "DiDahDit App") }
    { print }
    /<head>/ { print "        <meta charset=\"utf-8\">" }
' \
    "$source_root/docs/index.html" > "$website/docs/index.html"

# Apply app-only settings changes to the packaged canvas.
awk '
    /<head>/ {
        print
        print "        <meta charset=\"utf-8\">"
        next
    }
    /var settingRows = 10;/ {
        sub(/10;/, "10 + (appHaptics.available ? 1 : 0);")
        rows++
    }
    /bottom: h \}\)/ {
        sub(/bottom: h/, "bottom: h - padding")
        paddleBottom++
    }
    /function drawSwitch\(name, label, switchText, on, top\)/ {
        print
        print "                        const trackRight = right - padding * 2 * switchThinFactor - padding;"
        print "                        const trackLeft = trackRight - buttonSize * 1.8;"
        print "                        const thumbLeft = on ? trackRight - buttonSize : trackLeft;"
        compactSwitch++
        next
    }
    /controlLeft \+ padding \* 2 \* switchThinFactor,/ {
        sub(/controlLeft \+ padding \* 2 \* switchThinFactor/, "trackLeft")
        trackStart++
    }
    /right - padding \* 2 \* switchThinFactor - padding,/ {
        sub(/right - padding \* 2 \* switchThinFactor - padding/, "trackRight")
        trackEnd++
    }
    /\(on \? right - padding \* 3 - buttonSize : controlLeft \+ padding \* 2\)/ {
        sub(/\(on \? right - padding \* 3 - buttonSize : controlLeft \+ padding \* 2\)/, "thumbLeft")
        thumb++
    }
    /drawGenericUpDownControl\(.Polarity:/ {
        print
        print "                    if (appHaptics.available) drawGenericUpDownControl(\047Haptics:\047, \047appHaptics\047, appHaptics.label, appHaptics.canDecrease, appHaptics.canIncrease, top + padding + rowHeight * 9);"
        control++
        next
    }
    /^[[:space:]]*buttonSize - 6,$/ { settingValue++ }
    settingValue == 1 && /^[[:space:]]*.center.\)$/ {
        sub(/.center.\)/, "\047center\047, name !== \047appHaptics\047)")
        settingValue++
    }
    /top \+ rowHeight \* 9 \+ padding \* 2,/ {
        sub(/rowHeight \* 9/, "rowHeight * (settingRows - 1)")
        help++
    }
    /case .help.:/ {
        print "                                case \047appHapticsUp\047:"
        print "                                case \047appHapticsDown\047:"
        print "                                    cancelRepeat();"
        print "                                    appHaptics.change(button.name === \047appHapticsUp\047 ? 1 : -1);"
        print "                                    redraw();"
        print "                                    return;"
        hit++
    }
    /window\.open\(.\.\/docs/ {
        print "                                    window.webkit.messageHandlers.didahditHelp.postMessage(null);"
        helpRoute++
        next
    }
    /<\/head>/ {
        print "        <script src=\"./AppHaptics.js\"></script>"
        print "        <script src=\"./AppInput.js\"></script>"
        script++
    }
    /var rightDown = false;/ {
        print
        print "                installAppInput(canvas, () => firstPress, () => { leftDown = rightDown = false; });"
        input++
        next
    }
    { print }
    END {
        if (rows != 1 || control != 1 || help != 1 || hit != 1 || helpRoute != 1 || script != 1 ||
            compactSwitch != 1 || trackStart != 1 || trackEnd != 1 || thumb != 2 || settingValue != 2 ||
            input != 1 || paddleBottom != 1) exit 1
    }
' "$source_root/index.html" > "$website/index.html"

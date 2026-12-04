#!/bin/sh
set -eu

source_root="$SRCROOT/.."
output="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/CanvasSite"
mkdir -p "$output"
cp "$SRCROOT/Watch/CanvasHost.js" "$SRCROOT/Watch/WatchSounder.js" "$SRCROOT/Watch/WatchSettings.js" "$output/"
for file in timing keyer debouncer coder; do
    cp "$source_root/utility/$file.js" "$output/"
done
cp "$source_root/content/library.js" "$output/"
# Reuse the original inline script, including all canvas layout and hit testing.
awk '
    /^[[:space:]]*<script>[[:space:]]*$/ { inlineScript = 1; starts++; next }
    inlineScript && /<\/script>/ { inlineScript = 0; ends++; next }
    inlineScript && /drawFittedText\(label, color, x, y, width, height, weight, actual, align\);/ {
        print "                    ({ x, y, width } = watchButtonBounds(name, x, y, width, w, padding, buttonSize));"
        print "                    if (name === \047lesson\047) watchHeaderText(ctx, label, x, y, height, color, weight);"
        sub(/^[[:space:]]+/, "")
        print "                    else " $0
        buttonLayout++
        next
    }
    inlineScript && /bottom: y \+ height \+ p \}\)/ {
        print
        print "                    watchExtendEdgeHit(buttons[buttons.length - 1], w);"
        edgeHit++
        next
    }
    inlineScript && /var settingRows = 10;/ {
        print "                    buttons = [];"
        print "                    var left = w >= 200 ? 18 : 12;"
        print "                    var right = w - left;"
        print "                    var panelTop = 47;"
        print "                    var bottom = h - left;"
        print "                    buttonSize = Math.min(19, (right - left - padding * 2) / 5);"
        print "                    var controlHeight = buttonSize + padding;"
        print "                    var rowHeight = Math.max(35, buttonSize + padding * 2);"
        print "                    var total = rowHeight * 10 + padding * 2;"
        print "                    var viewport = bottom - panelTop;"
        print "                    panelOffset = Math.min(panelOffset, Math.max(0, total - viewport));"
        print "                    var top = panelTop + padding - panelOffset;"
        print "                    ui.dialog = { left: left, right: right, top: panelTop, bottom: bottom };"
        print "                    fillRoundedRect(left, panelTop, right, bottom, padding, dialogBackgroundColor);"
        print "                    ctx.beginClip();"
        print "                    var controlWidth = buttonSize * 3.4;"
        print "                    var sideWidth = controlWidth / 4;"
        print "                    controlLeft = right - padding - controlWidth;"
        sideBySideSettings++
        next
    }
    inlineScript && sideBySideSettings && !settingsBody {
        if (/const switchThinFactor/) { print; settingsBody++ }
        next
    }
    inlineScript && settingsBody && !settingsEnd {
        if (settingsLabel) {
            if (/^[[:space:]]*.left.\);/) settingsLabel = 0
            next
        }
        if (/function drawSwitch\(/) {
            print
            print "                        top += (rowHeight - buttonSize) / 2 - padding;"
            print "                        const trackLeft = controlLeft + controlWidth / 2 - buttonSize * 0.9;"
            print "                        const trackRight = controlLeft + controlWidth / 2 + buttonSize * 0.9;"
            print "                        const thumbLeft = on ? trackRight - buttonSize : trackLeft;"
            print "                        watchSettingsLabel(ctx, label, left + padding, top + padding, controlLeft - left - padding * 1.5, buttonSize, subduedButtonColor);"
            settingsSwitch = 1
            replaceLabel = 1
            next
        }
        if (/function drawGenericUpDownControl\(/) {
            print
            print "                        row += (rowHeight - buttonSize) / 2;"
            print "                        watchSettingsLabel(ctx, label, left + padding, row, controlLeft - left - padding * 1.5, buttonSize, subduedButtonColor);"
            settingsSwitch = 0
            replaceLabel = 1
            next
        }
        if (replaceLabel && /drawFittedText\(/) {
            replaceLabel = 0
            settingsLabel = 1
            sideBySideLabels++
            next
        }
        if (settingsSwitch && /controlLeft \+ padding \* 2 \* switchThinFactor,/)
            sub(/controlLeft \+ padding \* 2 \* switchThinFactor/, "trackLeft")
        if (settingsSwitch && /right - padding \* 2 \* switchThinFactor - padding,/)
            sub(/right - padding \* 2 \* switchThinFactor - padding/, "trackRight")
        if (settingsSwitch && /\(on \? right - padding \* 3 - buttonSize : controlLeft \+ padding \* 2\)/)
            sub(/\(on \? right - padding \* 3 - buttonSize : controlLeft \+ padding \* 2\)/, "thumbLeft")
        if (/bottom: (top|row) \+ rowHeight/)
            sub(/\+ rowHeight/, "+ controlHeight")
        if (!settingsSwitch && /^[[:space:]]*controlLeft,$/)
            sub(/controlLeft,/, "controlLeft + (sideWidth - buttonSize * arrowScale) / 2,")
        if (!settingsSwitch && /right: controlLeft \+ buttonSize,$/)
            sub(/buttonSize/, "sideWidth")
        if (!settingsSwitch && /^[[:space:]]*controlLeft \+ buttonSize,$/)
            sub(/buttonSize/, "sideWidth")
        if (!settingsSwitch && /^[[:space:]]*buttonSize \* 2,$/)
            sub(/buttonSize \* 2/, "controlWidth / 2")
        if (!settingsSwitch && /controlLeft \+ buttonSize \* 3 \+ buttonSize \* arrowScale,/)
            sub(/buttonSize \* 3 \+ buttonSize \* arrowScale/, "controlWidth - (sideWidth + buttonSize * arrowScale) / 2")
        if (!settingsSwitch && /left: controlLeft \+ buttonSize \* 2,/)
            sub(/buttonSize \* 2/, "controlWidth - sideWidth")
        if (!settingsSwitch && /right: controlLeft \+ buttonSize \* 4,/)
            sub(/buttonSize \* 4/, "controlWidth")
        if (!settingsSwitch && /^[[:space:]]*.center.\)$/) {
            print
            print "                        buttons[buttons.length - 1].left = controlLeft + sideWidth;"
            print "                        buttons[buttons.length - 1].right = controlLeft + controlWidth - sideWidth;"
            next
        }
        if (!settingsSwitch && /^[[:space:]]*val,$/) {
            print
            print "                            name === \047polarity\047 && !showMin ? disabledButtonColor : subduedButtonColor,"
            polarityValue++
            next
        }
        if (polarityValue == 1 && /^[[:space:]]*subduedButtonColor,$/) {
            polarityValue++
            next
        }
        if (/drawUpDownControl\(|drawGenericUpDownControl\(/)
            sub(/top \+ padding \+ rowHeight/, "top + rowHeight")
        if (/drawGenericUpDownControl\(.Polarity:/) {
            sub(/polarity, true, true,/, "polarity, keyerMode !== \047S\047, keyerMode !== \047S\047,")
            polarityControl++
        }
        if (/^                        .help.,/) {
            print "                        \047watchSoundHelp\047,"
            settingsHelp++
            next
        }
        if (/☞ Tips & Tricks/) {
            sub(/☞ Tips & Tricks/, "Sound help")
        }
        if (/top \+ rowHeight \* 9 \+ padding \* 2,/) {
            print "                        top + rowHeight * 9 + (rowHeight - Math.min(17, buttonSize)) / 2,"
            print "                        right - left - padding * 2,"
            print "                        Math.min(17, buttonSize),"
            print "                        \047right\047, false);"
            settingsHelpStyle = 1
            next
        }
        if (settingsHelpStyle && !settingsHelpEnd) {
            if (/^[[:space:]]*.right.\);/) settingsHelpEnd = 1
            next
        }
        if (/ui.buttons = buttons;/) {
            print "                    ctx.fillStyle = disabledButtonColor;"
            print "                    ctx.fillRect(right - 4, panelTop + viewport * panelOffset / total, 1, viewport * viewport / total);"
            print "                    ctx.endClip();"
            print "                    buttons = buttons.filter(b => b.bottom > panelTop && b.top < bottom);"
            settingsEnd++
        }
    }
    inlineScript && /function drawMenu\(len, fnGetId, fnGetName, color\)/ {
        print
        print "                    drawWatchMenu(ctx, len, fnGetId, fnGetName, color, drawFittedText, fillRoundedRect);"
        menuLayout++
        next
    }
    inlineScript && menuLayout && !menuEnd {
        if (/^                \}[[:space:]]*$/) { print; menuEnd++ }
        next
    }
    inlineScript && /var phraseY = / { sub(/phraseY = /, "phraseY = 24 + ") }
    inlineScript && /var phraseHeight = / { sub(/phraseHeight = h - /, "phraseHeight = h - 24 - ") }
    inlineScript && /right: phraseWidth \+ padding,/ {
        sub(/right: phraseWidth/, "right: phraseX + phraseWidth")
        phraseRight++
    }
    inlineScript && /bottom: phraseHeight \+ padding/ {
        sub(/bottom: phraseHeight/, "bottom: phraseY + phraseHeight")
        phraseBottom++
    }
    inlineScript && /function drawPaddle\(name, left, right, active\)/ {
        print
        print "                        var edge = w >= 200 ? 18 : padding;"
        print "                        left = Math.max(left, edge);"
        print "                        right = Math.min(right, w - edge);"
        print "                        var paddleBottom = h - (w >= 200 ? 15 : padding);"
        paddle++
        next
    }
    inlineScript && paddle && !paddleDraw && /h - padding,/ {
        sub(/h - padding,/, "paddleBottom,")
        paddleDraw++
    }
    inlineScript && paddle && /left: left - halfPadding,/ {
        sub(/left: left - halfPadding,/, "left: name === \047leftKey\047 ? 0 : left - halfPadding,")
        paddleLeft++
    }
    inlineScript && paddle && /right: right \+ halfPadding,/ {
        sub(/right: right \+ halfPadding,/, "right: name === \047rightKey\047 || getKeyerMode() === \047S\047 ? w : right + halfPadding,")
        paddleRight++
    }
    inlineScript && /return localStorage.getItem\(.tx_keyer.\) \|\| .B.;/ {
        sub(/\|\| .B.;/, "|| \047S\047;")
        keyDefault++
    }
    inlineScript && /return getBoolSetting\(.tx_screenkey., false\);/ {
        sub(/getBoolSetting\(.tx_screenkey., false\)/, "localStorage.getItem(\047tx_screenkey\047) !== \047false\047")
        paddleDefault++
    }
    inlineScript { print }
    END {
        if (starts != 1 || ends != 1 || buttonLayout != 1 || menuLayout != 1 || menuEnd != 1 ||
            phraseRight != 1 || phraseBottom != 1 || edgeHit != 1 || paddle != 1 || paddleDraw != 1 ||
            paddleLeft != 1 || paddleRight != 1 ||
            sideBySideSettings != 1 || settingsBody != 1 || sideBySideLabels != 2 || settingsEnd != 1 ||
            settingsHelp != 1 || settingsHelpEnd != 1 || keyDefault != 1 || paddleDefault != 1 ||
            polarityValue != 2 || polarityControl != 1) exit 1
    }
' "$source_root/index.html" > "$output/main.js"

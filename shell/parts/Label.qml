import QtQuick
import qs.core
import qs.modules.common

// Words in the shell. `sign` is for the name of a group or an instrument: it
// stands in capitals towards the futuristic end.
Text {
    property real track: 1          // between the letters, at the futuristic end
    property bool sign: false
    property real px: 11            // how large, whichever font it is
    readonly property string use: /[\uE000-\uF8FF\uDB80-\uDBFF]/.test(text) ? "iconNerd" : sign ? "label"
        : /^[+−–-]?\d[\d.,:%°\/ ]*([A-Za-z°%]{1,3}(\/s)?)?$/.test(text) ? "numbers" : "main"
    color: Theme.dim
    font.family: Appearance.font.family[use]
    font.pixelSize: Style.fit(Appearance.font.family[use], px)
    font.letterSpacing: track * Style.track / 1.4
    font.capitalization: sign && Style.caps ? Font.AllUppercase : Font.MixedCase
    font.features: Style.letters(Appearance.font.family[use], use === "numbers")
    textFormat: Text.PlainText
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}

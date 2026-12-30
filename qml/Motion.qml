pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami

// The one switch for reduced motion. Animations take their duration from ms(), so they still run and
// finish, at once; what loops for ever is left out.
QtObject {
    // The shared look asks for it (Prefs.look).
    property bool asked: false
    // Kirigami's durations follow Plasma's animation speed, and are 1 ms with animations off.
    readonly property bool reduced: asked || Kirigami.Units.longDuration <= 1

    function ms(duration) { return reduced ? 0 : duration }
}

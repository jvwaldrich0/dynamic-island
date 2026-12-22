import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami

Rectangle {
    id: art

    property url source
    // Shown when there's no cover, e.g. Spotify sends none during ads.
    property string fallbackIcon

    color: palette.button

    // Plasma can be set to draw without the graphics card, and shader effects show nothing then.
    property bool effects: GraphicsInfo.api !== GraphicsInfo.Software

    Image {
        id: cover
        anchors.fill: parent
        source: art.source
        fillMode: Image.PreserveAspectCrop
        // Covers arrive at 640px; decode small and mipmap so the 18px pill icon isn't jagged.
        sourceSize: Qt.size(128, 128)
        mipmap: true
        asynchronous: true
        visible: false
    }
    Rectangle {
        id: coverMask
        anchors.fill: parent
        radius: art.radius
        layer.enabled: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: cover
        maskEnabled: true
        maskSource: coverMask
        // Soft mask edge; without it the anti-aliased corners turn solid and the icon looks square.
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
        visible: art.effects && cover.status === Image.Ready
    }
    // The same rounded cover, painted without a shader.
    Loader {
        anchors.fill: parent
        active: !art.effects
        sourceComponent: Canvas {
            id: painted
            objectName: "paintedCover"
            readonly property string url: art.source.toString()
            // The canvas scales without smoothing, so the picture is decoded at the size it's shown
            // (the largest, for one that grows with the island).
            readonly property int pixels: Math.ceil(Math.max(art.width, 38) * Screen.devicePixelRatio)
            // Only pictures the canvas loaded itself are sure to be drawn.
            function load() {
                if (available && url !== "" && !isImageLoaded(url))
                    loadImage(url, Qt.size(pixels, pixels))
                requestPaint()
            }
            visible: cover.status === Image.Ready
            onAvailableChanged: load()
            onUrlChanged: load()
            onImageLoaded: requestPaint()
            // The picture above loads on its own and may finish last; painting needs its size.
            Connections {
                target: cover
                function onStatusChanged() { painted.load() }
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                if (url === "" || !isImageLoaded(url) || cover.implicitWidth <= 0 || cover.implicitHeight <= 0)
                    return
                // The shape first, then the picture only where the shape is: clipping would leave jagged corners.
                ctx.beginPath()
                ctx.roundedRect(0, 0, width, height, art.radius, art.radius)
                ctx.fill()
                ctx.globalCompositeOperation = "source-in"
                const scale = Math.max(width / cover.implicitWidth, height / cover.implicitHeight)
                const w = cover.implicitWidth * scale, h = cover.implicitHeight * scale
                ctx.drawImage(url, (width - w) / 2, (height - h) / 2, w, h)
            }
        }
    }
    Kirigami.Icon {
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.55)
        height: width
        source: art.fallbackIcon
        visible: art.fallbackIcon !== "" && cover.status !== Image.Ready
    }
}

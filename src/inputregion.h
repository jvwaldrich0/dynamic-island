#pragma once

#include <QObject>
#include <QRectF>
#include <QRegion>
#include <QVariantList>
#include <QWindow>
#include <qqmlintegration.h>

class InputRegion : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // On Qt Wayland, QWindow::setMask sets the surface input region, so clicks
    // outside the visible pill fall through to the panel underneath. On X11, see X11Window.
    // shapes are as in setBlur(); empty ones take no clicks.
    Q_INVOKABLE void set(QWindow *window, const QVariantList &shapes);
    static QRegion inputRegion(const QVariantList &shapes);
    // The mask for rect; an empty one becomes 1x1, since an empty mask lets the whole window take clicks.
    static QRect maskRect(const QRectF &rect);
    // Lets the layer-shell surface take keyboard focus when clicked (OnDemand), or never.
    // Exclusive takes it straight away, for the panel opened with the shortcut. X11 always does.
    Q_INVOKABLE void setKeyboard(QWindow *window, bool on, bool exclusive = false);
    // Overlay sits above full-screen windows; Top, the usual layer, sits below them.
    Q_INVOKABLE void setLayer(QWindow *window, bool overlay);
    // Makes a window that only shows things over the screen: above the other windows and below the
    // island, never clicked or given the keyboard. Called before it's first shown.
    Q_INVOKABLE void setOverlay(QWindow *window);
    // Makes a window over the whole screen that things float in: above the other windows and below the
    // island. It takes clicks where set() says and the keyboard when setKeyboard() does. Called
    // before it's first shown.
    Q_INVOKABLE void setFloating(QWindow *window);
    // Puts a window along the left or right side of its screen, as tall as what the docks and panels leave
    // free there and top units further down, above the other windows. Takes clicks and the keyboard as
    // setFloating() does. Called before it's first shown, and again when top changes.
    // On Wayland top counts from what is free, on X11 from the screen's edge.
    Q_INVOKABLE void placeAtSide(QWindow *window, const QString &side, int top);
    // Puts the island, with the room it keeps, on another screen. Wayland only: X11Window does it on X11.
    static void moveToScreen(QWindow *window, QScreen *screen);
    // Keeps this much of the top of the window's screen free of maximized windows; 0 gives it back.
    Q_INVOKABLE void reserve(QWindow *window, int height);
    // KWin blurs what's behind the shapes (for the see-through look), or nothing. Each is
    // { rect, radius, topRadius, ear }: the island's, then the addons'. One with a side, "left" or "right",
    // grows out of that side of the screen instead of its top.
    Q_INVOKABLE void setBlur(QWindow *window, const QVariantList &shapes, bool on);
    // The blur region, the same outline Island.qml draws: radius rounds the bottom corners. At the top
    // the pill has rounded corners too (topRadius) and the notch curves outwards instead (ear).
    static QRegion islandRegion(const QRectF &rect, qreal radius, qreal topRadius, qreal ear, const QString &side = {});

private:
    // The layer shell's part of setOverlay() and setFloating().
    static void coverScreen(QWindow *window);
};

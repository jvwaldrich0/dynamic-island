#pragma once

#include <QObject>
#include <QPointer>
#include <QRect>
#include <QRegion>
#include <QWindow>

// The island's window on X11, which has no layer shell: a borderless window KWin treats as an
// on-screen display, kept centred at the top of the primary screen, on every desktop and out of the
// task manager. The approach comes from @viktorg1's port/plasma5-x11 branch.
class X11Window : public QObject
{
    Q_OBJECT

public:
    // The helper for this window, made on first use and deleted with it.
    static X11Window *get(QWindow *window);

    // Shows the window and keeps it in place from then on.
    void show();
    // Clicks outside region (window coordinates) fall through to whatever is underneath.
    void setInput(const QRegion &region);
    // The visible outline. Only used while compositing is off, when see-through pixels would be black.
    void setOutline(const QRegion &region);
    // Takes the keyboard, or gives it back to the window that had it.
    void setKeyboard(bool on);

    // For InputRegion::setOverlay: a dock with no space of its own, which KWin leaves where it's put,
    // above normal windows. The island's own type is in a layer above that.
    static void makeOverlay(QWindow *window);

    // For InputRegion::setFloating: the same kind of dock, but one that takes clicks and the keyboard.
    void makeFloating();

    // Where a window this wide goes on a screen with this geometry.
    static QPoint topCentre(const QRect &screen, int width);
    // rect in device pixels, rounded outwards so a scaled screen never loses the pill's edge.
    static QRect toDevice(const QRect &rect, qreal ratio);

private Q_SLOTS:
    void setComposited(bool active);

private:
    explicit X11Window(QWindow *window);
    void askCompositing();
    // Just after the window has shown.
    void shown();
    void place();
    void applyType();
    void applyAcceptsFocus();
    void applyInput();
    void applyOutline();
    void followPrimaryScreen();

    QWindow *m_window;
    QPointer<QScreen> m_screen;
    QRegion m_input;
    QRegion m_outline;
    WId m_previousFocus = 0;
    bool m_composited = true;
    bool m_floating = false;
    bool m_keyboard = false;
};

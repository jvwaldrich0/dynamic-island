#include "x11window.h"

#include <KWindowInfo>
#include <KX11Extras>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QGuiApplication>
#include <QScreen>
#include <QtMath>
#include <netwm_def.h>

#include <cstdlib>
#include <cstring>
#include <xcb/shape.h>

namespace
{
const QString kKWin = QStringLiteral("org.kde.KWin");
const QString kCompositor = QStringLiteral("/Compositor");
const QString kCompositing = QStringLiteral("org.kde.kwin.Compositing");
}

X11Window *X11Window::get(QWindow *window)
{
    if (auto *existing = window->findChild<X11Window *>(Qt::FindDirectChildrenOnly))
        return existing;
    return new X11Window(window);
}

X11Window::X11Window(QWindow *window)
    : QObject(window)
    , m_window(window)
{
    // Compositing stops while KWin restarts, which X11 itself shows, and while it's suspended
    // (Alt+Shift+F12), which only KWin tells: it stays registered as the compositor then.
    connect(KX11Extras::self(), &KX11Extras::compositingChanged, this, [this](bool active) {
        if (active)
            askCompositing();
        else
            setComposited(false);
    });
    QDBusConnection::sessionBus().connect(kKWin, kCompositor, kCompositing, QStringLiteral("compositingToggled"), this, SLOT(setComposited(bool)));
    if (KX11Extras::compositingActive())
        askCompositing();
    else
        setComposited(false);
}

void X11Window::askCompositing()
{
    QDBusMessage get = QDBusMessage::createMethodCall(kKWin, kCompositor, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    get << kCompositing << QStringLiteral("active");
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(get), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QDBusVariant> reply = *w;
        setComposited(!reply.isValid() || reply.value().variant().toBool());
    });
}

void X11Window::setComposited(bool active)
{
    if (active == m_composited)
        return;
    m_composited = active;
    applyOutline();
}

void X11Window::show()
{
    m_window->setFlags(m_window->flags() | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint | Qt::WindowDoesNotAcceptFocus);
    followPrimaryScreen();
    connect(qGuiApp, &QGuiApplication::primaryScreenChanged, this, &X11Window::followPrimaryScreen);
    connect(m_window, &QWindow::widthChanged, this, &X11Window::place);
    // KWin moves windows out of the space a panel reserves whenever that changes. Queued, so the
    // move that is being reported finishes first.
    connect(m_window, &QWindow::xChanged, this, &X11Window::place, Qt::QueuedConnection);
    connect(m_window, &QWindow::yChanged, this, &X11Window::place, Qt::QueuedConnection);

    // KWin forgets a window's desktop and states when it's hidden, as it is during Plasma's edit
    // mode, so they are set each time it shows: before KWin sees it, for the type, and again after
    // Qt has written its own states. Without them the island would stay on one desktop.
    connect(m_window, &QWindow::visibleChanged, this, [this](bool visible) {
        if (!visible)
            return;
        applyType();
        QMetaObject::invokeMethod(this, &X11Window::shown, Qt::QueuedConnection);
    });
    m_window->create();
    m_window->show();
}

void X11Window::shown()
{
    if (!m_window->isVisible())
        return;
    applyType();
    applyAcceptsFocus();
    applyInput();
    applyReserved();
    place();
}

void X11Window::followPrimaryScreen()
{
    if (m_screen)
        disconnect(m_screen, nullptr, this, nullptr);
    m_screen = QGuiApplication::primaryScreen();
    if (!m_screen)
        return;
    m_window->setScreen(m_screen);
    connect(m_screen, &QScreen::geometryChanged, this, &X11Window::place);
    connect(m_screen, &QScreen::geometryChanged, this, &X11Window::applyReserved);
    applyReserved();
    place();
}

void X11Window::makeOverlay(QWindow *window)
{
    // Again each time it shows, as for the island: before KWin sees it, and after Qt's own writes.
    const auto apply = [window] {
        if (!window->isVisible())
            return;
        KX11Extras::setType(window->winId(), NET::Dock);
        KX11Extras::setOnAllDesktops(window->winId(), true);
    };
    connect(window, &QWindow::visibleChanged, window, apply);
    connect(window, &QWindow::visibleChanged, window, apply, Qt::QueuedConnection);
}

void X11Window::makeFloating()
{
    m_floating = true;
    m_window->setFlags(m_window->flags() | Qt::FramelessWindowHint | Qt::WindowDoesNotAcceptFocus);
    // As in show(), but where QML puts it.
    connect(m_window, &QWindow::visibleChanged, this, [this](bool visible) {
        if (!visible) {
            m_keyboard = false;
            m_window->setFlag(Qt::WindowDoesNotAcceptFocus);
            return;
        }
        applyType();
        QMetaObject::invokeMethod(this, &X11Window::shown, Qt::QueuedConnection);
    });
}

void X11Window::placeAtSide(bool left, int top)
{
    const bool first = m_top < 0;
    m_left = left;
    m_top = top;
    if (first) {
        makeFloating();
        // Asked for in the middle of a change, so once it's over.
        connect(KX11Extras::self(), &KX11Extras::strutChanged, this, &X11Window::layAtSide, Qt::QueuedConnection);
        connect(m_window, &QWindow::screenChanged, this, &X11Window::layAtSide, Qt::QueuedConnection);
        connect(m_window, &QWindow::widthChanged, this, &X11Window::layAtSide, Qt::QueuedConnection);
        connect(qGuiApp, &QGuiApplication::primaryScreenChanged, this, &X11Window::layAtSide, Qt::QueuedConnection);
    }
    layAtSide();
}

QRect X11Window::freeOf(const QRect &screen, const QRect &desktop, const QList<QList<int>> &struts)
{
    QRect free = screen;
    for (const QList<int> &s : struts) {
        const auto along = [&s](int at, int from, int to) { return s.at(at) <= to && s.at(at + 1) >= from; };
        if (s.at(0) > 0 && along(4, screen.top(), screen.bottom()))
            free.setLeft(qMax(free.left(), desktop.left() + s.at(0)));
        if (s.at(1) > 0 && along(6, screen.top(), screen.bottom()))
            free.setRight(qMin(free.right(), desktop.right() - s.at(1)));
        if (s.at(2) > 0 && along(8, screen.left(), screen.right()))
            free.setTop(qMax(free.top(), desktop.top() + s.at(2)));
        if (s.at(3) > 0 && along(10, screen.left(), screen.right()))
            free.setBottom(qMin(free.bottom(), desktop.bottom() - s.at(3)));
    }
    // One that would leave nothing is another screen's.
    return free.width() > screen.width() / 3 && free.height() > screen.height() / 3 ? free : screen;
}

void X11Window::layAtSide()
{
    const QScreen *screen = m_window->screen();
    if (!screen)
        return;
    const qreal ratio = screen->devicePixelRatio();
    const auto device = [](const QScreen *s) { return QRect(s->geometry().topLeft(), (QSizeF(s->geometry().size()) * s->devicePixelRatio()).toSize()); };
    QRect desktop;
    for (const QScreen *s : qGuiApp->screens())
        desktop |= device(s);
    QList<QList<int>> struts;
    const auto windows = KX11Extras::windows();
    for (const WId id : windows) {
        const NETExtendedStrut s = KWindowInfo(id, NET::Properties(), NET::WM2ExtendedStrut).extendedStrut();
        if (s.left_width || s.right_width || s.top_width || s.bottom_width)
            struts << QList<int>{s.left_width, s.right_width, s.top_width, s.bottom_width, s.left_start, s.left_end, s.right_start, s.right_end, s.top_start, s.top_end, s.bottom_start, s.bottom_end};
    }
    const QRect on = device(screen);
    QRect free = freeOf(on, desktop, struts);
    free.setTop(qMax(free.top(), on.top() + qCeil(m_top * ratio)));
    // Qt's units from here on, where only what's within the screen is scaled.
    const int width = m_window->width();
    const int left = on.left() + (m_left ? qRound((free.left() - on.left()) / ratio) : qRound((free.right() + 1 - on.left()) / ratio) - width);
    const QRect place(left, on.top() + qRound((free.top() - on.top()) / ratio), width, qMax(1, qRound(free.height() / ratio)));
    if (place != m_window->geometry())
        m_window->setGeometry(place);
}

QPoint X11Window::topCentre(const QRect &screen, int width)
{
    return {screen.x() + (screen.width() - width) / 2, screen.y()};
}

void X11Window::place()
{
    if (!m_screen)
        return;
    const QPoint target = topCentre(m_screen->geometry(), m_window->width());
    // On a scaled screen the position can come back a pixel off; chasing that would never end.
    if ((m_window->position() - target).manhattanLength() > 1)
        m_window->setPosition(target);
}

QRect X11Window::toDevice(const QRect &rect, qreal ratio)
{
    const QPoint from(qFloor(rect.x() * ratio), qFloor(rect.y() * ratio));
    const QPoint to(qCeil((rect.x() + rect.width()) * ratio), qCeil((rect.y() + rect.height()) * ratio));
    return QRect(from, QSize(qMax(1, to.x() - from.x()), qMax(1, to.y() - from.y())));
}

void X11Window::setInput(const QRegion &region)
{
    m_input = region;
    applyInput();
}

void X11Window::applyInput()
{
    auto *x11 = qGuiApp->nativeInterface<QNativeInterface::QX11Application>();
    if (!x11 || !m_window->handle() || m_input.isEmpty())
        return;
    // Only the input shape: on X11 QWindow::setMask also clips what is drawn, which would cut the
    // pill off while it grows.
    QList<xcb_rectangle_t> boxes;
    for (const QRect &rect : m_input) {
        const QRect r = toDevice(rect, m_window->devicePixelRatio());
        boxes << xcb_rectangle_t{qint16(r.x()), qint16(r.y()), quint16(r.width()), quint16(r.height())};
    }
    xcb_shape_rectangles(x11->connection(), XCB_SHAPE_SO_SET, XCB_SHAPE_SK_INPUT, XCB_CLIP_ORDERING_UNSORTED,
                         xcb_window_t(m_window->winId()), 0, 0, uint32_t(boxes.size()), boxes.constData());
    xcb_flush(x11->connection());
}

void X11Window::setOutline(const QRegion &region)
{
    m_outline = region;
    if (!m_composited)
        applyOutline();
}

void X11Window::applyOutline()
{
    if (m_composited) {
        m_window->setMask(QRegion());
        return;
    }
    // An empty mask would show the whole window again.
    m_window->setMask(m_outline.isEmpty() ? QRegion(0, 0, 1, 1) : m_outline);
}

void X11Window::setReserved(int height)
{
    if (height == m_reserved)
        return;
    m_reserved = height;
    applyReserved();
}

int X11Window::strut(const QRect &screen, const QList<QRect> &others, int height)
{
    if (height <= 0)
        return 0;
    for (const QRect &other : others)
        if (other.top() < screen.top() && other.left() <= screen.right() && other.right() >= screen.left())
            return 0;
    return screen.top() + height;
}

void X11Window::applyReserved()
{
    if (!m_screen || !m_window->handle())
        return;
    const qreal ratio = m_screen->devicePixelRatio();
    // Where a screen starts is in device pixels already; only its size is scaled.
    const auto device = [](const QScreen *s) { return QRect(s->geometry().topLeft(), (QSizeF(s->geometry().size()) * s->devicePixelRatio()).toSize()); };
    const QRect screen = device(m_screen);
    QList<QRect> others;
    for (const QScreen *s : qGuiApp->screens())
        if (s != m_screen)
            others << device(s);
    const uint32_t top = strut(screen, others, qCeil(m_reserved * ratio));
    // left, right, top, bottom, then where each of them starts and ends.
    const uint32_t partial[12] = {0, 0, top, 0, 0, 0, 0, 0, top ? uint32_t(screen.left()) : 0, top ? uint32_t(screen.right()) : 0, 0, 0};
    auto *x11 = qGuiApp->nativeInterface<QNativeInterface::QX11Application>();
    if (!x11)
        return;
    xcb_connection_t *c = x11->connection();
    const char name[] = "_NET_WM_STRUT_PARTIAL";
    auto *atom = xcb_intern_atom_reply(c, xcb_intern_atom(c, 0, sizeof name - 1, name), nullptr);
    if (!atom)
        return;
    xcb_change_property(c, XCB_PROP_MODE_REPLACE, xcb_window_t(m_window->winId()), atom->atom, XCB_ATOM_CARDINAL, 32, 12, partial);
    free(atom);
    xcb_flush(c);
}

void X11Window::setKeyboard(bool on)
{
    if (on == m_keyboard)
        return;
    m_keyboard = on;
    const WId id = m_window->winId();
    const WId active = KX11Extras::activeWindow();
    if (on)
        m_previousFocus = active == id ? 0 : active;
    // Another window of the island's has it already, which KWin may not have told yet.
    const bool elsewhere = qGuiApp->focusWindow() && qGuiApp->focusWindow() != m_window;
    m_window->setFlag(Qt::WindowDoesNotAcceptFocus, !on);
    // Changing a flag makes Qt write its own window type again.
    applyType();
    applyAcceptsFocus();
    applyInput();
    if (on) {
        // KWin doesn't focus an on-screen display when it's clicked, so ask for it.
        KX11Extras::forceActiveWindow(id);
    } else if (active == id && !elsewhere && m_previousFocus && KX11Extras::hasWId(m_previousFocus)) {
        // Unlike on Wayland, the keyboard would stay with the closed panel. If another window has
        // been picked since, that one keeps it.
        KX11Extras::forceActiveWindow(m_previousFocus);
    }
}

void X11Window::applyAcceptsFocus()
{
    auto *x11 = qGuiApp->nativeInterface<QNativeInterface::QX11Application>();
    if (!x11)
        return;
    // Qt writes WM_HINTS only when a window is shown, so changing its flag later doesn't reach
    // KWin, which would then make the island the active window without giving it the keyboard.
    xcb_connection_t *c = x11->connection();
    const auto id = xcb_window_t(m_window->winId());
    constexpr uint32_t kLength = 9;
    constexpr uint32_t kInputHint = 1;
    uint32_t hints[kLength] = {};
    if (auto *reply = xcb_get_property_reply(c, xcb_get_property(c, 0, id, XCB_ATOM_WM_HINTS, XCB_ATOM_WM_HINTS, 0, kLength), nullptr)) {
        memcpy(hints, xcb_get_property_value(reply), qMin<size_t>(sizeof hints, xcb_get_property_value_length(reply)));
        free(reply);
    }
    hints[0] |= kInputHint;
    hints[1] = m_keyboard;
    xcb_change_property(c, XCB_PROP_MODE_REPLACE, id, XCB_ATOM_WM_HINTS, XCB_ATOM_WM_HINTS, 32, kLength, hints);
    xcb_flush(c);
}

void X11Window::applyType()
{
    const WId id = m_window->winId();
    if (m_floating) {
        KX11Extras::setType(id, NET::Dock);
        KX11Extras::setState(id, NET::SkipTaskbar | NET::SkipPager | NET::SkipSwitcher);
        KX11Extras::setOnAllDesktops(id, true);
        return;
    }
    // Above panels and full-screen windows. KWin picks a window's layer when it's first shown and
    // ignores a new type after that, so this can't switch the way the layer shell does. It needn't:
    // the island folds away by itself behind a full-screen window.
    KX11Extras::setType(id, NET::OnScreenDisplay);
    KX11Extras::setState(id, NET::SkipTaskbar | NET::SkipPager | NET::SkipSwitcher | NET::KeepAbove);
    KX11Extras::setOnAllDesktops(id, true);
}

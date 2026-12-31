#include "inputregion.h"
#include "x11window.h"

#include <KWindowEffects>
#include <KWindowSystem>
#include <LayerShellQt/Window>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QRasterWindow>
#include <QRegion>
#include <QScreen>
#include <QTransform>

namespace
{
// On Wayland the island's own surface can't keep room for itself: then another panel's room would push
// it down. An empty one along the top does it instead, and lets every click through.
class Spacer : public QRasterWindow
{
public:
    explicit Spacer(QWindow *island)
        : m_island(island)
    {
        setObjectName(QStringLiteral("islandSpacer"));
        QSurfaceFormat clear = format();
        clear.setAlphaBufferSize(8);
        setFormat(clear);
        setFlags(Qt::FramelessWindowHint | Qt::WindowTransparentForInput | Qt::WindowDoesNotAcceptFocus);
        setScreen(island->screen());
        auto *layer = LayerShellQt::Window::get(this);
        layer->setScope(QStringLiteral("dock"));
        layer->setLayer(LayerShellQt::Window::LayerBottom);
        layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop) | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight);
        layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        QObject::connect(island, &QObject::destroyed, this, &QObject::deleteLater);
    }
    void setSpace(int height)
    {
        LayerShellQt::Window::get(this)->setExclusiveZone(height);
        resize(m_island->screen() ? m_island->screen()->size().width() : 1, height);
        show();
    }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(QRect(QPoint(), size()), Qt::transparent);
    }

private:
    QWindow *m_island;
};
QPointer<Spacer> spacer;

// A layer surface stays on the output it was made for, and is dismissed with it: it's made again.
void mapAgain(QWindow *window)
{
    if (!window->isVisible())
        return;
    window->hide();
    window->show();
}
}

void InputRegion::reserve(QWindow *window, int height)
{
    if (!window)
        return;
    if (KWindowSystem::isPlatformX11()) {
        X11Window::get(window)->setReserved(height);
        return;
    }
    if (height <= 0) {
        delete spacer;
        return;
    }
    if (!spacer)
        spacer = new Spacer(window);
    spacer->setSpace(height);
}

QRect InputRegion::maskRect(const QRectF &rect)
{
    const QRect r = rect.toAlignedRect();
    return r.isEmpty() ? QRect(r.topLeft(), QSize(1, 1)) : r;
}

QRegion InputRegion::inputRegion(const QVariantList &shapes)
{
    QRegion region;
    for (const QVariant &value : shapes) {
        const QVariantMap shape = value.toMap();
        const QRectF rect = shape.value(QStringLiteral("rect")).toRectF();
        // Without the curves of the notch, which are outside of its rect.
        if (!rect.isEmpty())
            region += islandRegion(maskRect(rect), shape.value(QStringLiteral("radius")).toReal(), shape.value(QStringLiteral("topRadius")).toReal(), 0,
                                   shape.value(QStringLiteral("side")).toString());
    }
    return region.isEmpty() ? QRegion(maskRect(shapes.value(0).toMap().value(QStringLiteral("rect")).toRectF())) : region;
}

void InputRegion::set(QWindow *window, const QVariantList &shapes)
{
    if (!window)
        return;
    if (KWindowSystem::isPlatformX11())
        X11Window::get(window)->setInput(inputRegion(shapes));
    else
        window->setMask(inputRegion(shapes));
}

void InputRegion::setKeyboard(QWindow *window, bool on, bool exclusive)
{
    if (!window)
        return;
    if (KWindowSystem::isPlatformX11()) {
        X11Window::get(window)->setKeyboard(on);
        return;
    }
    LayerShellQt::Window::get(window)->setKeyboardInteractivity(!on      ? LayerShellQt::Window::KeyboardInteractivityNone
                                                                 : exclusive ? LayerShellQt::Window::KeyboardInteractivityExclusive
                                                                             : LayerShellQt::Window::KeyboardInteractivityOnDemand);
}

void InputRegion::moveToScreen(QWindow *window, QScreen *screen)
{
    for (QWindow *w : {window, static_cast<QWindow *>(spacer)}) {
        if (!w)
            continue;
        auto *layer = LayerShellQt::Window::get(w);
        // Not the window's own: Qt changes that one when an output goes, and as the compositor places it.
        if (layer->screen() == screen)
            continue;
        layer->setCloseOnDismissed(false);
        layer->setScreen(screen);
        w->setScreen(screen);
        mapAgain(w);
    }
}

void InputRegion::setLayer(QWindow *window, bool overlay)
{
    // On X11 the island is always in front; see X11Window::applyType().
    if (window && !KWindowSystem::isPlatformX11())
        LayerShellQt::Window::get(window)->setLayer(overlay ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
}

void InputRegion::setOverlay(QWindow *window)
{
    if (!window)
        return;
    window->setFlags(window->flags() | Qt::FramelessWindowHint | Qt::WindowTransparentForInput | Qt::WindowDoesNotAcceptFocus);
    if (KWindowSystem::isPlatformX11()) {
        X11Window::makeOverlay(window);
        return;
    }
    coverScreen(window);
}

void InputRegion::setFloating(QWindow *window)
{
    if (!window)
        return;
    window->setFlags(window->flags() | Qt::FramelessWindowHint);
    if (KWindowSystem::isPlatformX11()) {
        X11Window::get(window)->makeFloating();
        return;
    }
    coverScreen(window);
}

void InputRegion::placeAtSide(QWindow *window, const QString &side, int top)
{
    if (!window)
        return;
    const bool left = side == QLatin1String("left");
    if (KWindowSystem::isPlatformX11()) {
        X11Window::get(window)->placeAtSide(left, top);
        return;
    }
    auto *layer = LayerShellQt::Window::get(window);
    if (!window->handle()) {
        QObject::connect(window, &QWindow::screenChanged, window, [window] { mapAgain(window); });
        layer->setScope(QStringLiteral("dock"));
        layer->setLayer(LayerShellQt::Window::LayerTop);
        layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop) | LayerShellQt::Window::AnchorBottom
                          | (left ? LayerShellQt::Window::AnchorLeft : LayerShellQt::Window::AnchorRight));
        // Next to what keeps room for itself, and keeping none.
        layer->setExclusiveZone(0);
        layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    }
    layer->setMargins({0, top, 0, 0});
}

void InputRegion::coverScreen(QWindow *window)
{
    QObject::connect(window, &QWindow::screenChanged, window, [window] { mapAgain(window); });
    auto *layer = LayerShellQt::Window::get(window);
    layer->setScope(QStringLiteral("dock"));
    layer->setLayer(LayerShellQt::Window::LayerTop);
    layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop) | LayerShellQt::Window::AnchorBottom | LayerShellQt::Window::AnchorLeft
                      | LayerShellQt::Window::AnchorRight);
    layer->setExclusiveZone(-1);
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
}

QRegion InputRegion::islandRegion(const QRectF &rect, qreal radius, qreal topRadius, qreal ear, const QString &side)
{
    if (rect.isEmpty())
        return {};
    if (!side.isEmpty()) {
        // The same outline, with its top turned to that side.
        const QTransform turn = side == QLatin1String("left") ? QTransform(0, 1, 1, 0, rect.left(), rect.top()) : QTransform(0, 1, -1, 0, rect.right(), rect.top());
        return turn.map(islandRegion(QRectF(0, 0, rect.height(), rect.width()), radius, topRadius, ear));
    }
    QPainterPath path;
    const qreal d = 2 * radius;
    // Only one of the two is ever non-zero.
    const qreal corner = topRadius + ear;
    const QSizeF top(2 * corner, 2 * corner);
    // arcTo() leaves a corner without a radius out.
    const auto arc = [&path](const QRectF &r, qreal from, qreal sweep) {
        if (r.isNull())
            path.lineTo(r.topLeft());
        else
            path.arcTo(r, from, sweep);
    };
    path.moveTo(rect.left() + topRadius - ear, rect.top());
    path.lineTo(rect.right() - topRadius + ear, rect.top());
    arc(QRectF(QPointF(rect.right() - 2 * topRadius, rect.top()), top), 90, topRadius > 0 ? -90 : 90);
    arc(QRectF(rect.right() - d, rect.bottom() - d, d, d), 0, -90);
    arc(QRectF(rect.left(), rect.bottom() - d, d, d), 270, -90);
    arc(QRectF(QPointF(rect.left() - 2 * ear, rect.top()), top), topRadius > 0 ? 180 : 0, topRadius > 0 ? -90 : 90);
    return QRegion(path.toFillPolygon().toPolygon());
}

void InputRegion::setBlur(QWindow *window, const QVariantList &shapes, bool on)
{
    if (!window)
        return;
    QRegion outline;
    QRegion region;
    for (const QVariant &value : shapes) {
        const QVariantMap shape = value.toMap();
        const QRectF rect = shape.value(QStringLiteral("rect")).toRectF();
        const qreal radius = shape.value(QStringLiteral("radius")).toReal();
        const qreal topRadius = shape.value(QStringLiteral("topRadius")).toReal();
        const qreal ear = shape.value(QStringLiteral("ear")).toReal();
        const QString side = shape.value(QStringLiteral("side")).toString();
        outline += islandRegion(rect, radius, topRadius, ear, side);
        // KWin cuts the region in whole pixels, so keep its steps 1px inside the smooth outline.
        const bool pill = topRadius > 0;
        const auto inset = [pill, &side](const char *edge) { return pill || side != QLatin1String(edge) ? 1 : 0; };
        region += islandRegion(rect.adjusted(inset("left"), pill || !side.isEmpty() ? 1 : 0, -inset("right"), -1), qMax(0.0, radius - 1), pill ? qMax(0.0, topRadius - 1) : 0, ear, side);
    }
    if (KWindowSystem::isPlatformX11())
        X11Window::get(window)->setOutline(outline);
    KWindowEffects::enableBlurBehind(window, on && !region.isEmpty(), region);
}

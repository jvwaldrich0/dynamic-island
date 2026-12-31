#include "fullscreenwatcher.h"
#include "inputregion.h"
#include "shell.h"
#include "x11window.h"

#include <KSignalHandler>
#include <KWindowSystem>
#include <LayerShellQt/Window>
#include <QApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QEventLoop>
#include <QOpenGLContext>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQuickWindow>
#include <QScreen>
#include <QTimer>

#include <csignal>

int main(int argc, char *argv[])
{
    // QApplication, not QGuiApplication: the settings window uses the desktop style, which needs QtWidgets.
    QApplication app(argc, argv);
    // KGlobalAccel files the shortcut under this app in System Settings → Shortcuts.
    app.setDesktopFileName(QStringLiteral("waldrich-island"));
    app.setApplicationDisplayName(QStringLiteral("Island"));

    // One island per session: a second one would be drawn on top of the first. Without a bus, open anyway.
    auto bus = QDBusConnection::sessionBus();
    if (bus.isConnected() && !bus.registerService(QString::fromLatin1(Shell::kService))) {
        if (app.arguments().contains(QLatin1String("--settings"))) {
            QDBusMessage show = QDBusMessage::createMethodCall(QString::fromLatin1(Shell::kService), QString::fromLatin1(Shell::kPath),
                                                               QString::fromLatin1(Shell::kInterface), QStringLiteral("showSettings"));
            bus.call(show << qEnvironmentVariable("XDG_ACTIVATION_TOKEN"));
            return 0;
        }
        qWarning("Island is already open.");
        return 0;
    }

    // Stopped by its service or at logout: quit, so that Plasma gets its popups back.
    bool stopped = false;
    KSignalHandler::self()->watchSignal(SIGTERM);
    QObject::connect(KSignalHandler::self(), &KSignalHandler::signalReceived, &app, [&stopped] {
        stopped = true;
        QCoreApplication::quit();
    });

    // Closing the settings window must not quit the island.
    app.setQuitOnLastWindowClosed(false);

    // Plasma can have every app drawn without the graphics card, which leaves round corners jagged and
    // effects out. Only this island goes back to the card, and only if it works; QT_QUICK_BACKEND wins.
    if (!qEnvironmentVariableIsSet("QT_QUICK_BACKEND") && QQuickWindow::sceneGraphBackend() == QLatin1String("software")
        && QOpenGLContext().create())
        QQuickWindow::setSceneGraphBackend(QString());

    QQmlApplicationEngine engine;
    // Kirigami's theme chooses the system's text rendering on an unscaled screen when it's first used, here.
    // That is only sharp at its own size, and the island is drawn at the size the screen and the user ask for.
    QQmlComponent theme(&engine);
    theme.setData("import QtQuick; import org.kde.kirigami as Kirigami; Item { property color c: Kirigami.Theme.textColor }", QUrl());
    delete theme.create();
    QQuickWindow::setTextRenderType(QQuickWindow::QtTextRendering);
    engine.loadFromModule("Island", "Main");
    if (engine.rootObjects().isEmpty())
        return 1;

    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (KWindowSystem::isPlatformX11()) {
        X11Window::get(window)->show();
        return app.exec();
    }

    auto *layer = LayerShellQt::Window::get(window);
    // KWin maps unknown scopes to a normal window, which Show Desktop hides.
    layer->setScope(QStringLiteral("dock"));
    layer->setLayer(LayerShellQt::Window::LayerTop);
    layer->setAnchors(LayerShellQt::Window::AnchorTop);
    // -1 ignores other docks' reserved space, so a top panel doesn't push the island below it.
    layer->setExclusiveZone(-1);
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    layer->setMargins({0, 0, 0, 0});
    if (auto *watcher = window->findChild<FullScreenWatcher *>()) {
        const auto toMainScreen = [window, watcher] {
            for (QScreen *screen : QGuiApplication::screens())
                if (screen->name() == watcher->primary())
                    InputRegion::moveToScreen(window, screen);
        };
        QObject::connect(watcher, &FullScreenWatcher::primaryChanged, window, toMainScreen);
        // KWin's word can come before the screen does.
        QObject::connect(&app, &QGuiApplication::screenAdded, window, toMainScreen);
        // It tells in a moment; don't start on another screen and jump.
        if (app.screens().size() > 1 && watcher->loaded() && watcher->primary().isEmpty()) {
            QEventLoop wait;
            QObject::connect(watcher, &FullScreenWatcher::primaryChanged, &wait, &QEventLoop::quit);
            QTimer::singleShot(1000, &wait, &QEventLoop::quit);
            wait.exec();
        }
    }
    window->show();

    // quit() does nothing before exec().
    if (stopped)
        QMetaObject::invokeMethod(&app, &QCoreApplication::quit, Qt::QueuedConnection);
    return app.exec();
}

#include "fullscreenwatcher.h"
#include "kwinscript.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QJsonArray>
#include <QJsonDocument>

namespace
{
const QString kService = QStringLiteral("lu.waldrich.Island");
const QString kPath = QStringLiteral("/FullScreen");
const QString kScriptName = QStringLiteral("waldrich-island-fullscreen");
}

FullScreenWatcher::FullScreenWatcher(QObject *parent)
    : QObject(parent)
{
}

FullScreenWatcher::~FullScreenWatcher()
{
    unloadScript();
}

void FullScreenWatcher::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on)
        loadScript();
    else
        unloadScript();
    Q_EMIT enabledChanged();
}

void FullScreenWatcher::setScreenName(const QString &name)
{
    if (name == m_screen)
        return;
    m_screen = name;
    Q_EMIT screenNameChanged();
    update();
}

void FullScreenWatcher::reportActivated(const QString &output, bool fullScreen, const QString &resourceClass)
{
    if (resourceClass.isEmpty() || resourceClass == QLatin1String("waldrich-island"))
        return;
    m_output = output;
    m_fullScreen = fullScreen;
    update();
    Q_EMIT switched();
}

void FullScreenWatcher::reportFullScreen(const QString &output, bool fullScreen)
{
    m_output = output;
    m_fullScreen = fullScreen;
    update();
}

void FullScreenWatcher::reportFilled(const QString &outputs)
{
    m_filledOutputs.clear();
    for (const QJsonValue &name : QJsonDocument::fromJson(outputs.toUtf8()).array())
        m_filledOutputs << name.toString();
    update();
}

void FullScreenWatcher::reportPrimary(const QString &output)
{
    // With every screen off there is none, and the island stays where it is.
    if (output.isEmpty() || output == m_primary)
        return;
    m_primary = output;
    Q_EMIT primaryChanged();
}

void FullScreenWatcher::toggleMaximized()
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"), QStringLiteral("/component/kwin"),
                                                       QStringLiteral("org.kde.kglobalaccel.Component"), QStringLiteral("invokeShortcut"));
    call << QStringLiteral("Window Maximize");
    QDBusConnection::sessionBus().asyncCall(call);
}

void FullScreenWatcher::update()
{
    const bool filled = m_screen.isEmpty() ? !m_filledOutputs.isEmpty() : m_filledOutputs.contains(m_screen);
    if (filled != m_filled) {
        m_filled = filled;
        Q_EMIT filledChanged();
    }
    const bool on = m_fullScreen && (m_screen.isEmpty() || m_output == m_screen);
    if (on == m_active)
        return;
    m_active = on;
    Q_EMIT activeChanged();
}

void FullScreenWatcher::loadScript()
{
    auto bus = QDBusConnection::sessionBus();
    // Another running island owns the name; its script must stay loaded.
    if (!bus.registerService(kService)) {
        qWarning("FullScreenWatcher: could not take %s on the session bus", qPrintable(kService));
        return;
    }
    if (!bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots)) {
        bus.unregisterService(kService);
        return;
    }
    m_loaded = true;
    KWinScript::load(QStringLiteral("fullscreen.js"), kScriptName);
}

void FullScreenWatcher::unloadScript()
{
    if (!m_loaded)
        return;
    m_loaded = false;
    auto bus = QDBusConnection::sessionBus();
    KWinScript::unload(kScriptName);
    bus.unregisterObject(kPath);
    bus.unregisterService(kService);
}

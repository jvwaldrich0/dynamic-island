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

QStringList names(const QString &json)
{
    QStringList list;
    for (const QJsonValue &name : QJsonDocument::fromJson(json.toUtf8()).array())
        list << name.toString();
    return list;
}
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
    Q_EMIT freeTopChanged();
    update();
}

void FullScreenWatcher::reportActivated(const QString &resourceClass)
{
    if (!resourceClass.isEmpty() && resourceClass != QLatin1String("waldrich-island"))
        Q_EMIT switched();
}

void FullScreenWatcher::reportCovered(const QString &outputs)
{
    m_coveredOutputs = names(outputs);
    update();
}

void FullScreenWatcher::reportFilled(const QString &outputs)
{
    m_filledOutputs = names(outputs);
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

void FullScreenWatcher::reportTops(const QString &tops)
{
    m_tops = QJsonDocument::fromJson(tops.toUtf8()).toVariant().toMap();
    Q_EMIT freeTopChanged();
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
    const bool on = m_screen.isEmpty() ? !m_coveredOutputs.isEmpty() : m_coveredOutputs.contains(m_screen);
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

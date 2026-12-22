#include "windowtiler.h"
#include "kwinscript.h"

#include <KConfig>
#include <KConfigGroup>
#include <KModifierKeyInfo>
#include <QDBusConnection>
#include <QVariant>

namespace
{
const QString kService = QStringLiteral("io.github.jvwaldrich0.DynamicIsland.Tiling");
const QString kPath = QStringLiteral("/Tiling");
const QString kScriptName = QStringLiteral("dynamic-island-tiling");
}

WindowTiler::WindowTiler(QObject *parent)
    : QObject(parent)
{
}

WindowTiler::~WindowTiler()
{
    stop();
}

void WindowTiler::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on)
        start();
    else
        stop();
    Q_EMIT enabledChanged();
}

void WindowTiler::start()
{
    auto bus = QDBusConnection::sessionBus();
    // Another running island owns the name; its script must stay loaded.
    if (!bus.registerService(kService)) {
        qWarning("WindowTiler: could not take %s on the session bus", qPrintable(kService));
        return;
    }
    if (!bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots)) {
        bus.unregisterService(kService);
        return;
    }
    m_loaded = true;
    KWinScript::load(QStringLiteral("tiling.js"), kScriptName);

    m_keys = new KModifierKeyInfo(this);
    connect(m_keys, &KModifierKeyInfo::keyPressed, this, [this](Qt::Key key, bool pressed) {
        bool &held = key == Qt::Key_Control ? m_ctrl : m_alt;
        if ((key != Qt::Key_Control && key != Qt::Key_Alt) || held == pressed)
            return;
        held = pressed;
        Q_EMIT keysChanged();
    });
}

void WindowTiler::stop()
{
    if (!m_loaded)
        return;
    m_loaded = false;
    delete m_keys;
    m_keys = nullptr;
    m_ctrl = m_alt = false;
    Q_EMIT keysChanged();
    KWinScript::unload(kScriptName);
    auto bus = QDBusConnection::sessionBus();
    bus.unregisterObject(kPath);
    bus.unregisterService(kService);
}

QVariant WindowTiler::pass(const char *method, const QString &text)
{
    QVariant answer;
    if (m_handler)
        QMetaObject::invokeMethod(m_handler, method, Q_RETURN_ARG(QVariant, answer), Q_ARG(QVariant, text));
    return answer;
}

bool WindowTiler::began(const QString &text) { return pass("began", text).toBool(); }
bool WindowTiler::moved(const QString &text) { return pass("moved", text).toBool(); }
QString WindowTiler::finished(const QString &text) { return pass("finished", text).toString(); }
QString WindowTiler::act(const QString &text) { return pass("act", text).toString(); }

QString WindowTiler::kzonesLayouts()
{
    const KConfig config(QStringLiteral("kwinrc"), KConfig::SimpleConfig);
    return config.group(QStringLiteral("Script-kzones")).readEntry("layoutsJson", QString());
}

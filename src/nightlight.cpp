#include "nightlight.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>

namespace
{
const QString kService = QStringLiteral("org.kde.KWin");
const QString kPath = QStringLiteral("/org/kde/KWin/NightLight");
const QString kInterface = QStringLiteral("org.kde.KWin.NightLight");
const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
const QString kGroup = QStringLiteral("NightColor");
}

NightLight::NightLight(const QString &configFile, QObject *parent)
    : QObject(parent)
    , m_config(configFile)
{
    m_saving.setSingleShot(true);
    m_saving.setInterval(80);
    connect(&m_saving, &QTimer::timeout, this, &NightLight::save);
    m_previewEnd.setSingleShot(true);
    m_previewEnd.setInterval(1500);
    connect(&m_previewEnd, &QTimer::timeout, this, [this] { call(QStringLiteral("stopPreview")); });
    QDBusConnection::sessionBus().connect(kService, kPath, kProperties, QStringLiteral("PropertiesChanged"), this,
                                          SLOT(onPropertiesChanged(QString, QVariantMap, QStringList)));
    readConfig();
    refresh();
}

NightLight::~NightLight()
{
    if (m_saving.isActive())
        save();
}

int NightLight::warmthOf(int kelvin)
{
    return qRound((kCoolest - qBound(kWarmest, kelvin, kCoolest)) * 100.0 / (kCoolest - kWarmest));
}

int NightLight::kelvinOf(int warmth)
{
    return kCoolest - qRound(qBound(0, warmth, 100) * (kCoolest - kWarmest) / 100.0);
}

void NightLight::refresh()
{
    auto get = QDBusMessage::createMethodCall(kService, kPath, kProperties, QStringLiteral("GetAll"));
    get << kInterface;
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(get), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QVariantMap> reply = *w;
        take(reply.isValid() ? reply.value() : QVariantMap{{QStringLiteral("available"), false}});
    });
}

void NightLight::onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &)
{
    if (interface == kInterface)
        take(changed);
}

void NightLight::take(const QVariantMap &p)
{
    m_available = p.value(QStringLiteral("available"), m_available).toBool();
    m_running = p.value(QStringLiteral("running"), m_running).toBool();
    m_daylight = p.value(QStringLiteral("daylight"), m_daylight).toBool();
    m_inhibited = p.value(QStringLiteral("inhibited"), m_inhibited).toBool();
    m_next = p.value(QStringLiteral("scheduledTransitionDateTime"), m_next / 1000).toDouble() * 1000;
    readConfig();
    Q_EMIT changed();
}

void NightLight::readConfig()
{
    // What was just chosen here is newer than the file.
    if (m_saving.isActive())
        return;
    const KConfig config(m_config);
    const KConfigGroup group = config.group(kGroup);
    m_on = group.readEntry("Active", false);
    m_kelvin = group.readEntry("NightTemperature", 4500);
}

void NightLight::save()
{
    KConfig config(m_config);
    KConfigGroup group = config.group(kGroup);
    // Notify is what KWin listens to.
    group.writeEntry("Active", m_on, KConfig::Notify);
    group.writeEntry("NightTemperature", m_kelvin, KConfig::Notify);
    config.sync();
}

void NightLight::call(const QString &method, const QVariantList &args)
{
    auto message = QDBusMessage::createMethodCall(kService, kPath, kInterface, method);
    message.setArguments(args);
    QDBusConnection::sessionBus().send(message);
}

void NightLight::setOn(bool on)
{
    if (on == m_on)
        return;
    m_on = on;
    m_saving.stop();
    save();
    Q_EMIT changed();
}

void NightLight::setWarmth(int warmth)
{
    warmth = qBound(0, warmth, 100);
    if (m_on && warmth == this->warmth())
        return;
    m_on = true;
    m_kelvin = kelvinOf(warmth);
    if (!m_saving.isActive())
        m_saving.start();
    if (m_daylight && !m_inhibited) {
        call(QStringLiteral("preview"), {uint(m_kelvin)});
        m_previewEnd.start();
    }
    Q_EMIT changed();
}

#include "proxysettings.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QMap>
#include <QRegularExpression>

namespace
{
const QString kPath = QStringLiteral("/KIO/Scheduler");
const QString kInterface = QStringLiteral("org.kde.KIO.Scheduler");
const QString kReparse = QStringLiteral("reparseSlaveConfiguration");
// KProtocolManager's ProxyType.
enum { None = 0, Manual = 1, Script = 2, Detect = 3, Environment = 4 };
}

ProxySettings::ProxySettings(QObject *parent)
    : ProxySettings(QStringLiteral("kioslaverc"), parent)
{
}

ProxySettings::ProxySettings(const QString &configFile, QObject *parent)
    : QObject(parent)
    , m_config(configFile)
{
    // What System Settings tells every KDE app after a change, and so do we.
    QDBusConnection::sessionBus().connect(QString(), kPath, kInterface, kReparse, this, SLOT(refresh()));
    refresh();
}

QString ProxySettings::fromKde(const QString &value)
{
    static const QRegularExpression scheme(QStringLiteral("^[a-z0-9]+://"), QRegularExpression::CaseInsensitiveOption);
    QString out = value.trimmed();
    out.remove(scheme);
    while (out.endsWith(QLatin1Char('/')))
        out.chop(1);
    return out.replace(QLatin1Char(' '), QLatin1Char(':'));
}

QString ProxySettings::toKde(const QString &value, const QString &scheme)
{
    const QString plain = fromKde(value);
    const qsizetype colon = plain.lastIndexOf(QLatin1Char(':'));
    return colon < 0 ? QString() : scheme + QStringLiteral("://") + plain.left(colon) + QLatin1Char(' ') + plain.mid(colon + 1);
}

bool ProxySettings::valid(const QString &address)
{
    static const QRegularExpression re(QStringLiteral("^([^\\s:/]+|\\[[0-9a-fA-F:]+\\]):(\\d{1,5})$"));
    const auto match = re.match(fromKde(address));
    const int port = match.captured(2).toInt();
    return match.hasMatch() && port > 0 && port < 65536;
}

void ProxySettings::refresh()
{
    const KConfig config(m_config, KConfig::NoGlobals);
    const KConfigGroup group(&config, QStringLiteral("Proxy Settings"));
    const int type = group.readEntry("ProxyType", int(None));
    m_mode = type == Manual ? QStringLiteral("manual") : type == Script || type == Detect ? QStringLiteral("auto")
        : type == Environment ? QStringLiteral("system") : QStringLiteral("off");
    m_http = fromKde(group.readEntry("httpProxy", QString()));
    if (m_http.isEmpty())
        m_http = fromKde(group.readEntry("httpsProxy", QString()));
    m_socks = fromKde(group.readEntry("socksProxy", QString()));
    m_except = group.readEntry("NoProxyFor", QString());
    // Detecting it takes no script, so one kept from before isn't in use.
    m_script = type == Detect ? QString() : group.readEntry("Proxy Config Script", QString());
    Q_EMIT changed();
}

void ProxySettings::write(int type, const QMap<QString, QString> &values)
{
    {
        KConfig config(m_config, KConfig::NoGlobals);
        KConfigGroup group(&config, QStringLiteral("Proxy Settings"));
        group.writeEntry("ProxyType", type);
        for (auto it = values.cbegin(); it != values.cend(); ++it)
            group.writeEntry(it.key(), it.value());
    }
    QDBusMessage signal = QDBusMessage::createSignal(kPath, kInterface, kReparse);
    signal << QString();
    QDBusConnection::sessionBus().send(signal);
    refresh();
}

void ProxySettings::turnOff()
{
    write(None);
}

bool ProxySettings::turnOn()
{
    if (!m_http.isEmpty() || !m_socks.isEmpty())
        write(Manual);
    else if (!m_script.isEmpty())
        write(Script);
    else
        return false;
    return true;
}

void ProxySettings::useManual(const QString &http, const QString &socks, const QString &except)
{
    const QString plain = toKde(http, QStringLiteral("http"));
    write(Manual, {{QStringLiteral("httpProxy"), plain},
                   {QStringLiteral("httpsProxy"), plain},
                   {QStringLiteral("socksProxy"), toKde(socks, QStringLiteral("socks"))},
                   {QStringLiteral("NoProxyFor"), except.trimmed()}});
}

void ProxySettings::useAutomatic(const QString &script)
{
    if (script.trimmed().isEmpty())
        write(Detect);
    else
        write(Script, {{QStringLiteral("Proxy Config Script"), script.trimmed()}});
}

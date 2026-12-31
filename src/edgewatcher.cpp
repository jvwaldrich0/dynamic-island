#include "edgewatcher.h"
#include "kwinscript.h"

#include <QDBusConnection>
#include <QJsonArray>
#include <QJsonDocument>

namespace
{
const QString kService = QStringLiteral("lu.waldrich.Island.Edges");
const QString kPath = QStringLiteral("/Edges");
const QString kScriptName = QStringLiteral("waldrich-island-edges");
}

EdgeWatcher::EdgeWatcher(QObject *parent)
    : QObject(parent)
{
}

EdgeWatcher::~EdgeWatcher()
{
    setSides({});
}

void EdgeWatcher::setSides(const QStringList &sides)
{
    if (sides == m_sides)
        return;
    auto bus = QDBusConnection::sessionBus();
    if (!m_sides.isEmpty()) {
        KWinScript::unload(kScriptName);
        bus.unregisterObject(kPath);
        bus.unregisterService(kService);
    }
    m_sides = sides;
    Q_EMIT sidesChanged();
    if (sides.isEmpty())
        return;
    if (!bus.registerService(kService) || !bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots)) {
        qWarning("EdgeWatcher: could not take %s on the session bus", qPrintable(kService));
        return;
    }
    KWinScript::load(QStringLiteral("edges.js"), kScriptName);
}

QString EdgeWatcher::wanted() const
{
    return QString::fromUtf8(QJsonDocument(QJsonArray::fromStringList(m_sides)).toJson(QJsonDocument::Compact));
}

void EdgeWatcher::push(const QString &side, int x, int y)
{
    if (m_sides.contains(side) && (QPoint(x, y) - m_origin).manhattanLength() <= 2)
        Q_EMIT pushed(side);
}

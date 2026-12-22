#include "kwinscript.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QStandardPaths>

namespace
{
QDBusMessage scripting(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting"), QStringLiteral("org.kde.kwin.Scripting"), method);
}
}

bool KWinScript::load(const QString &file, const QString &name)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    QDir().mkpath(dir);
    const QString path = dir + QLatin1Char('/') + file;
    QFile::remove(path);
    if (!QFile::copy(QStringLiteral(":/data/kwin/") + file, path)) {
        qWarning("KWinScript: could not write %s", qPrintable(path));
        return false;
    }
    auto bus = QDBusConnection::sessionBus();
    bus.call(scripting(QStringLiteral("unloadScript")) << name);
    const QDBusReply<int> id = bus.call(scripting(QStringLiteral("loadScript")) << path << name);
    if (!id.isValid() || id.value() < 0) {
        qWarning("KWinScript: KWin did not load %s", qPrintable(file));
        return false;
    }
    // Not run() on the script's own object: KWin numbers scripts by how many are loaded, so after one
    // is unloaded a new one can share a number, and that object is still the older script. This
    // starts every loaded script that isn't running yet.
    bus.call(scripting(QStringLiteral("start")));
    return true;
}

void KWinScript::unload(const QString &name)
{
    QDBusConnection::sessionBus().call(scripting(QStringLiteral("unloadScript")) << name);
}

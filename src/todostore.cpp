#include "todostore.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QUuid>

TodoStore::TodoStore(QObject *parent)
    : TodoStore(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/dynamic-island/todo.json"), parent, QStringLiteral("io.github.jvwaldrich0.VitroTasks"))
{
}

TodoStore::TodoStore(const QString &file, QObject *parent, const QString &app)
    : QObject(parent)
    , m_file(file)
    , m_app(app)
{
    QDir().mkpath(QFileInfo(m_file).absolutePath());
    load();
    auto bus = QDBusConnection::sessionBus();
    if (m_app.isEmpty() || !bus.isConnected())
        return;
    bus.connect(m_app, QStringLiteral("/Tasks"), m_app, QStringLiteral("Changed"), this, SLOT(fetch()));
    auto *watcher = new QDBusServiceWatcher(m_app, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &TodoStore::fetch);
    // Closed, its tasks stay on show and the next change starts it again. Uninstalled, the file is back.
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        if (m_remote && !appInstalled())
            load();
    });
    if (appInstalled())
        fetch();
}

bool TodoStore::appInstalled() const
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus->isServiceRegistered(m_app) || bus->activatableServiceNames().value().contains(m_app);
}

QDBusPendingCallWatcher *TodoStore::call(const QString &method, const QVariantList &arguments)
{
    auto message = QDBusMessage::createMethodCall(m_app, QStringLiteral("/Tasks"), m_app, method);
    message.setArguments(arguments);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, watcher, &QObject::deleteLater);
    return watcher;
}

void TodoStore::fetch()
{
    auto *watcher = call(QStringLiteral("Today"));
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        const QDBusPendingReply<QString> reply = *watcher;
        if (reply.isError()) {
            if (m_remote && !appInstalled())
                load();
            return;
        }
        if (!m_remote) {
            m_remote = true;
            moveToApp();
        }
        const QVariantList items = QJsonDocument::fromJson(reply.value().toUtf8()).array().toVariantList();
        if (items == m_items)
            return;
        m_items = items;
        Q_EMIT itemsChanged();
    });
}

// What was still to do in the file goes to the app, and leaves the file once it's there.
void TodoStore::moveToApp()
{
    for (const QVariant &v : std::as_const(m_items)) {
        const QVariantMap item = v.toMap();
        if (item.value(QStringLiteral("done")).toBool())
            continue;
        auto *watcher = call(QStringLiteral("Add"), {item.value(QStringLiteral("text"))});
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, id = item.value(QStringLiteral("id")).toString()] {
            const QDBusPendingReply<QString> reply = *watcher;
            if (reply.isError() || reply.value().isEmpty())
                return;
            TodoStore file(m_file);
            file.remove(id);
        });
    }
}

QVariantMap TodoStore::nextOpen() const
{
    for (const QVariant &v : m_items) {
        const QVariantMap item = v.toMap();
        if (!item.value(QStringLiteral("done")).toBool())
            return item;
    }
    return {};
}

int TodoStore::openCount() const
{
    int n = 0;
    for (const QVariant &v : m_items)
        n += v.toMap().value(QStringLiteral("done")).toBool() ? 0 : 1;
    return n;
}

QString TodoStore::newId() const
{
    return QUuid::createUuid().toString(QUuid::WithoutBraces).left(8) + QString::number(QDateTime::currentMSecsSinceEpoch(), 36);
}

int TodoStore::indexOf(const QString &id) const
{
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items.at(i).toMap().value(QStringLiteral("id")).toString() == id)
            return i;
    return -1;
}

QString TodoStore::add(const QString &text)
{
    const QString t = text.simplified();
    if (t.isEmpty())
        return {};
    if (m_remote) {
        // The app gives the id, and its list follows with Changed.
        auto *watcher = call(QStringLiteral("Add"), {t});
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, t] {
            if (watcher->isError()) { // never lose what was typed: it goes to the file, and from there to the app later
                TodoStore file(m_file);
                file.add(t);
                load();
            }
        });
        return {};
    }
    const QString id = newId();
    m_items.append(QVariantMap{{QStringLiteral("id"), id},
                               {QStringLiteral("text"), t},
                               {QStringLiteral("done"), false},
                               {QStringLiteral("created"), QDateTime::currentMSecsSinceEpoch()}});
    save();
    return id;
}

void TodoStore::setDone(const QString &id, bool done)
{
    const int i = indexOf(id);
    if (i < 0)
        return;
    QVariantMap item = m_items.at(i).toMap();
    if (item.value(QStringLiteral("done")).toBool() == done)
        return;
    item.insert(QStringLiteral("done"), done);
    m_items[i] = item;
    if (m_remote)
        call(QStringLiteral("SetDone"), {id, done});
    save();
}

QVariantMap TodoStore::remove(const QString &id)
{
    const int i = indexOf(id);
    if (i < 0)
        return {};
    const QVariantMap removed{{QStringLiteral("item"), m_items.takeAt(i)}, {QStringLiteral("index"), i}};
    if (m_remote)
        call(QStringLiteral("Remove"), {id});
    save();
    return removed;
}

void TodoStore::restore(const QVariantMap &removed)
{
    const QVariantMap item = removed.value(QStringLiteral("item")).toMap();
    const QString id = item.value(QStringLiteral("id")).toString();
    if (id.isEmpty() || item.value(QStringLiteral("text")).toString().isEmpty() || indexOf(id) >= 0)
        return;
    const int at = qBound(0, removed.value(QStringLiteral("index")).toInt(), int(m_items.size()));
    m_items.insert(at, item);
    if (m_remote)
        call(QStringLiteral("Restore"), {id});
    save();
}

void TodoStore::clearDone()
{
    const int before = m_items.size();
    m_items.erase(std::remove_if(m_items.begin(), m_items.end(), [](const QVariant &v) { return v.toMap().value(QStringLiteral("done")).toBool(); }),
                  m_items.end());
    if (m_items.size() == before)
        return;
    if (m_remote)
        call(QStringLiteral("ClearDone"));
    save();
}

void TodoStore::show(const QString &id)
{
    if (m_remote)
        call(QStringLiteral("Show"), {id});
}

int TodoStore::importJson(const QString &json)
{
    const QJsonArray list = QJsonDocument::fromJson(json.toUtf8()).array();
    int n = 0;
    for (const QJsonValue &v : list) {
        const QString t = v.toObject().value(QStringLiteral("text")).toString().simplified();
        if (t.isEmpty())
            continue;
        m_items.append(QVariantMap{{QStringLiteral("id"), newId() + QString::number(n)},
                                   {QStringLiteral("text"), t},
                                   {QStringLiteral("done"), v.toObject().value(QStringLiteral("done")).toBool()},
                                   {QStringLiteral("created"), QDateTime::currentMSecsSinceEpoch()}});
        ++n;
    }
    if (n > 0)
        save();
    return n;
}

void TodoStore::load()
{
    QFile file(m_file);
    m_items.clear();
    m_remote = false;
    if (file.open(QIODevice::ReadOnly)) {
        const QJsonArray list = QJsonDocument::fromJson(file.readAll()).array();
        for (const QJsonValue &v : list) {
            const QJsonObject o = v.toObject();
            if (o.value(QStringLiteral("id")).toString().isEmpty() || o.value(QStringLiteral("text")).toString().isEmpty())
                continue;
            m_items.append(o.toVariantMap());
        }
    }
    Q_EMIT itemsChanged();
}

void TodoStore::save()
{
    QSaveFile file(m_file);
    if (!m_remote && file.open(QIODevice::WriteOnly)) {
        file.write(QJsonDocument(QJsonArray::fromVariantList(m_items)).toJson(QJsonDocument::Compact));
        file.commit();
    }
    Q_EMIT itemsChanged();
}

QString TodoStore::legacyPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/Unknown Organization/dynamic-island.conf");
}

int TodoStore::importLegacy(const QString &path)
{
    const QString file = path.isEmpty() ? legacyPath() : path;
    // Never creates the file: only reads one that's there.
    if (!QFile::exists(file))
        return 0;
    QSettings old(file, QSettings::IniFormat);
    const QString key = QStringLiteral("TodoList/tasksJson");
    if (!old.contains(key))
        return 0;
    const QString json = old.value(key).toString();
    const int n = m_items.isEmpty() ? importJson(json) : 0;
    old.remove(key);
    old.sync();
    return n;
}

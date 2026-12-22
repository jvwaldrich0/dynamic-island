#pragma once

#include <QDBusServiceWatcher>
#include <QHash>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

#include <functional>

// The devices paired with KDE Connect, for its addon. Everything comes from KDE Connect's own daemon
// on the session bus, and is read again only when that says something changed.
class KdeConnect : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // False when KDE Connect isn't installed; true until that's known.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    // The paired ones: [{ id, name, type, reachable, battery, charging, actions }]. battery is -1
    // when unknown; actions has "ring", "clipboard" and "file" for the plugins the device has on.
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)

public:
    explicit KdeConnect(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool available() const { return m_available; }
    QVariantList devices() const { return m_devices; }

    // One of a device's actions. "file" opens a window to choose what to send.
    Q_INVOKABLE void run(const QString &id, const QString &action);
    void sendFiles(const QString &id, const QStringList &urls);

Q_SIGNALS:
    void enabledChanged();
    void changed();

private Q_SLOTS:
    // Changes come in bursts, one per plugin as a device connects.
    void soon();

private:
    using Done = std::function<void(const QVariant &)>;
    void listen(bool on);
    void reload();
    void call(const QString &path, const QString &interface, const QString &method, const QVariantList &args, Done done = {});
    void set(bool available, const QVariantList &devices);

    bool m_enabled = false;
    bool m_available = true;
    int m_request = 0;
    QVariantList m_devices;
    QTimer m_soon;
    QDBusServiceWatcher m_watcher;
};

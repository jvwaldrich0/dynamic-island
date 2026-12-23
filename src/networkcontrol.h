#pragma once

#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QMap>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>
#include <functional>
#include <qqmlintegration.h>

// A connection's settings, and NetworkManager's objects: path -> interface -> properties.
using NmSettings = QMap<QString, QVariantMap>;
using NmObjects = QMap<QDBusObjectPath, NmSettings>;

// Wi-Fi, network cables and VPNs, from NetworkManager: what there is, what's connected, and
// connecting, disconnecting and forgetting them.
class NetworkControl : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // NetworkManager is running.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    // This computer has a Wi-Fi adapter; it's on; a switch or key on the computer keeps it off.
    Q_PROPERTY(bool hasWifi READ hasWifi NOTIFY changed)
    Q_PROPERTY(bool wifiOn READ wifiOn NOTIFY changed)
    Q_PROPERTY(bool wifiBlocked READ wifiBlocked NOTIFY changed)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    // The networks, the connected one first, then the saved ones, then by signal: [{name, strength (0-100, -1 out
    // of reach), security ("open", "password" or "other", which needs Plasma's own settings), minimum (of
    // the password), known, connected, busy, failed, address}]
    Q_PROPERTY(QVariantList wifi READ wifi NOTIFY changed)
    // The network ports: [{path, name, plugged, connected, busy, failed, speed (Mb/s), address}]
    Q_PROPERTY(QVariantList wired READ wired NOTIFY changed)
    // [{path, name, kind, connected, busy, failed, external (another program's: only to be seen)}]
    Q_PROPERTY(QVariantList vpns READ vpns NOTIFY changed)
    // The way out to the internet: "wifi", "wired" or "" for neither.
    Q_PROPERTY(QString way READ way NOTIFY changed)
    // What NetworkManager found on trying it: "full", "limited", "portal" (a sign-in page) or "".
    Q_PROPERTY(QString internet READ internet NOTIFY changed)
    // The network whose password is wanted: {name, minimum, wrong (the last one didn't work)}, or empty.
    Q_PROPERTY(QVariantMap prompt READ prompt NOTIFY promptChanged)
    // Why the last VPN file couldn't be added, or "".
    Q_PROPERTY(QString importError READ importError NOTIFY importErrorChanged)

public:
    explicit NetworkControl(QObject *parent = nullptr);

    // From an access point's Flags, WpaFlags and RsnFlags: how one gets in, and with what kind of key.
    static QString security(uint flags, uint wpa, uint rsn);
    static QString keyType(uint wpa, uint rsn);
    // nmcli's name for the kind of VPN in a file, or "".
    static QString vpnFileType(const QString &fileName, const QByteArray &content);

    bool available() const { return m_available; }
    bool hasWifi() const { return !m_wifiDevice.isEmpty(); }
    bool wifiOn() const { return m_wifiOn; }
    bool wifiBlocked() const { return m_wifiBlocked; }
    bool scanning() const { return m_scanTimer.isActive(); }
    QVariantList wifi() const { return m_wifi; }
    QVariantList wired() const { return m_wired; }
    QVariantList vpns() const { return m_vpns; }
    QString way() const { return m_way; }
    QString internet() const { return m_internet; }
    QVariantMap prompt() const { return m_prompt; }
    QString importError() const { return m_importError; }

    Q_INVOKABLE void setWifiOn(bool on);
    Q_INVOKABLE void scan();
    // Connects to a network, asking for its password first if it needs one, or disconnects from it.
    Q_INVOKABLE void toggleWifi(const QString &name);
    // Answers the prompt.
    Q_INVOKABLE void join(const QString &password);
    Q_INVOKABLE void cancelPrompt();
    Q_INVOKABLE void forgetWifi(const QString &name);
    Q_INVOKABLE void toggleWired(const QString &path);
    Q_INVOKABLE void toggleVpn(const QString &path);
    Q_INVOKABLE void forgetVpn(const QString &path);
    // Asks for a window to choose a VPN's file (importWanted), and adds the one chosen.
    Q_INVOKABLE void chooseVpn();
    Q_INVOKABLE void importVpn(const QUrl &file);
    Q_INVOKABLE void clearImportError() { setImportError(QString()); }
    // Plasma's own settings, for what isn't here: "network" or "proxy".
    Q_INVOKABLE void openSettings(const QString &page);
    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void changed();
    void scanningChanged();
    void promptChanged();
    void importErrorChanged();
    void importWanted();
    // Plasma's settings are on their way.
    void settingsOpened();
    // It went in, or importError says why not.
    void imported();

private Q_SLOTS:
    void onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated, const QDBusMessage &message);
    void onObjectsChanged();
    void onDeviceState(uint now, uint before, uint reason, const QDBusMessage &message);
    void onSettingsUpdated(const QDBusMessage &message);

private:
    struct Saved {
        QString id, type, kind;
        QByteArray ssid;
        qulonglong used = 0;
    };
    struct Point {
        QByteArray ssid;
        QString path, security, key;
        int strength = -1;
    };
    // Something we asked to connect: its active connection, once there is one, and the settings
    // made for it, which go away again if it doesn't work.
    struct Attempt {
        QString active, made;
    };
    void read(const NmObjects &objects);
    void readSaved(const QString &path);
    void show();
    void call(const QString &path, const QString &interface, const QString &method, const QVariantList &arguments,
              std::function<void(const QDBusMessage &)> done = {});
    void activate(const QString &key, const QString &connection, const QString &device, const QString &point);
    void deactivate(const QString &active);
    void started(const QString &key, const QDBusMessage &reply, bool made);
    void ended(const QString &key, bool failed);
    void ask(const QString &name, bool wrong);
    bool isVpn(const QString &path) const;
    // Set up by another program, not saved here.
    bool isExternal(const QString &path) const;
    void setImportError(const QString &text);
    void endScan();

    NmObjects m_objects;
    // Saved connections, by path. NetworkManager's object list has their paths alone.
    QMap<QString, Saved> m_saved;
    QSet<QString> m_reading;
    // The networks in reach, by name; the strongest access point of each.
    QMap<QString, Point> m_points;
    // Active connections, by saved connection's path.
    QMap<QString, QString> m_active;
    QString m_wifiDevice;
    bool m_available = false, m_wifiOn = false, m_wifiBlocked = false;
    QVariantList m_wifi, m_wired, m_vpns;
    QString m_way, m_internet, m_importError;
    QVariantMap m_prompt;
    // By network name, port or VPN path.
    QMap<QString, Attempt> m_attempts;
    QSet<QString> m_failed;
    QTimer m_scanTimer, m_refreshTimer, m_signalTimer;
    qlonglong m_lastScan = 0;
};

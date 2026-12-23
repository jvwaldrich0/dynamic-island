#pragma once

#include <QMap>
#include <QObject>
#include <qqmlintegration.h>

// KDE's proxy: the one in System Settings, which KDE's apps and Chromium's browsers follow.
class ProxySettings : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // "off", "manual", "auto" (a script, or whatever the network says when there's no script) or "system"
    // (the environment's).
    Q_PROPERTY(QString mode READ mode NOTIFY changed)
    // host:port, or empty.
    Q_PROPERTY(QString http READ http NOTIFY changed)
    Q_PROPERTY(QString socks READ socks NOTIFY changed)
    // Addresses that don't go through it, with commas between them.
    Q_PROPERTY(QString except READ except NOTIFY changed)
    Q_PROPERTY(QString script READ script NOTIFY changed)

public:
    explicit ProxySettings(QObject *parent = nullptr);
    ProxySettings(const QString &configFile, QObject *parent);

    // "proxy.example:8080" from KDE's "http://proxy.example 8080", and back.
    static QString fromKde(const QString &value);
    static QString toKde(const QString &value, const QString &scheme);
    // Whether it's a host and a port.
    Q_INVOKABLE static bool valid(const QString &address);

    QString mode() const { return m_mode; }
    QString http() const { return m_http; }
    QString socks() const { return m_socks; }
    QString except() const { return m_except; }
    QString script() const { return m_script; }

    // Turning it off keeps the addresses for the next time.
    Q_INVOKABLE void turnOff();
    Q_INVOKABLE void useManual(const QString &http, const QString &socks, const QString &except);
    Q_INVOKABLE void useAutomatic(const QString &script);
    // The last one used, back on. False when there's none.
    Q_INVOKABLE bool turnOn();

public Q_SLOTS:
    void refresh();

Q_SIGNALS:
    void changed();

private:
    void write(int type, const QMap<QString, QString> &values = {});
    QString m_config, m_mode = QStringLiteral("off"), m_http, m_socks, m_except, m_script;
};

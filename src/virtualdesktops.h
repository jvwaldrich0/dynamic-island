#pragma once

#include <QDBusServiceWatcher>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <qqmlintegration.h>

class QDBusMessage;

// KWin's virtual desktops, for the Virtual desktops addon. It follows KWin's signals and is the same
// on X11 and on Wayland.
class VirtualDesktops : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // [{ id, name }] in KWin's order.
    Q_PROPERTY(QVariantList desktops READ desktops NOTIFY desktopsChanged)
    // The id of the one on screen.
    Q_PROPERTY(QString current READ current NOTIFY currentChanged)

public:
    explicit VirtualDesktops(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QVariantList desktops() const { return m_desktops; }
    QString current() const { return m_current; }

    Q_INVOKABLE void activate(const QString &id);
    // Goes this many desktops on, or back when negative, and stops at the ends.
    Q_INVOKABLE void step(int by);

Q_SIGNALS:
    void enabledChanged();
    void desktopsChanged();
    void currentChanged();

private Q_SLOTS:
    void reload();
    void onCurrent(const QString &id);

private:
    void listen(bool on);
    void setDesktops(const QVariantList &desktops);

    bool m_enabled = false;
    // Answers to an older question are dropped.
    int m_request = 0;
    QVariantList m_desktops;
    QString m_current;
    QDBusServiceWatcher m_watcher;
};

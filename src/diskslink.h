#pragma once

#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

// The free space of the disks, told by Vitro Cleaner over D-Bus. It looks every few minutes and says when it changed: nothing is asked in between.
class DisksLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // [{path, name, size, used, free, level (0, 1 little space, 2 almost none), removable, readOnly}].
    Q_PROPERTY(QVariantList disks READ disks NOTIFY changed)
    // It tells when a disk fills up, so the island doesn't tell too.
    Q_PROPERTY(bool notices READ notices NOTIFY changed)

public:
    // app: the D-Bus name of the service, another one in tests.
    explicit DisksLink(QObject *parent = nullptr, const QString &app = QStringLiteral("io.github.jvwaldrich0.VitroCleaner"));

    QVariantList disks() const { return m_disks; }
    bool notices() const { return m_notices; }

    // What takes the room there, in the app's window. "cleanup" is its cleaning, and "" its start.
    Q_INVOKABLE void open(const QString &path);
    // Measures now.
    Q_INVOKABLE void look();

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void fetch();

private:
    bool appInstalled() const;
    void take(const QVariantList &disks, bool notices);
    void call(const QString &method, const QVariantList &arguments = {});

    QString m_app;
    QVariantList m_disks;
    bool m_notices = false;
};

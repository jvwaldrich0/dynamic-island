#include "virtualdesktops.h"

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QSignalSpy>
#include <QTest>

struct Desktop {
    int place = 0;
    QString id, name;
    bool operator==(const Desktop &other) const { return place == other.place && id == other.id && name == other.name; }
};
Q_DECLARE_METATYPE(Desktop)
QDBusArgument &operator<<(QDBusArgument &arg, const Desktop &d)
{
    arg.beginStructure();
    arg << d.place << d.id << d.name;
    arg.endStructure();
    return arg;
}
const QDBusArgument &operator>>(const QDBusArgument &arg, Desktop &d)
{
    arg.beginStructure();
    arg >> d.place >> d.id >> d.name;
    arg.endStructure();
    return arg;
}

class FakeKWin : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.KWin.VirtualDesktopManager")
    Q_PROPERTY(QList<Desktop> desktops MEMBER desktops)
    Q_PROPERTY(QString current READ current WRITE setCurrent)
public:
    explicit FakeKWin(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QList<Desktop> desktops{{1, QStringLiteral("b"), QStringLiteral("Mail")}, {0, QStringLiteral("a"), QStringLiteral("Work")}, {2, QStringLiteral("c"), QStringLiteral("Play")}};
    QString current() const { return m_current; }
    void setCurrent(const QString &id)
    {
        m_current = id;
        Q_EMIT currentChanged(id);
    }
Q_SIGNALS:
    void currentChanged(const QString &id);
    void desktopRemoved(const QString &id);
    void desktopCreated(const QString &id, const Desktop &desktop);
    void desktopDataChanged(const QString &id, const Desktop &desktop);

private:
    QString m_current = QStringLiteral("a");
};

class TestServices : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase()
    {
        qDBusRegisterMetaType<Desktop>();
        qDBusRegisterMetaType<QList<Desktop>>();
    }

    void desktops()
    {
        VirtualDesktops watched;
        // Without KWin there is nothing, and nothing breaks.
        watched.setEnabled(true);
        QTest::qWait(50);
        QVERIFY(watched.desktops().isEmpty());
        watched.step(1);

        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("kwin"));
        QObject object;
        auto *kwin = new FakeKWin(&object);
        QVERIFY(bus.registerObject(QStringLiteral("/VirtualDesktopManager"), &object));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.KWin")));
        const auto names = [&] {
            QStringList out;
            for (const QVariant &d : watched.desktops())
                out << d.toMap().value(QStringLiteral("name")).toString();
            return out.join(QLatin1Char(' '));
        };
        // It started after the island; in KWin's order, not the list's.
        QTRY_COMPARE(names(), QStringLiteral("Work Mail Play"));
        QCOMPARE(watched.current(), QStringLiteral("a"));

        watched.activate(QStringLiteral("c"));
        QTRY_COMPARE(watched.current(), QStringLiteral("c"));
        QCOMPARE(kwin->current(), QStringLiteral("c"));
        // The ends don't wrap.
        watched.step(1);
        QTest::qWait(50);
        QCOMPARE(kwin->current(), QStringLiteral("c"));
        watched.step(-1);
        QTRY_COMPARE(watched.current(), QStringLiteral("b"));

        kwin->desktops[0].name = QStringLiteral("Post");
        Q_EMIT kwin->desktopDataChanged(QStringLiteral("b"), kwin->desktops[0]);
        QTRY_COMPARE(names(), QStringLiteral("Work Post Play"));
        kwin->desktops.append({3, QStringLiteral("d"), QStringLiteral("New")});
        Q_EMIT kwin->desktopCreated(QStringLiteral("d"), kwin->desktops.last());
        QTRY_COMPARE(names(), QStringLiteral("Work Post Play New"));
        kwin->desktops.removeAt(1);
        Q_EMIT kwin->desktopRemoved(QStringLiteral("a"));
        QTRY_COMPARE(names(), QStringLiteral("Post Play New"));

        watched.setEnabled(false);
        QVERIFY(watched.desktops().isEmpty());
        Q_EMIT kwin->desktopRemoved(QStringLiteral("a"));
        QTest::qWait(50);
        QVERIFY(watched.desktops().isEmpty());
    }
};

QTEST_MAIN(TestServices)
#include "tst_services.moc"

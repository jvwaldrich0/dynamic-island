#include "vaultlink.h"

#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTest>

using namespace Qt::StringLiterals;

// Vitro KeePass, with two entries.
class FakeVault : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.jvwaldrich0.VitroKeepass")
public:
    bool open = true, allowed = true;
    int left = 0;
    QStringList log;
    QString slow; // the search that is answered only by answer()
    QDBusMessage late;
    static QString found(const QString &words)
    {
        QJsonArray out;
        for (const QString &title : {u"Bank"_s, u"Mail"_s})
            if (title.contains(words, Qt::CaseInsensitive))
                out << QJsonObject{{u"id"_s, title.toLower()}, {u"title"_s, title}, {u"username"_s, u"ana"_s}, {u"password"_s, true}};
        return QString::fromUtf8(QJsonDocument(out).toJson(QJsonDocument::Compact));
    }
    void answer() { QDBusConnection::sessionBus().send(late.createReply(found(slow))); }
public Q_SLOTS:
    QVariantMap State() { return {{u"open"_s, open}, {u"allowed"_s, allowed}, {u"name"_s, u"Home"_s}, {u"left"_s, left}, {u"seconds"_s, 15}}; }
    QString Search(const QString &words)
    {
        log << u"search:"_s + words;
        if (!slow.isEmpty() && words == slow) {
            setDelayedReply(true);
            late = message();
            return {};
        }
        return found(words);
    }
    bool Copy(const QString &id, const QString &what)
    {
        log << u"copy:"_s + id + u':' + what;
        return id == u"bank"_s;
    }
    void Lock() { log << u"lock"_s; }
    void Show(const QString &page) { log << u"show:"_s + page; }
Q_SIGNALS:
    void Changed();
    void Cleared();
};

class TestVault : public QObject
{
    Q_OBJECT
    FakeVault m_app;
    const QString m_name = u"io.github.jvwaldrich0.VitroKeepass"_s;
    void start() { QVERIFY(QDBusConnection::sessionBus().registerService(m_name)); }

private Q_SLOTS:
    void initTestCase() { QVERIFY(QDBusConnection::sessionBus().registerObject(u"/Vault"_s, &m_app, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals)); }
    void init()
    {
        m_app.open = m_app.allowed = true;
        m_app.left = 0;
        m_app.slow.clear();
        m_app.log.clear();
    }
    void cleanup() { QDBusConnection::sessionBus().unregisterService(m_name); }

    void comesAndGoesWithTheApp()
    {
        VaultLink none(QString(), nullptr), installed(u"/bin/true"_s, nullptr);
        QVERIFY(!none.available());
        QVERIFY(installed.available() && !installed.running());
        start();
        QTRY_VERIFY(none.available() && none.isOpen() && installed.running());
        QCOMPARE(none.name(), u"Home"_s);
        QTRY_COMPARE(none.entries().size(), 2);
        cleanup();
        QTRY_VERIFY(!none.available());
        QVERIFY(!none.isOpen() && none.entries().isEmpty() && none.name().isEmpty());
        QVERIFY(installed.available() && !installed.running());
    }

    void asksNothingWhenLockedOrNotAllowed()
    {
        start();
        VaultLink link(QString(), nullptr);
        QTRY_COMPARE(link.entries().size(), 2);
        m_app.open = false;
        Q_EMIT m_app.Changed();
        QTRY_VERIFY(!link.isOpen());
        QVERIFY(link.entries().isEmpty());
        m_app.log.clear();
        link.setQuery(u"bank"_s);
        m_app.open = true;
        m_app.allowed = false;
        Q_EMIT m_app.Changed();
        QTRY_VERIFY(link.isOpen());
        link.setQuery(u"mail"_s);
        QTest::qWait(50);
        QVERIFY(m_app.log.isEmpty() && link.entries().isEmpty() && !link.looking());
    }

    void anOldAnswerIsDropped()
    {
        start();
        VaultLink link(QString(), nullptr);
        QTRY_COMPARE(link.entries().size(), 2);
        m_app.slow = u"mail"_s;
        link.setQuery(u"mail"_s);
        QTRY_VERIFY(m_app.log.contains(u"search:mail"_s));
        QVERIFY(link.looking());
        link.setQuery(u"bank"_s);
        QTRY_VERIFY(!link.looking());
        QCOMPARE(link.entries().size(), 1);
        m_app.answer();
        QTest::qWait(50);
        QCOMPARE(link.entries().first().toMap().value(u"id"_s).toString(), u"bank"_s);
    }

    void copiesAndSaysWhenItIsCleared()
    {
        start();
        VaultLink link(QString(), nullptr);
        QTRY_VERIFY(link.isOpen());
        QSignalSpy copied(&link, &VaultLink::copied), cleared(&link, &VaultLink::cleared);
        link.copy(u"bank"_s, u"password"_s);
        QTRY_COMPARE(copied.size(), 1);
        QCOMPARE(copied.at(0), (QVariantList{u"password"_s, true}));
        link.copy(u"gone"_s, u"code"_s);
        QTRY_COMPARE(copied.size(), 2);
        QCOMPARE(copied.at(1), (QVariantList{u"code"_s, false}));
        m_app.left = 2;
        Q_EMIT m_app.Changed();
        QTRY_COMPARE(link.left(), 2);
        QTRY_COMPARE_WITH_TIMEOUT(link.left(), 1, 1500);
        Q_EMIT m_app.Cleared();
        QTRY_COMPARE(cleared.size(), 1);
        QCOMPARE(link.left(), 0);
    }

    void locksAndShows()
    {
        start();
        VaultLink link(QString(), nullptr);
        QTRY_VERIFY(link.isOpen());
        link.lock();
        link.show(u"island"_s);
        QTRY_VERIFY(m_app.log.contains(u"lock"_s) && m_app.log.contains(u"show:island"_s));
    }
};

QTEST_GUILESS_MAIN(TestVault)
#include "tst_vault.moc"

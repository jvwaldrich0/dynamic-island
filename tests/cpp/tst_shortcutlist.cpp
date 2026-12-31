#include "shortcutlist.h"

#include <KGlobalAccel>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QMutex>
#include <QSignalSpy>
#include <QTest>
#include <QThread>

using namespace Qt::StringLiterals;
using Keys = QList<QKeySequence>;

// As KGlobalShortcutInfo travels, which only the real service can make.
struct Info {
    QString unique, friendly, component, componentFriendly;
    Keys keys, defaults;
};
Q_DECLARE_METATYPE(Info)
QDBusArgument &operator<<(QDBusArgument &out, const Info &one)
{
    const auto numbers = [](const Keys &keys) {
        QList<int> list;
        for (const QKeySequence &key : keys)
            list << key[0].toCombined();
        return list;
    };
    out.beginStructure();
    out << one.unique << one.friendly << one.component << one.componentFriendly << u"default"_s << QString() << numbers(one.keys) << numbers(one.defaults);
    out.endStructure();
    return out;
}
const QDBusArgument &operator>>(const QDBusArgument &in, Info &) { return in; }

// Plasma's service, made up: in a thread of its own, since it's waited for.
class Service : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.KGlobalAccel")

public:
    QMutex mutex;
    QList<Info> all;
    // What was asked for, in order.
    QStringList written;
    // This one doesn't take keys.
    QString stubborn;

    Info *find(const QStringList &action)
    {
        for (Info &one : all)
            if (one.component == action.value(0) && one.unique == action.value(1))
                return &one;
        return nullptr;
    }

public Q_SLOTS:
    Q_SCRIPTABLE QList<QDBusObjectPath> allComponents()
    {
        return {QDBusObjectPath(u"/component/kwin"_s), QDBusObjectPath(u"/component/files"_s)};
    }
    Q_SCRIPTABLE QList<QKeySequence> shortcutKeys(const QStringList &action)
    {
        const QMutexLocker lock(&mutex);
        const Info *one = find(action);
        return one ? one->keys : Keys();
    }
    Q_SCRIPTABLE void setForeignShortcutKeys(const QStringList &action, const QList<QKeySequence> &keys)
    {
        const QMutexLocker lock(&mutex);
        written << action.value(1) + u'=' + QKeySequence::listToString(keys);
        if (Info *one = find(action); one && one->unique != stubborn)
            one->keys = keys;
    }
    Q_SCRIPTABLE QList<Info> globalShortcutsByKey(const QKeySequence &key, KGlobalAccel::MatchType)
    {
        const QMutexLocker lock(&mutex);
        QList<Info> out;
        for (const Info &one : std::as_const(all))
            if (one.keys.contains(key))
                out << one;
        return out;
    }
};
class Part : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kglobalaccel.Component")

public:
    Service *service;
    QString component;

public Q_SLOTS:
    Q_SCRIPTABLE QList<Info> allShortcutInfos()
    {
        const QMutexLocker lock(&service->mutex);
        QList<Info> out;
        for (const Info &one : std::as_const(service->all))
            if (one.component == component)
                out << one;
        return out;
    }
};

class TestShortcutList : public QObject
{
    Q_OBJECT

    QThread m_thread;
    Service m_service;
    Part m_kwin, m_files;
    QString m_name;

    static QKeySequence k(const char *text) { return QKeySequence::fromString(QLatin1StringView(text), QKeySequence::PortableText); }
    static QString id(const char *app, const char *action) { return QLatin1StringView(app) + u'\n' + QLatin1StringView(action); }
    QString keys(const char *app, const char *action)
    {
        const QMutexLocker lock(&m_service.mutex);
        Keys all = m_service.find({QLatin1StringView(app), QLatin1StringView(action)})->keys;
        QStringList out;
        for (const QKeySequence &one : all)
            out << one.toString();
        out.sort();
        return out.join(u' ');
    }
    static void loaded(ShortcutList &list)
    {
        QSignalSpy spy(&list, &ShortcutList::rowsChanged);
        list.load();
        QVERIFY(spy.wait(3000));
        QCOMPARE(list.state(), u"ready"_s);
    }
    // Before anything is written: this bus is the test's own, and so is who answers on it.
    void onlyHere()
    {
        const auto bus = QDBusConnection::sessionBus();
        QVERIFY(!qgetenv("DBUS_SESSION_BUS_ADDRESS").contains("/run/user/"));
        QCOMPARE(bus.interface()->serviceOwner(u"org.kde.kglobalaccel"_s).value(), m_name);
        QVERIFY(!bus.interface()->isServiceRegistered(u"org.kde.KWin"_s));
    }

private Q_SLOTS:
    void initTestCase()
    {
        qDBusRegisterMetaType<QKeySequence>();
        qDBusRegisterMetaType<Keys>();
        qDBusRegisterMetaType<Info>();
        qDBusRegisterMetaType<QList<Info>>();
        qDBusRegisterMetaType<KGlobalAccel::MatchType>();
        if (qgetenv("DBUS_SESSION_BUS_ADDRESS").contains("/run/user/"))
            QFAIL("This is somebody's own session: run it with dbus-run-session");
        QVERIFY(!QDBusConnection::sessionBus().interface()->isServiceRegistered(u"org.kde.kglobalaccel"_s));
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, u"made-up"_s);
        m_kwin.service = m_files.service = &m_service;
        m_kwin.component = u"kwin"_s;
        m_files.component = u"files.desktop"_s;
        for (QObject *one : {static_cast<QObject *>(&m_service), static_cast<QObject *>(&m_kwin), static_cast<QObject *>(&m_files)})
            one->moveToThread(&m_thread);
        m_thread.start();
        QVERIFY(bus.registerObject(u"/kglobalaccel"_s, &m_service, QDBusConnection::ExportScriptableSlots));
        QVERIFY(bus.registerObject(u"/component/kwin"_s, &m_kwin, QDBusConnection::ExportScriptableSlots));
        QVERIFY(bus.registerObject(u"/component/files"_s, &m_files, QDBusConnection::ExportScriptableSlots));
        QVERIFY(bus.registerService(u"org.kde.kglobalaccel"_s));
        m_name = bus.baseService();
    }
    void cleanupTestCase()
    {
        m_thread.quit();
        m_thread.wait();
    }
    void init()
    {
        const QMutexLocker lock(&m_service.mutex);
        m_service.written.clear();
        m_service.stubborn.clear();
        m_service.all = {{u"Overview"_s, u"Show the overview"_s, u"kwin"_s, u"KWin"_s, {k("Meta+W"), k("Meta+O")}, {k("Meta+W")}},
                         {u"Close"_s, u"Close the window"_s, u"kwin"_s, u"KWin"_s, {k("Alt+F4")}, {k("Alt+F4")}},
                         {u"Nothing"_s, u"B shortcut"_s, u"kwin"_s, u"KWin"_s, {}, {}},
                         {u"Two"_s, u"A shortcut"_s, u"kwin"_s, u"KWin"_s, {QKeySequence()}, {}},
                         {u"_launch"_s, u"Files"_s, u"files.desktop"_s, u"Files"_s, {k("Meta+E")}, {k("Meta+E")}}};
    }

    void allOfThem()
    {
        ShortcutList list;
        QCOMPARE(list.state(), u"loading"_s);
        loaded(list);
        QStringList names;
        for (const QVariant &one : list.rows())
            names << one.toMap().value(u"name"_s).toString();
        QCOMPARE(names, QStringList({u"Files"_s, u"A shortcut"_s, u"B shortcut"_s, u"Close the window"_s, u"Show the overview"_s}));
        const QVariantMap overview = list.rows().last().toMap();
        QCOMPARE(overview.value(u"keys"_s).toStringList(), QStringList({u"Meta+O"_s, u"Meta+W"_s}));
        QCOMPARE(overview.value(u"defaults"_s).toString(), k("Meta+W").toString(QKeySequence::NativeText));
        QCOMPARE(overview.value(u"app"_s).toString(), u"KWin"_s);
        QVERIFY(overview.value(u"changed"_s).toBool());
        // An empty one is none.
        QVERIFY(list.rows().at(1).toMap().value(u"keys"_s).toStringList().isEmpty());
        QVERIFY(!list.rows().at(1).toMap().value(u"changed"_s).toBool());
        QVERIFY(m_service.written.isEmpty());
    }

    void changing()
    {
        onlyHere();
        ShortcutList list;
        loaded(list);
        // In the place of one, added, taken away, and back.
        list.take(id("kwin", "Overview"), 0, k("Meta+J"));
        QVERIFY(list.question().isEmpty() && list.problem().isEmpty());
        QCOMPARE(keys("kwin", "Overview"), u"Meta+J Meta+W"_s);
        QVERIFY(list.changeText().contains(u"Show the overview"_s));
        loaded(list);
        list.take(id("kwin", "Nothing"), -1, k("Print"));
        QCOMPARE(keys("kwin", "Nothing"), u"Print"_s);
        list.undo();
        QCOMPARE(keys("kwin", "Nothing"), QString());
        QCOMPARE(keys("kwin", "Overview"), u"Meta+J Meta+W"_s); // only the last one
        QVERIFY(list.changeText().isEmpty());
        list.undo();
        QCOMPARE(keys("kwin", "Overview"), u"Meta+J Meta+W"_s);
        loaded(list);
        list.reset(id("kwin", "Overview"));
        QCOMPARE(keys("kwin", "Overview"), u"Meta+W"_s);
        loaded(list);
        list.removeKeys(id("kwin", "Overview"), 0);
        QCOMPARE(keys("kwin", "Overview"), QString());
        list.undo();
        QCOMPARE(keys("kwin", "Overview"), u"Meta+W"_s);
        // Its own keys once more change nothing.
        loaded(list);
        m_service.written.clear();
        list.take(id("kwin", "Overview"), 0, k("Meta+W"));
        QVERIFY(list.problem().isEmpty());
        list.take(id("kwin", "Overview"), -1, k("Meta+W"));
        QVERIFY(list.problem().contains(u"already"_s));
        list.take(u"gone"_s, -1, k("Meta+W"));
        QVERIFY(m_service.written.isEmpty());
    }

    void anothersKeys()
    {
        onlyHere();
        ShortcutList list;
        loaded(list);
        QSignalSpy asked(&list, &ShortcutList::questionChanged);
        list.take(id("kwin", "Nothing"), -1, k("Meta+W"));
        QCOMPARE(asked.count(), 1);
        const QString text = list.question().value(u"text"_s).toString();
        QVERIFY2(text.contains(u"“Show the overview” in KWin"_s) && text.contains(u"It keeps"_s), qPrintable(text));
        QVERIFY(m_service.written.isEmpty());
        list.answer(false);
        QVERIFY(list.question().isEmpty() && m_service.written.isEmpty() && list.changeText().isEmpty());
        list.answer(true); // nothing is being asked
        QVERIFY(m_service.written.isEmpty());

        list.take(id("kwin", "Nothing"), -1, k("Meta+E"));
        QVERIFY(list.question().value(u"text"_s).toString().contains(u"left without keys"_s));
        list.answer(true);
        QCOMPARE(keys("kwin", "Nothing"), u"Meta+E"_s);
        QCOMPARE(keys("files.desktop", "_launch"), QString());
        // Let go of before they're given, so nobody shares them.
        QCOMPARE(m_service.written, QStringList({u"_launch="_s, u"Nothing=Meta+E"_s}));
        list.undo();
        QCOMPARE(keys("kwin", "Nothing"), QString());
        QCOMPARE(keys("files.desktop", "_launch"), u"Meta+E"_s);

        // Back to keys that another has by now.
        {
            const QMutexLocker lock(&m_service.mutex);
            m_service.find({u"kwin"_s, u"Close"_s})->keys = {k("Meta+E")};
            m_service.find({u"files.desktop"_s, u"_launch"_s})->keys = {};
        }
        loaded(list);
        m_service.written.clear();
        list.reset(id("files.desktop", "_launch"));
        QVERIFY(!list.question().isEmpty() && m_service.written.isEmpty());
        // Between the question and the yes, a third one took them: asked again.
        {
            const QMutexLocker lock(&m_service.mutex);
            m_service.find({u"kwin"_s, u"Close"_s})->keys = {};
            m_service.find({u"kwin"_s, u"Two"_s})->keys = {k("Meta+E")};
        }
        list.answer(true);
        QVERIFY(list.question().value(u"text"_s).toString().contains(u"A shortcut"_s));
        QVERIFY(m_service.written.isEmpty());
        list.answer(false);
    }

    void otherKeysThanShown()
    {
        onlyHere();
        ShortcutList list;
        loaded(list);
        {
            const QMutexLocker lock(&m_service.mutex);
            m_service.find({u"kwin"_s, u"Overview"_s})->keys = {QKeySequence(QKeyCombination(Qt::META, Qt::Key_W), QKeyCombination(Qt::Key_X))};
        }
        for (int i = 0; i < 2; ++i) {
            list.take(id("kwin", "Overview"), -1, k("Meta+J"));
            QVERIFY(list.problem().contains(u"other keys"_s) && m_service.written.isEmpty());
            loaded(list);
        }
    }

    void keysOfEveryApp()
    {
        onlyHere();
        ShortcutList list;
        loaded(list);
        list.take(id("kwin", "Nothing"), -1, k("Ctrl+C"));
        QVERIFY(list.question().value(u"text"_s).toString().contains(u"copies in most apps"_s));
        QVERIFY(m_service.written.isEmpty());
        list.answer(true);
        QCOMPARE(keys("kwin", "Nothing"), u"Ctrl+C"_s);
    }

    void whenItIsntTaken()
    {
        onlyHere();
        ShortcutList list;
        loaded(list);
        m_service.stubborn = u"Nothing"_s;
        list.take(id("kwin", "Nothing"), -1, k("Meta+E"));
        list.answer(true);
        QVERIFY(list.problem().contains(u"nothing was changed"_s));
        QCOMPARE(keys("files.desktop", "_launch"), u"Meta+E"_s);
        QVERIFY(list.changeText().isEmpty());
    }

    void refused()
    {
        for (const char *no : {"A", "Shift+A", "1", "Space", "Tab", "Shift+Tab", "Return", "Esc", "Backspace", "Del", "Left", "Shift+Home", "PgDown", "Ctrl+Alt+F3"})
            QVERIFY2(!ShortcutList::refusal(k(no)).isEmpty(), no);
        for (const char *yes : {"Meta+A", "Ctrl+Alt+Del", "F1", "Shift+F5", "Print", "Shift+Print", "Volume Up", "Media Play", "Pause", "Meta+Tab", "Alt+Space", "Ctrl+Shift+Esc", "Meta+Left", "Ctrl+F3", "Meta+Ctrl+Alt+F3"})
            QVERIFY2(ShortcutList::refusal(k(yes)).isEmpty(), yes);
        QVERIFY(ShortcutList::refusal(QKeySequence(Qt::Key_Meta)).isEmpty());
        QVERIFY(!ShortcutList::refusal(QKeySequence(Qt::Key_Control)).isEmpty());
        QVERIFY(!ShortcutList::refusal(QKeySequence(Qt::META | Qt::Key_Shift)).isEmpty());
        QVERIFY(!ShortcutList::refusal(QKeySequence()).isEmpty());
        QVERIFY(!ShortcutList::refusal(QKeySequence(Qt::CTRL | Qt::Key_X, Qt::CTRL | Qt::Key_S)).isEmpty());
        QVERIFY(ShortcutList::commonUse(k("Meta+C")).isEmpty() && !ShortcutList::commonUse(k("Ctrl+V")).isEmpty());
        // And from the keyboard too, nothing goes on to be written.
        ShortcutList list;
        loaded(list);
        list.take(id("kwin", "Nothing"), -1, k("A"));
        QVERIFY(!list.problem().isEmpty() && m_service.written.isEmpty());
    }
};

QTEST_MAIN(TestShortcutList)
#include "tst_shortcutlist.moc"

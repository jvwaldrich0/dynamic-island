#include "bluetoothwatcher.h"
#include "camerawatcher.h"
#include "capslockwatcher.h"
#include "converter.h"
#include "edgewatcher.h"
#include "fullscreenwatcher.h"
#include "imageopener.h"
#include "inputregion.h"
#include "x11window.h"
#include <QDBusConnection>
#include "jobwatcher.h"
#include "notificationwatcher.h"
#include "plasmasettings.h"
#include "updateswatcher.h"

#include <QDir>
#include <QSignalSpy>
#include <dbus/dbus.h>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

namespace
{
DBusMessage *jobUpdate()
{
    DBusMessage *m = dbus_message_new_method_call(nullptr, "/org/kde/notificationmanager/jobs/JobView_3", "org.kde.JobViewV3", "update");
    dbus_message_set_sender(m, ":1.131");
    DBusMessageIter it, dict;
    dbus_message_iter_init_append(m, &it);
    dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "{sv}", &dict);
    auto add = [&](const char *key, int type, const char *sig, const void *value) {
        DBusMessageIter entry, variant;
        dbus_message_iter_open_container(&dict, DBUS_TYPE_DICT_ENTRY, nullptr, &entry);
        dbus_message_iter_append_basic(&entry, DBUS_TYPE_STRING, &key);
        dbus_message_iter_open_container(&entry, DBUS_TYPE_VARIANT, sig, &variant);
        dbus_message_iter_append_basic(&variant, type, value);
        dbus_message_iter_close_container(&entry, &variant);
        dbus_message_iter_close_container(&dict, &entry);
    };
    const char *title = "Copying";
    const char *dest = "/home/ana/Downloads/big.bin";
    const dbus_uint32_t percent = 64;
    const dbus_uint64_t total = 2147483648ULL;
    add("title", DBUS_TYPE_STRING, "s", &title);
    add("percent", DBUS_TYPE_UINT32, "u", &percent);
    add("totalBytes", DBUS_TYPE_UINT64, "t", &total);
    add("descriptionValue2", DBUS_TYPE_STRING, "s", &dest);
    dbus_message_iter_close_container(&it, &dict);
    return m;
}

DBusMessage *ownerChanged(const char *name, const char *newOwner)
{
    DBusMessage *m = dbus_message_new_signal("/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged");
    dbus_message_set_sender(m, "org.freedesktop.DBus");
    dbus_message_append_args(m, DBUS_TYPE_STRING, &name, DBUS_TYPE_STRING, &name, DBUS_TYPE_STRING, &newOwner, DBUS_TYPE_INVALID);
    return m;
}
}

class WaldrichJob : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "lu.waldrich.Job")
public:
    int asked = 0;
public Q_SLOTS:
    Q_SCRIPTABLE void Cancel() { ++asked; }
};

class TestWatchers : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testNotificationDescribe()
    {
        const QVariantMap n = NotificationWatcher::describe(QStringLiteral("Discord"), QString(), QStringLiteral(" Rizky "),
                                                            QStringLiteral("jadi <b>besok</b>\njam 10"), {{QStringLiteral("desktop-entry"), QStringLiteral("discord")}});
        QCOMPARE(n.value(QStringLiteral("title")).toString(), QStringLiteral("Rizky"));
        QCOMPARE(n.value(QStringLiteral("body")).toString(), QStringLiteral("jadi besok jam 10"));
        QCOMPARE(n.value(QStringLiteral("icon")).toString(), QStringLiteral("discord"));
        QCOMPARE(n.value(QStringLiteral("desktopEntry")).toString(), QStringLiteral("discord"));

        const QVariantMap path = NotificationWatcher::describe(QStringLiteral("x"), QStringLiteral("/tmp/a.png"), QStringLiteral("t"), QString(), {});
        QCOMPARE(path.value(QStringLiteral("icon")).toString(), QStringLiteral("file:///tmp/a.png"));
        QVERIFY(NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral(" "), QString(), {}).isEmpty());
    }

    void testNotificationImage()
    {
        QTemporaryDir dir;
        const auto make = [&](const QString &name) {
            QFile file(dir.filePath(name));
            [&] { QVERIFY(file.open(QIODevice::WriteOnly)); }();
            return file.fileName();
        };
        const auto image = [](const QStringList &urls) {
            return NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral("t"), QString(), {{QStringLiteral("x-kde-urls"), urls}}).value(QStringLiteral("image")).toString();
        };
        const QString shot = QUrl::fromLocalFile(make(QStringLiteral("a shot #1 100%.png"))).toString(QUrl::FullyEncoded);
        QCOMPARE(image({shot}), shot);
        QCOMPARE(ImageOpener::image(dir.filePath(QStringLiteral("a shot #1 100%.png"))), shot);
        QCOMPARE(image({shot, shot}), QString()); // which one?
        QCOMPARE(image({}), QString());
        QCOMPARE(image({QUrl::fromLocalFile(make(QStringLiteral("run.desktop"))).toString()}), QString());
        QCOMPARE(image({QUrl::fromLocalFile(make(QStringLiteral("page.html"))).toString()}), QString());
        QCOMPARE(image({QStringLiteral("file:///nowhere/a.png")}), QString());
        QCOMPARE(image({QStringLiteral("https://example.org/a.png")}), QString());
        QCOMPARE(image({QStringLiteral("file://server/share/a.png")}), QString());
        QVERIFY(QDir(dir.path()).mkdir(QStringLiteral("folder.png")));
        QCOMPARE(image({QUrl::fromLocalFile(dir.filePath(QStringLiteral("folder.png"))).toString()}), QString());
        QVERIFY(!ImageOpener::open(dir.filePath(QStringLiteral("page.html"))));
    }

    void testConverter()
    {
        QTemporaryDir dir;
        const QByteArray path = qgetenv("PATH"), data = qgetenv("XDG_DATA_DIRS");
        const auto restore = qScopeGuard([&] { qputenv("PATH", path); data.isNull() ? qunsetenv("XDG_DATA_DIRS") : qputenv("XDG_DATA_DIRS", data); });
        const auto make = [&](const QString &name, const QByteArray &text = "x") {
            QFile file(dir.filePath(name));
            [&] { QVERIFY(QDir().mkpath(QFileInfo(file).path()) && file.open(QIODevice::WriteOnly)); }();
            file.write(text);
            return file.fileName();
        };
        const QString image = make(QStringLiteral("a b #1.png")), text = make(QStringLiteral("a.md")), script = make(QStringLiteral("a.sh"));
        const auto url = [](const QString &file) { return QUrl::fromLocalFile(file).toString(QUrl::FullyEncoded); };
        const QStringList all{url(image), url(text), url(script), url(dir.path()), url(dir.filePath(QStringLiteral("gone.png"))), QStringLiteral("https://example.org/a.png"), QStringLiteral("file://server/a.png")};
        qputenv("XDG_DATA_DIRS", QFile::encodeName(dir.filePath(QStringLiteral("share"))) + ':' + (data.isEmpty() ? QByteArray("/usr/local/share:/usr/share") : data));
        qputenv("PATH", QFile::encodeName(dir.filePath(QStringLiteral("bin"))));
        make(QStringLiteral("share/kio/servicemenus/waldrich-convert.desktop"), "[Desktop Entry]\nMimeType=image/jpeg;image/png;\n");
        const QString app = make(QStringLiteral("bin/waldrich-convert"), "#!/bin/sh\nprintf '%s\\n' \"$@\" > \"${0%/*}/../asked~\"; /bin/mv \"${0%/*}/../asked~\" \"${0%/*}/../asked\"\n");
        if (!QFile::exists(QDir::homePath() + QStringLiteral("/.local/bin/waldrich-convert"))) { // not a program yet
            QCOMPARE(Converter::convertible(all), QStringList());
            QVERIFY(!Converter::open(all));
        }
        QVERIFY(QFile::setPermissions(app, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        QCOMPARE(Converter::convertible(all), QStringList{image});
        QVERIFY(!Converter::open({url(script)}));
        make(QStringLiteral("share/kio/servicemenus/waldrich-convert-documents.desktop"), "[Desktop Entry]\nMimeType=text/markdown\n");
        QCOMPARE(Converter::convertible(all), (QStringList{image, text}));
        QVERIFY(Converter::open(all));
        QFile asked(dir.filePath(QStringLiteral("asked")));
        QTRY_VERIFY(asked.exists());
        QVERIFY(asked.open(QIODevice::ReadOnly));
        QCOMPARE(QString::fromUtf8(asked.readAll()), image + QLatin1Char('\n') + text + QLatin1Char('\n'));
    }

    // A Notify call as Telegram would send it, with the given actions list.
    static DBusMessage *notifyWithActions(const QStringList &actionList)
    {
        DBusMessage *m = dbus_message_new_method_call("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify");
        dbus_message_set_sender(m, ":1.42");
        dbus_message_set_serial(m, 17);
        const char *app = "Telegram", *icon = "", *summary = "Rina", *body = "hi";
        const dbus_uint32_t replaces = 0;
        const dbus_int32_t timeout = -1;
        DBusMessageIter it, actions, hints;
        dbus_message_iter_init_append(m, &it);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &app);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_UINT32, &replaces);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &icon);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &summary);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &body);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "s", &actions);
        QList<QByteArray> keep;
        for (const QString &a : actionList) {
            keep << a.toUtf8();
            const char *s = keep.last().constData();
            dbus_message_iter_append_basic(&actions, DBUS_TYPE_STRING, &s);
        }
        dbus_message_iter_close_container(&it, &actions);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "{sv}", &hints);
        dbus_message_iter_close_container(&it, &hints);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_INT32, &timeout);
        return m;
    }

    void notificationButtons()
    {
        const QVariantList b = NotificationWatcher::buttons({QStringLiteral("default"), QStringLiteral("Open"), QStringLiteral("mark"), QStringLiteral("Mark as read"),
                                                             QStringLiteral("inline-reply"), QStringLiteral("Reply"), QStringLiteral("x"), QStringLiteral(" "),
                                                             QStringLiteral("a"), QStringLiteral("A"), QStringLiteral("b"), QStringLiteral("B"), QStringLiteral("c"), QStringLiteral("C")});
        QCOMPARE(b.size(), 3);
        QCOMPARE(b.at(0).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("mark"));
        QCOMPARE(b.at(0).toMap().value(QStringLiteral("label")).toString(), QStringLiteral("Mark as read"));
        QCOMPARE(b.at(1).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("a"));
        QCOMPARE(b.at(2).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("b"));
        QVERIFY(NotificationWatcher::buttons({}).isEmpty());
        QVERIFY(NotificationWatcher::buttons({QStringLiteral("odd")}).isEmpty());
    }

    void notificationWithActionsWaitsForId()
    {
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        DBusMessage *call = notifyWithActions({QStringLiteral("default"), QStringLiteral("Open"), QStringLiteral("mark"), QStringLiteral("Mark as read")});
        watcher.handle(call);
        QCOMPARE(notified.count(), 0);

        DBusMessage *reply = dbus_message_new_method_return(call);
        const dbus_uint32_t id = 99;
        dbus_message_append_args(reply, DBUS_TYPE_UINT32, &id, DBUS_TYPE_INVALID);
        watcher.handle(reply);
        QCOMPARE(notified.count(), 1);
        const QVariantMap n = notified.first().first().toMap();
        QCOMPARE(n.value(QStringLiteral("serverId")).toUInt(), 99u);
        QCOMPARE(n.value(QStringLiteral("hasDefault")).toBool(), true);
        QCOMPARE(n.value(QStringLiteral("buttons")).toList().size(), 1);
        QCOMPARE(n.value(QStringLiteral("title")).toString(), QStringLiteral("Rina"));
        // The fallback timer must not send it a second time.
        QTest::qWait(400);
        QCOMPARE(notified.count(), 1);
        dbus_message_unref(reply);
        dbus_message_unref(call);
    }

    void notificationWithActionsShowsWithoutReply()
    {
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        DBusMessage *call = notifyWithActions({QStringLiteral("mark"), QStringLiteral("Mark as read")});
        watcher.handle(call);
        QCOMPARE(notified.count(), 0);
        QTRY_COMPARE_WITH_TIMEOUT(notified.count(), 1, 1000);
        const QVariantMap n = notified.first().first().toMap();
        QVERIFY(!n.contains(QStringLiteral("serverId")));
        QVERIFY(!n.contains(QStringLiteral("buttons")));
        dbus_message_unref(call);
    }

    void notificationWithoutActionsIsImmediate()
    {
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        DBusMessage *call = notifyWithActions({});
        watcher.handle(call);
        QCOMPARE(notified.count(), 1);
        // An unrelated reply is ignored.
        DBusMessage *reply = dbus_message_new_method_return(call);
        watcher.handle(reply);
        QCOMPARE(notified.count(), 1);
        dbus_message_unref(reply);
        dbus_message_unref(call);
    }

    void testNotifyReplaces()
    {
        DBusMessage *m = dbus_message_new_method_call(nullptr, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify");
        const char *app = "Telegram", *icon = "", *summary = "Rina", *body = "hi";
        const dbus_uint32_t replaces = 7;
        const dbus_int32_t timeout = -1;
        DBusMessageIter it, actions, hints;
        dbus_message_iter_init_append(m, &it);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &app);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_UINT32, &replaces);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &icon);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &summary);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &body);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "s", &actions);
        dbus_message_iter_close_container(&it, &actions);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "{sv}", &hints);
        {
            DBusMessageIter entry, variant;
            const char *key = "urgency";
            const unsigned char critical = 2;
            dbus_message_iter_open_container(&hints, DBUS_TYPE_DICT_ENTRY, nullptr, &entry);
            dbus_message_iter_append_basic(&entry, DBUS_TYPE_STRING, &key);
            dbus_message_iter_open_container(&entry, DBUS_TYPE_VARIANT, "y", &variant);
            dbus_message_iter_append_basic(&variant, DBUS_TYPE_BYTE, &critical);
            dbus_message_iter_close_container(&entry, &variant);
            dbus_message_iter_close_container(&hints, &entry);
        }
        dbus_message_iter_close_container(&it, &hints);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_INT32, &timeout);

        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        watcher.handle(m);
        QCOMPARE(notified.count(), 1);
        QCOMPARE(notified.first().first().toMap().value(QStringLiteral("replaces")).toInt(), 7);
        QCOMPARE(notified.first().first().toMap().value(QStringLiteral("urgency")).toInt(), 2);
        dbus_message_unref(m);
    }

    void fullScreenWatcher()
    {
        FullScreenWatcher w;
        w.setScreenName(QStringLiteral("eDP-1"));
        QSignalSpy switched(&w, &FullScreenWatcher::switched);
        w.reportActivated(QStringLiteral("steam_app_1"));
        w.reportCovered(QStringLiteral("[\"eDP-1\"]"));
        QVERIFY(w.active());
        QCOMPARE(switched.count(), 1);
        // No window, or the island itself, is no switch.
        w.reportActivated(QString());
        w.reportActivated(QStringLiteral("waldrich-island"));
        QCOMPARE(switched.count(), 1);
        // An app is used on another screen while the game stays in front here.
        w.reportActivated(QStringLiteral("kate"));
        QVERIFY(w.active());
        QCOMPARE(switched.count(), 2);
        w.reportCovered(QStringLiteral("[\"HDMI-A-1\"]"));
        QVERIFY(!w.active());
        w.reportCovered(QStringLiteral("[\"HDMI-A-1\",\"eDP-1\"]"));
        QVERIFY(w.active());
        w.reportCovered(QStringLiteral("[]"));
        QVERIFY(!w.active());
    }

    void filledTop()
    {
        FullScreenWatcher w;
        w.setScreenName(QStringLiteral("eDP-1"));
        QSignalSpy changed(&w, &FullScreenWatcher::filledChanged);
        w.reportFilled(QStringLiteral("[\"HDMI-A-1\"]"));
        QVERIFY(!w.filled());
        w.reportFilled(QStringLiteral("[\"HDMI-A-1\",\"eDP-1\"]"));
        QVERIFY(w.filled());
        // The island moves to a screen with nothing maximized, and back.
        w.setScreenName(QStringLiteral("DP-2"));
        QVERIFY(!w.filled());
        w.setScreenName(QStringLiteral("eDP-1"));
        QVERIFY(w.filled());
        w.reportFilled(QStringLiteral("[]"));
        QVERIFY(!w.filled());
        QCOMPARE(changed.count(), 4);
        QVERIFY(!w.active());
    }

    void primaryScreen()
    {
        FullScreenWatcher w;
        QSignalSpy changed(&w, &FullScreenWatcher::primaryChanged);
        w.reportPrimary(QStringLiteral("eDP-1"));
        w.reportPrimary(QStringLiteral("eDP-1"));
        QCOMPARE(changed.count(), 1);
        // Every screen is off: the island goes back to where it was.
        w.reportPrimary(QString());
        QCOMPARE(w.primary(), QStringLiteral("eDP-1"));
        w.reportPrimary(QStringLiteral("HDMI-A-1"));
        QCOMPARE(w.primary(), QStringLiteral("HDMI-A-1"));
        QCOMPARE(changed.count(), 2);
    }

    void x11RoomForTheTopBar()
    {
        const QRect screen(0, 0, 1920, 1080);
        QCOMPARE(X11Window::strut(screen, {}, 50), 50);
        QCOMPARE(X11Window::strut(screen, {}, 0), 0);
        // Beside a taller one: counted from the top of them all.
        QCOMPARE(X11Window::strut(QRect(2560, 200, 1920, 1080), {QRect(0, 0, 2560, 1440)}, 50), 250);
        // Below another, it would take all of that one.
        QCOMPARE(X11Window::strut(QRect(0, 1440, 1920, 1080), {QRect(0, 0, 2560, 1440)}, 50), 0);
    }

    void sidebarStaysClearOfStruts()
    {
        const QRect screen(1920, 0, 1920, 1080), desktop(0, 0, 3840, 1080);
        const auto strut = [](int left, int right, int top, int bottom, int from, int to) { return QList<int>{left, right, top, bottom, from, to, from, to, from, to, from, to}; };
        QCOMPARE(X11Window::freeOf(screen, desktop, {}), screen);
        // The island's strip, a dock below and one at the right.
        QCOMPARE(X11Window::freeOf(screen, desktop, {strut(0, 0, 32, 0, 1920, 3839), strut(0, 0, 0, 60, 1920, 3839), strut(0, 70, 0, 0, 0, 1079)}), QRect(1920, 32, 1850, 988));
        // Those of the other screen, and one that would leave nothing here.
        QCOMPARE(X11Window::freeOf(screen, desktop, {strut(0, 0, 0, 60, 0, 1919), strut(60, 0, 0, 0, 0, 1079)}), screen);
        QCOMPARE(X11Window::freeOf(screen, desktop, {strut(0, 1990, 0, 0, 0, 1079)}), screen);
    }

    void outlineAtTheSide()
    {
        const QRectF box(100, 50, 300, 600);
        for (const QString &side : {QStringLiteral("left"), QStringLiteral("right")}) {
            const bool left = side == QLatin1String("left");
            const QRegion r = InputRegion::islandRegion(box, 20, 0, 8, side);
            // Straight along the edge, round at the other side, and the curves above and below it.
            const int edge = left ? 101 : 398, inner = left ? 398 : 101;
            QVERIFY(r.contains(QPoint(edge, 51)) && r.contains(QPoint(edge, 648)));
            QVERIFY(!r.contains(QPoint(inner, 51)) && !r.contains(QPoint(inner, 648)));
            QVERIFY(r.contains(QPoint(inner, 350)));
            QVERIFY(r.contains(QPoint(left ? 100 : 399, 45)) && !r.contains(QPoint(inner, 45)));
            QCOMPARE(r.boundingRect().width(), 300);
        }
    }

    void whatIsKeptFreeAtTheTop()
    {
        FullScreenWatcher watcher;
        watcher.setScreenName(QStringLiteral("DP-1"));
        QCOMPARE(watcher.freeTop(), -1);
        QSignalSpy changed(&watcher, &FullScreenWatcher::freeTopChanged);
        watcher.reportTops(QStringLiteral("{\"DP-1\":120,\"DP-2\":0}"));
        QCOMPARE(watcher.freeTop(), 120);
        watcher.setScreenName(QStringLiteral("DP-2"));
        QCOMPARE(watcher.freeTop(), 0);
        QCOMPARE(changed.count(), 2);
    }

    void pushedEdges()
    {
        EdgeWatcher edges;
        QSignalSpy pushed(&edges, &EdgeWatcher::pushed);
        edges.setProperty("origin", QPoint(1920, 0));
        edges.push(QStringLiteral("right"), 1920, 0);
        QCOMPARE(pushed.count(), 0);
        edges.setSides({QStringLiteral("right")});
        QCOMPARE(edges.wanted(), QStringLiteral("[\"right\"]"));
        edges.push(QStringLiteral("right"), 1920, 0);
        // Another edge, and another screen.
        edges.push(QStringLiteral("left"), 1920, 0);
        edges.push(QStringLiteral("right"), 0, 0);
        QCOMPARE(pushed.count(), 1);
        edges.setSides({});
    }

    void emptyInputRegionStaysSmall()
    {
        // An empty mask means "no mask" on Wayland: the whole window would take clicks.
        QCOMPARE(InputRegion::maskRect(QRectF(380, 0, 120, 0)), QRect(380, 0, 1, 1));
        QCOMPARE(InputRegion::maskRect(QRectF(300, 0, 300.4, 32)), QRect(300, 0, 301, 32));
    }

    void x11WindowSitsAtTheTopCentre()
    {
        QCOMPARE(X11Window::topCentre(QRect(0, 0, 1920, 1080), 900), QPoint(510, 0));
        // A primary screen to the right of, and lower than, another one.
        QCOMPARE(X11Window::topCentre(QRect(1920, 200, 2560, 1440), 900), QPoint(2750, 200));
    }

    void x11InputCoversThePillOnScaledScreens()
    {
        QCOMPARE(X11Window::toDevice(QRect(300, 0, 301, 32), 1), QRect(300, 0, 301, 32));
        // 375.0 to 751.25: rounded outwards, never inwards.
        QCOMPARE(X11Window::toDevice(QRect(300, 0, 301, 32), 1.25), QRect(375, 0, 377, 40));
        QCOMPARE(X11Window::toDevice(QRect(301, 1, 1, 1), 1.25), QRect(376, 1, 2, 2));
    }

    void connectedBluetoothDevices()
    {
        BluezObjects objects;
        BluezInterfaces earbuds;
        earbuds.insert(QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Alias"), QStringLiteral("Noise Earbuds")},
                                                             {QStringLiteral("Icon"), QStringLiteral("audio-headset")},
                                                             {QStringLiteral("Connected"), true}});
        earbuds.insert(QStringLiteral("org.bluez.Battery1"), {{QStringLiteral("Percentage"), QVariant::fromValue<uchar>(12)}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_A")), earbuds);
        BluezInterfaces mouse;
        mouse.insert(QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Alias"), QStringLiteral("Mouse")},
                                                           {QStringLiteral("Icon"), QStringLiteral("input-mouse")},
                                                           {QStringLiteral("Connected"), true}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_B")), mouse);
        BluezInterfaces speaker;
        speaker.insert(QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Alias"), QStringLiteral("JBL Go 3")}, {QStringLiteral("Connected"), false}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_C")), speaker);
        BluezInterfaces adapter;
        adapter.insert(QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Alias"), QStringLiteral("anu-pc")}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0")), adapter);

        const QVariantList list = BluetoothWatcher::connectedDevices(objects);
        QCOMPARE(list.size(), 2);
        // By name: Mouse, then Noise Earbuds.
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("Mouse"));
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("battery")).toInt(), -1);
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("Noise Earbuds"));
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("battery")).toInt(), 12);
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("path")).toString(), QStringLiteral("/org/bluez/hci0/dev_A"));
        QVERIFY(!list.at(1).toMap().contains(QStringLiteral("connected")));
    }

    void blurRegionIsRounded()
    {
        const QRegion r = InputRegion::islandRegion(QRectF(10, 0, 200, 40), 20, 20, 0);
        QVERIFY(r.contains(QPoint(110, 20)));
        // The corners are cut away.
        QVERIFY(!r.contains(QPoint(11, 1)));
        QVERIFY(!r.contains(QPoint(208, 38)));
        QVERIFY(r.boundingRect().width() <= 201);
        QVERIFY(InputRegion::islandRegion(QRectF(0, 0, 0, 0), 10, 10, 0).isEmpty());
    }

    void blurRegionFollowsTheNotch()
    {
        const QRegion r = InputRegion::islandRegion(QRectF(20, 0, 200, 60), 20, 0, 8);
        // Square top corners, with the small curves blurred outside them.
        QVERIFY(r.contains(QPoint(21, 1)));
        QVERIFY(r.contains(QPoint(218, 1)));
        QVERIFY(r.contains(QPoint(17, 0)));
        QVERIFY(r.contains(QPoint(222, 0)));
        // Below the curves nothing sticks out, and the bottom corners stay round.
        QVERIFY(!r.contains(QPoint(14, 6)));
        QVERIFY(!r.contains(QPoint(225, 6)));
        QVERIFY(!r.contains(QPoint(17, 20)));
        QVERIFY(!r.contains(QPoint(21, 58)));
        QVERIFY(!r.contains(QPoint(218, 58)));
        // No curves set: just square corners.
        const QRegion plain = InputRegion::islandRegion(QRectF(20, 0, 200, 60), 20, 0, 0);
        QVERIFY(plain.contains(QPoint(21, 1)));
        QCOMPARE(plain.boundingRect().left(), 20);
    }

    void fullScreenWatcherWithoutServiceLoadsNothing()
    {
        // Another instance (here: the test) already owns the name, so this one must neither load
        // nor, on destruction, unload the other instance's KWin script.
        // The name is taken on a second connection: on the watcher's own connection D-Bus would
        // answer "already yours" and the watcher would load its script into the real KWin.
        // If a real island is running it already owns the name, which tests the same thing.
        auto other = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("tst_watchers_other"));
        QVERIFY(other.isConnected());
        const bool mine = other.registerService(QStringLiteral("lu.waldrich.Island"));
        {
            FullScreenWatcher w;
            w.setEnabled(true);
            QVERIFY(!w.loaded());
        }
        if (mine)
            other.unregisterService(QStringLiteral("lu.waldrich.Island"));
        QDBusConnection::disconnectFromBus(QStringLiteral("tst_watchers_other"));
    }

    void notificationUrgency()
    {
        const QVariantMap critical = NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral("t"), QString(), {{QStringLiteral("urgency"), 2}});
        QCOMPARE(critical.value(QStringLiteral("urgency")).toInt(), 2);
        const QVariantMap plain = NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral("t"), QString(), {});
        QCOMPARE(plain.value(QStringLiteral("urgency")).toInt(), 1);
        QVERIFY(!plain.value(QStringLiteral("silent")).toBool());
        QVERIFY(NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral("t"), QString(), {{QStringLiteral("suppress-sound"), true}}).value(QStringLiteral("silent")).toBool());
    }

    void testBluetoothDescribe()
    {
        const QVariantMap d = BluetoothWatcher::describe({{QStringLiteral("Alias"), QStringLiteral("Galaxy Buds2")}, {QStringLiteral("Icon"), QStringLiteral("audio-headset")}},
                                                         {{QStringLiteral("Percentage"), 82}}, true);
        QCOMPARE(d.value(QStringLiteral("name")).toString(), QStringLiteral("Galaxy Buds2"));
        QCOMPARE(d.value(QStringLiteral("icon")).toString(), QStringLiteral("audio-headset"));
        QCOMPARE(d.value(QStringLiteral("battery")).toInt(), 82);
        QCOMPARE(BluetoothWatcher::describe({{QStringLiteral("Name"), QStringLiteral("Mouse")}}, {}, false).value(QStringLiteral("battery")).toInt(), -1);
    }

    void testPlasmaSettings()
    {
        QTemporaryDir dir;
        QFile rc(dir.filePath(QStringLiteral("plasmanotifyrc")));
        QVERIFY(rc.open(QIODevice::WriteOnly));
        rc.write("[Applications][discord]\nSeen=true\n\n[Applications][brave-browser]\nSeen=true\n");
        rc.close();
        PlasmaSettings s(dir.path());

        s.setOsdEnabled(false);
        QCOMPARE(s.osdEnabled(), false);
        s.setOsdEnabled(true);
        QCOMPARE(s.osdEnabled(), true);

        s.setPopupsEnabled(false);
        QCOMPARE(s.popupsEnabled(QStringLiteral("discord")), false);
        QCOMPARE(s.popupsEnabled(QStringLiteral("brave-browser")), false);
        s.hidePopupsFor(QStringLiteral("org.telegram.desktop"));
        QCOMPARE(s.popupsEnabled(QStringLiteral("org.telegram.desktop")), false);
        s.setPopupsEnabled(true);
        QCOMPARE(s.popupsEnabled(QStringLiteral("discord")), true);
        QCOMPARE(s.popupsEnabled(QStringLiteral("org.telegram.desktop")), true);
    }

    void testJobReadProps()
    {
        DBusMessage *m = jobUpdate();
        const QVariantMap p = JobWatcher::readProps(m);
        QCOMPARE(p.value(QStringLiteral("title")).toString(), QStringLiteral("Copying"));
        QCOMPARE(p.value(QStringLiteral("percent")).toLongLong(), 64);
        QCOMPARE(p.value(QStringLiteral("totalBytes")).toLongLong(), 2147483648LL);
        QCOMPARE(p.value(QStringLiteral("descriptionValue2")).toString(), QStringLiteral("/home/ana/Downloads/big.bin"));
        dbus_message_unref(m);
    }

    void testJobKey()
    {
        DBusMessage *m = jobUpdate();
        QCOMPARE(JobWatcher::key(m), QStringLiteral(":1.131 /org/kde/notificationmanager/jobs/JobView_3"));
        dbus_message_unref(m);
    }

    void testJobCancel()
    {
        QDBusConnection bus = QDBusConnection::sessionBus();
        if (!bus.isConnected())
            QSKIP("no session bus");
        WaldrichJob job;
        QVERIFY(bus.registerObject(QStringLiteral("/a/Job1"), &job, QDBusConnection::ExportScriptableSlots));
        JobWatcher::cancel(bus.baseService() + QStringLiteral(" /jobs/1"), QStringLiteral("/a/Job1"));
        QTRY_COMPARE(job.asked, 1);
        // Not a name anybody could take, no owner, and no path.
        JobWatcher::cancel(QStringLiteral("org.example.App /jobs/1"), QStringLiteral("/a/Job1"));
        JobWatcher::cancel(QString(), QStringLiteral("/a/Job1"));
        JobWatcher::cancel(bus.baseService() + QStringLiteral(" /jobs/1"), QStringLiteral("not a path"));
        QTest::qWait(100);
        QCOMPARE(job.asked, 1);
        bus.unregisterObject(QStringLiteral("/a/Job1"));
    }

    void testOwnerGone()
    {
        JobWatcher w;
        QSignalSpy gone(&w, &JobWatcher::ownerGone);
        DBusMessage *left = ownerChanged(":1.131", "");
        DBusMessage *moved = ownerChanged(":1.140", ":1.140");
        w.handle(left);
        w.handle(moved);
        QCOMPARE(gone.count(), 1);
        QCOMPARE(gone.first().first().toString(), QStringLiteral(":1.131"));
        dbus_message_unref(left);
        dbus_message_unref(moved);
    }

    void testCameraScan()
    {
        QTemporaryDir proc;
        auto fakeProcess = [&](const QString &pid, const QString &comm, const QString &target) {
            QDir(proc.path()).mkpath(pid + QStringLiteral("/fd"));
            QFile f(proc.filePath(pid + QStringLiteral("/comm")));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(comm.toUtf8() + "\n");
            f.close();
            QVERIFY(QFile::link(target, proc.filePath(pid + QStringLiteral("/fd/3"))));
        };
        fakeProcess(QStringLiteral("100"), QStringLiteral("brave"), QStringLiteral("/dev/video0"));
        fakeProcess(QStringLiteral("200"), QStringLiteral("konsole"), QStringLiteral("/dev/pts/1"));
        QCOMPARE(CameraWatcher::scan(proc.path()), QStringList{QStringLiteral("brave")});
    }

    void testLockAlertsOnlyForKeyPresses()
    {
        QTemporaryDir leds;
        QVERIFY(leds.isValid());
        const auto setLed = [&](const char *value) {
            QDir(leds.path()).mkpath(QStringLiteral("input2::numlock"));
            QFile f(leds.filePath(QStringLiteral("input2::numlock/brightness")));
            QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
            f.write(value);
        };
        setLed("1");
        CapsLockWatcher watcher;
        watcher.setLedRoot(leds.path());
        QSignalSpy pressed(&watcher, &CapsLockWatcher::numLockPressed);
        // Num Lock already on: switching the alerts on or off says nothing about the key.
        watcher.setEnabled(true);
        QCOMPARE(watcher.numLock(), true);
        QCOMPARE(pressed.count(), 0);
        watcher.setEnabled(false);
        QCOMPARE(watcher.numLock(), false);
        QCOMPARE(pressed.count(), 0);
        watcher.setEnabled(true);
        QCOMPARE(pressed.count(), 0);
        setLed("0");
        watcher.pollNow();
        QCOMPARE(pressed.count(), 1);
    }

    void testCapsLockRead()
    {
        QTemporaryDir leds;
        auto fakeLed = [&](const QString &name, const QString &value) {
            QDir(leds.path()).mkpath(name);
            QFile f(leds.filePath(name + QStringLiteral("/brightness")));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(value.toUtf8() + "\n");
        };
        fakeLed(QStringLiteral("input2::numlock"), QStringLiteral("1"));
        fakeLed(QStringLiteral("input2::capslock"), QStringLiteral("0"));
        QVERIFY(!CapsLockWatcher::read(leds.path()));
        fakeLed(QStringLiteral("input11::capslock"), QStringLiteral("1"));
        QVERIFY(CapsLockWatcher::read(leds.path()));
        QVERIFY(!CapsLockWatcher::read(leds.filePath(QStringLiteral("missing"))));
        // Num Lock reads from its own LED.
        QVERIFY(CapsLockWatcher::read(leds.path(), QStringLiteral("numlock")));
        fakeLed(QStringLiteral("input2::numlock"), QStringLiteral("0"));
        QVERIFY(!CapsLockWatcher::read(leds.path(), QStringLiteral("numlock")));
        QVERIFY(!CapsLockWatcher::read(leds.path(), QStringLiteral("scrolllock")));
    }

    void testUpdatesParse()
    {
        QCOMPARE(UpdatesWatcher::parse(0, "linux 6.1-1 -> 6.2-1\nfoo 1-1 -> 1-2\n"), 2);
        QCOMPARE(UpdatesWatcher::parse(2, ""), 0);
        QCOMPARE(UpdatesWatcher::parse(1, "boom"), -1);
    }

    void testUpdatesList()
    {
        const QVariantList list = UpdatesWatcher::parseList("linux 6.1-1 -> 6.2-1\n  foo  1-1  ->  1-2 \nnot a package line\n\n");
        QCOMPARE(list.size(), 2);
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("linux"));
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("from")).toString(), QStringLiteral("6.1-1"));
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("to")).toString(), QStringLiteral("6.2-1"));
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("foo"));
        QVERIFY(UpdatesWatcher::parseList("").isEmpty());
    }

    void testUpgradeCommand()
    {
        QCOMPARE(UpdatesWatcher::upgradeCommand(true, true), QStringList({QStringLiteral("paru"), QStringLiteral("-Syu")}));
        QCOMPARE(UpdatesWatcher::upgradeCommand(false, true), QStringList({QStringLiteral("yay"), QStringLiteral("-Syu")}));
        QCOMPARE(UpdatesWatcher::upgradeCommand(false, false), QStringList({QStringLiteral("sudo"), QStringLiteral("pacman"), QStringLiteral("-Syu")}));
    }
};

QTEST_MAIN(TestWatchers)
#include "tst_watchers.moc"

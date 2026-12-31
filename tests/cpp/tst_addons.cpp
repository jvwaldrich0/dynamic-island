#include "claudeusage.h"
#include "codexusage.h"
#include "inputregion.h"
#include "nvidiastats.h"
#include "trayhost.h"
#include "appmenu.h"
#include "traymenu.h"
#include "usersession.h"

#include <QSignalSpy>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

class TestAddons : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void nvidiaReadings()
    {
        const QVariantMap c = NvidiaStats::parse(QStringLiteral("NVIDIA GeForce RTX 3050 6GB Laptop GPU, 620.85.02, 13, 61.81, 2100, 6144, 11.42, 637, [N/A]"));
        QCOMPARE(c.value(QStringLiteral("name")).toString(), QStringLiteral("NVIDIA GeForce RTX 3050 6GB Laptop GPU"));
        QCOMPARE(c.value(QStringLiteral("use")).toInt(), 13);
        QCOMPARE(c.value(QStringLiteral("heat")).toInt(), 62);
        QCOMPARE(c.value(QStringLiteral("power")).toInt(), 11);
        QCOMPARE(c.value(QStringLiteral("fan")).toInt(), -1);
        QVERIFY(NvidiaStats::parse(QStringLiteral("NVIDIA-SMI has failed because it couldn't communicate with the NVIDIA driver.")).isEmpty());
        QVERIFY(NvidiaStats::parse(QString()).isEmpty());
    }

    void nvidiaSleeping()
    {
        QTemporaryDir dir;
        const auto device = [&dir](const QString &name, const QByteArray &vendor, const QByteArray &kind, const QByteArray &status) {
            QDir(dir.path()).mkpath(name + QStringLiteral("/power"));
            const std::pair<QString, QByteArray> files[] = {{QStringLiteral("vendor"), vendor}, {QStringLiteral("class"), kind}, {QStringLiteral("power/runtime_status"), status}};
            for (const auto &[file, text] : files) {
                QFile f(dir.filePath(name + QLatin1Char('/') + file));
                QVERIFY(f.open(QIODevice::WriteOnly));
                f.write(text + '\n');
            }
        };
        QVERIFY(!NvidiaStats::sleeping(dir.path()));
        device(QStringLiteral("00"), "0x8086", "0x030000", "active");
        device(QStringLiteral("01"), "0x10de", "0x030000", "suspended");
        // Its sound device says nothing about the card.
        device(QStringLiteral("02"), "0x10de", "0x040300", "active");
        QVERIFY(NvidiaStats::sleeping(dir.path()));
        device(QStringLiteral("01"), "0x10de", "0x030000", "active");
        QVERIFY(!NvidiaStats::sleeping(dir.path()));
    }

    void sessionCalls()
    {
        const QString seat = QStringLiteral("/org/freedesktop/DisplayManager/Seat0");
        const auto method = [&seat](const char *action) { const auto c = UserSession::call(QLatin1String(action), seat); return c ? c->message.interface() + QLatin1Char('.') + c->message.member() : QString(); };
        QCOMPARE(method("lock"), QStringLiteral("org.freedesktop.ScreenSaver.Lock"));
        QCOMPARE(method("logout"), QStringLiteral("org.kde.Shutdown.logout"));
        QCOMPARE(method("restart"), QStringLiteral("org.kde.Shutdown.logoutAndReboot"));
        QCOMPARE(method("shutdown"), QStringLiteral("org.kde.Shutdown.logoutAndShutdown"));
        QCOMPARE(method("sleep"), QStringLiteral("org.freedesktop.login1.Manager.Suspend"));
        QCOMPARE(method("switch"), QStringLiteral("org.freedesktop.DisplayManager.Seat.SwitchToGreeter"));
        QVERIFY(!UserSession::call(QStringLiteral("switch"), QString()));
        QVERIFY(!UserSession::call(QStringLiteral("anything"), seat));
    }

    void profilePicture()
    {
        QTemporaryDir home;
        const QString account = home.filePath(QStringLiteral("account"));
        QCOMPARE(UserSession::findPicture(home.path(), account), QString());
        const auto touch = [](const QString &path) { QFile f(path); QVERIFY(f.open(QIODevice::WriteOnly)); };
        touch(account);
        QCOMPARE(UserSession::findPicture(home.path(), account), QUrl::fromLocalFile(account).toString());
        touch(home.filePath(QStringLiteral(".face")));
        QCOMPARE(UserSession::findPicture(home.path(), account), QUrl::fromLocalFile(home.filePath(QStringLiteral(".face"))).toString());
    }

    void trayAddresses()
    {
        using Pair = QPair<QString, QString>;
        QCOMPARE(TrayItem::splitAddress(QStringLiteral(":1.75/org/ayatana/NotificationItem/app")),
                 Pair(QStringLiteral(":1.75"), QStringLiteral("/org/ayatana/NotificationItem/app")));
        QCOMPARE(TrayItem::splitAddress(QStringLiteral("org.kde.app")), Pair(QStringLiteral("org.kde.app"), QStringLiteral("/StatusNotifierItem")));
    }

    void trayPicturesAreInNetworkOrder()
    {
        // One red pixel, half see-through.
        const TrayPixmap red{1, 1, QByteArray::fromHex("80ff0000")};
        const QColor c = TrayItem::iconFrom({red}).pixmap(1, 1).toImage().pixelColor(0, 0);
        QCOMPARE(c.red(), 255);
        QCOMPARE(c.blue(), 0);
        QVERIFY(qAbs(c.alpha() - 128) <= 1);
    }

    void trayPicturesThatLieAboutTheirSizeAreLeftOut()
    {
        QVERIFY(TrayItem::iconFrom({{64, 64, QByteArray(16, '\0')}, {-1, 4, {}}, {0, 0, {}}, {100000, 100000, QByteArray(4, '\0')}}).isNull());
    }

    void trayIconFiles()
    {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath(QStringLiteral("hicolor/22x22")));
        const auto write = [&dir](const QString &name, int size) {
            QFile f(dir.filePath(name));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(QByteArray(size, 'x'));
        };
        write(QStringLiteral("app.png"), 10);
        write(QStringLiteral("hicolor/22x22/app.png"), 20);
        QCOMPARE(TrayItem::iconFile(dir.path(), QStringLiteral("app")), dir.filePath(QStringLiteral("hicolor/22x22/app.png")));
        QCOMPARE(TrayItem::iconFile(dir.path(), QStringLiteral("other")), QString());
        QCOMPARE(TrayItem::iconFile(QString(), QStringLiteral("app")), QString());
        QCOMPARE(TrayItem::iconFile(dir.path(), QStringLiteral("../app")), QString());
    }

    void trayDescription()
    {
        const QVariantMap plain = TrayItem::describe(QStringLiteral("k"), {{QStringLiteral("Id"), QStringLiteral("app")}});
        QCOMPARE(plain.value(QStringLiteral("title")).toString(), QStringLiteral("app"));
        QCOMPARE(plain.value(QStringLiteral("status")).toString(), QStringLiteral("Active"));
        // An icon the theme doesn't have by that exact name still leaves something to show.
        const QVariantMap unknown = TrayItem::describe(QStringLiteral("k"), {{QStringLiteral("IconName"), QStringLiteral("no-such-icon")}});
        QCOMPARE(unknown.value(QStringLiteral("iconName")).toString(), QStringLiteral("no-such-icon"));
        QCOMPARE(plain.value(QStringLiteral("menuOnly")).toBool(), false);
    }

    void oneColourIconsAreGlyphs()
    {
        QImage p(4, 4, QImage::Format_ARGB32);
        p.fill(Qt::transparent);
        QVERIFY(!TrayItem::isGlyph(p));
        QVERIFY(!TrayItem::isGlyph({}));
        // Breeze's text colour, with a soft edge.
        p.setPixelColor(1, 1, QColor(0x23, 0x26, 0x29));
        p.setPixelColor(2, 1, QColor(0x23, 0x26, 0x29, 90));
        QVERIFY(TrayItem::isGlyph(p));
        // A second shade, or a real colour, is a picture.
        QImage shades = p;
        shades.setPixelColor(2, 2, QColor(230, 230, 230));
        QVERIFY(!TrayItem::isGlyph(shades));
        p.setPixelColor(2, 2, QColor(0, 120, 215));
        QVERIFY(!TrayItem::isGlyph(p));
    }

    void menuLabels()
    {
        QCOMPARE(TrayMenu::label(QStringLiteral("_Open")), QStringLiteral("&Open"));
        QCOMPARE(TrayMenu::label(QStringLiteral("snake__case")), QStringLiteral("snake_case"));
        QCOMPARE(TrayMenu::label(QStringLiteral("This & that")), QStringLiteral("This && that"));
        QCOMPARE(TrayMenu::label(QStringLiteral("End_")), QStringLiteral("End_"));
    }

    void menuEntries()
    {
        const auto entry = [](int id, const QVariantMap &props) { return TrayMenuItem{id, props, {}}; };
        const QString label = QStringLiteral("label");
        TrayMenuItem root;
        root.children = {
            entry(1, {{label, QStringLiteral("Open")}}),
            entry(2, {{label, QStringLiteral("Secret")}, {QStringLiteral("visible"), false}}),
            entry(3, {{QStringLiteral("type"), QStringLiteral("separator")}}),
            entry(4, {{label, QStringLiteral("Mute")}, {QStringLiteral("toggle-type"), QStringLiteral("checkmark")}, {QStringLiteral("toggle-state"), 1}}),
            entry(5, {{label, QStringLiteral("Quit")}, {QStringLiteral("enabled"), false}}),
            TrayMenuItem{6, {{label, QStringLiteral("More")}}, {entry(7, {{label, QStringLiteral("Deep")}})}},
        };
        TrayMenu menu(QStringLiteral("org.example.none"), QStringLiteral("/Menu"));
        QSignalSpy picked(&menu, &TrayMenu::picked);
        menu.fill(&menu, root);
        const QList<QAction *> all = menu.actions();
        QCOMPARE(all.size(), 5);
        QCOMPARE(all.at(0)->text(), QStringLiteral("Open"));
        QVERIFY(all.at(1)->isSeparator());
        QVERIFY(all.at(2)->isChecked());
        QVERIFY(!all.at(3)->isEnabled());
        QVERIFY(all.at(4)->menu());
        all.at(0)->trigger();
        all.at(4)->menu()->actions().at(0)->trigger();
        QCOMPARE(picked.size(), 2);
        QCOMPARE(picked.at(0).at(0).toInt(), 1);
        QCOMPARE(picked.at(1).at(0).toInt(), 7);
    }

    void globalMenuEntries()
    {
        const QString label = QStringLiteral("label"), type = QStringLiteral("type"), line = QStringLiteral("separator");
        const auto entry = [](int id, const QVariantMap &props) { return TrayMenuItem{id, props, {}}; };
        TrayMenuItem root;
        root.children = {
            entry(1, {{type, line}}),
            entry(2, {{label, QStringLiteral("_Open my__file")}, {QStringLiteral("shortcut"), QVariant::fromValue(QList<QStringList>{{QStringLiteral("Control"), QStringLiteral("o")}})}}),
            entry(3, {{type, line}}),
            entry(4, {{label, QStringLiteral("Hidden")}, {QStringLiteral("visible"), false}}),
            entry(5, {{type, line}}),
            entry(6, {{label, QStringLiteral("Recent")}, {QStringLiteral("children-display"), QStringLiteral("submenu")}, {QStringLiteral("enabled"), false}}),
            entry(7, {{type, line}}),
        };
        const QVariantList found = AppMenu::entries(root);
        // One line between the two that show, none at the ends.
        QCOMPARE(found.size(), 3);
        QCOMPARE(found.at(0).toMap().value(QStringLiteral("text")).toString(), QStringLiteral("Open my_file"));
        QCOMPARE(found.at(0).toMap().value(QStringLiteral("shortcut")).toString(), QStringLiteral("Ctrl+O"));
        QVERIFY(found.at(1).toMap().value(QStringLiteral("separator")).toBool());
        QVERIFY(found.at(2).toMap().value(QStringLiteral("submenu")).toBool());
        QVERIFY(!found.at(2).toMap().value(QStringLiteral("enabled")).toBool());
        QCOMPARE(AppMenu::shortcut({}), QString());
    }

    void claudeAnswers()
    {
        bool ok = false;
        const QVariantList accounts = ClaudeUsage::parse(R"({"accounts":[{"id":"1","limits":[{"key":"session","percent":null}]}]})", &ok);
        QVERIFY(ok);
        QCOMPARE(accounts.size(), 1);
        ClaudeUsage::parse(R"({"accounts":[]})", &ok);
        QVERIFY(ok);
        ClaudeUsage::parse("Traceback", &ok);
        QVERIFY(!ok);
        ClaudeUsage::parse("", &ok);
        QVERIFY(!ok);
    }

    void codexLimits()
    {
        const auto line = [](const char *time, const char *limits) {
            QByteArray event = R"({"timestamp":"TIME","type":"event_msg","payload":{"type":"token_count","rate_limits":LIMITS}})";
            return event.replace("TIME", time).replace("LIMITS", limits) + '\n';
        };
        const QByteArray old = line("2026-12-22T10:00:00.000Z", R"({"limit_id":"codex","primary":{"used_percent":3.0,"window_minutes":300,"resets_at":1797951600},"secondary":null})");
        const QByteArray fresh = line("2026-12-22T12:00:00.000Z", R"({"limit_id":"codex","primary":{"used_percent":41.5,"window_minutes":300,"resets_at":1797951600},"secondary":{"used_percent":12.0,"window_minutes":10080,"resets_at":1798500000},"plan_type":"plus"})");
        const QByteArray model = line("2026-12-22T11:00:00.000Z", R"({"limit_id":"codex_other","limit_name":"Other","primary":{"used_percent":7.0,"window_minutes":300,"resets_at":1797951600}})");
        const qint64 noon = 1797940800;
        const auto limit = [](const QVariantMap &account, int i) { return account.value(QStringLiteral("limits")).toList().value(i).toMap(); };

        const QVariantMap account = CodexUsage::parse(old + model + fresh + "{\"type\":\"other\"}\n{\"cut off \"rate_limits\"", noon);
        QCOMPARE(account.value(QStringLiteral("plan")).toString(), QStringLiteral("Plus"));
        QCOMPARE(account.value(QStringLiteral("readAt")).toLongLong(), noon);
        QCOMPARE(account.value(QStringLiteral("limits")).toList().size(), 3);
        QCOMPARE(limit(account, 0).value(QStringLiteral("key")).toString(), QStringLiteral("session"));
        QCOMPARE(limit(account, 0).value(QStringLiteral("percent")).toDouble(), 41.5);
        QCOMPARE(limit(account, 0).value(QStringLiteral("resetsAt")).toLongLong(), 1797951600);
        QCOMPARE(limit(account, 1).value(QStringLiteral("key")).toString(), QStringLiteral("weekly"));
        QCOMPARE(limit(account, 2).value(QStringLiteral("model")).toString(), QStringLiteral("Other"));

        // The session has reset since: its number is unknown, not the old one.
        const QVariantMap later = CodexUsage::parse(fresh, 1797951600);
        QVERIFY(!limit(later, 0).value(QStringLiteral("percent")).isValid());
        QCOMPARE(limit(later, 1).value(QStringLiteral("percent")).toDouble(), 12.0);
        // The free plan's 30 days, and the older form of the reset time.
        const QVariantMap free = CodexUsage::parse(line("2026-12-22T12:00:00Z", R"({"primary":{"used_percent":5,"window_minutes":43200,"resets_in_seconds":60},"plan_type":"free"})"), noon);
        QCOMPARE(limit(free, 0).value(QStringLiteral("key")).toString(), QStringLiteral("window"));
        QCOMPARE(limit(free, 0).value(QStringLiteral("resetsAt")).toLongLong(), noon + 60);
        QVERIFY(CodexUsage::parse("", noon).isEmpty());
        QVERIFY(CodexUsage::parse(line("2026-12-22T12:00:00Z", "null"), noon).isEmpty());

        // The newest session that has any.
        QTemporaryDir home;
        QVERIFY(CodexUsage::read(home.path() + QStringLiteral("/none"), noon).isEmpty());
        QDir(home.path()).mkpath(QStringLiteral("2026/12/22"));
        const auto write = [&](const char *name, const QByteArray &text, int minutesAgo) {
            QFile file(home.path() + QStringLiteral("/2026/12/22/") + QString::fromLatin1(name));
            QVERIFY(file.open(QIODevice::ReadWrite));
            file.write(text);
            file.flush();
            QVERIFY(file.setFileTime(QDateTime::currentDateTime().addSecs(-60 * minutesAgo), QFileDevice::FileModificationTime));
        };
        write("a.jsonl", old, 30);
        write("b.jsonl", fresh, 20);
        write("c.jsonl", "{}\n", 10);
        const QVariantList read = CodexUsage::read(home.path(), noon);
        QCOMPARE(read.size(), 1);
        QCOMPARE(limit(read.first().toMap(), 0).value(QStringLiteral("percent")).toDouble(), 41.5);
    }

    static QVariantMap shape(const QRectF &rect, qreal radius = 0, qreal topRadius = 0)
    {
        return {{QStringLiteral("rect"), rect}, {QStringLiteral("radius"), radius}, {QStringLiteral("topRadius"), topRadius}, {QStringLiteral("ear"), 8}};
    }

    void clicksBetweenTheBlocksFallThrough()
    {
        const QRegion r = InputRegion::inputRegion({shape(QRectF(300, 0, 300, 32)), shape(QRectF(100, 0, 80, 32)), shape(QRectF(700, 0, 90, 0))});
        QVERIFY(r.contains(QPoint(310, 10)));
        QVERIFY(r.contains(QPoint(110, 10)));
        QVERIFY(!r.contains(QPoint(240, 10)));
        QVERIFY(!r.contains(QPoint(710, 0)));
        // Everything folded away: a single pixel, since an empty mask lets the whole window take clicks.
        QCOMPARE(InputRegion::inputRegion({shape(QRectF(380, 0, 120, 0))}), QRegion(380, 0, 1, 1));
        QVERIFY(!InputRegion::inputRegion({}).isEmpty());
    }

    void clicksOutsideTheCornersFallThrough()
    {
        const QRect box(100, 6, 200, 32);
        const QRegion pill = InputRegion::inputRegion({shape(box, 16, 16)});
        for (const QPoint &corner : {box.topLeft(), box.topRight(), box.bottomLeft(), box.bottomRight()})
            QVERIFY(!pill.contains(corner));
        QVERIFY(pill.contains(QPoint(102, 22)));
        QVERIFY(pill.contains(QPoint(200, 7)));
        // On the edge the top corners are square, and the curves beside them take no clicks.
        const QRegion notch = InputRegion::inputRegion({shape(QRectF(100, 0, 200, 32), 12)});
        QVERIFY(notch.contains(QPoint(100, 0)));
        QVERIFY(!notch.contains(QPoint(97, 0)));
        QVERIFY(!notch.contains(QPoint(100, 31)));
        QCOMPARE(InputRegion::inputRegion({shape(QRectF(100, 0, 200, 32))}), QRegion(100, 0, 200, 32));
    }
};

QTEST_MAIN(TestAddons)
#include "tst_addons.moc"

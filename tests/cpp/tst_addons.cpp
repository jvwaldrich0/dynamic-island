#include "claudeusage.h"
#include "inputregion.h"
#include "trayhost.h"
#include "traymenu.h"

#include <QSignalSpy>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

class TestAddons : public QObject
{
    Q_OBJECT

private Q_SLOTS:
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

    void clicksBetweenTheBlocksFallThrough()
    {
        const QRegion r = InputRegion::inputRegion({QRectF(300, 0, 300, 32), QRectF(100, 0, 80, 32), QRectF(700, 0, 90, 0)});
        QVERIFY(r.contains(QPoint(310, 10)));
        QVERIFY(r.contains(QPoint(110, 10)));
        QVERIFY(!r.contains(QPoint(240, 10)));
        QVERIFY(!r.contains(QPoint(710, 0)));
        // Everything folded away: a single pixel, since an empty mask lets the whole window take clicks.
        QCOMPARE(InputRegion::inputRegion({QRectF(380, 0, 120, 0)}), QRegion(380, 0, 1, 1));
        QVERIFY(!InputRegion::inputRegion({}).isEmpty());
    }
};

QTEST_MAIN(TestAddons)
#include "tst_addons.moc"

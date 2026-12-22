#include "nightlight.h"
#include "screenbrightness.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

// Plasma's power service, with one screen.
class FakeScreens : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.ScreenBrightness")
    Q_PROPERTY(QStringList DisplaysDBusNames MEMBER names)
public:
    QStringList names{QStringLiteral("display0")};
Q_SIGNALS:
    void BrightnessChanged(const QString &display, int value, const QString &client, const QString &context);
    void DisplayAdded(const QString &display);
};
class FakeScreen : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.ScreenBrightness.Display")
    Q_PROPERTY(int Brightness MEMBER value)
    Q_PROPERTY(int MaxBrightness MEMBER max)
    Q_PROPERTY(bool IsInternal MEMBER internal)
    Q_PROPERTY(QString Label MEMBER label)
public:
    int value = 5000, max = 10000;
    bool internal = false;
    QString label = QStringLiteral("LU28R55");
    QList<uint> flags;
public Q_SLOTS:
    void SetBrightness(int to, uint how)
    {
        value = to;
        flags << how;
    }
};
class FakeNight : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.KWin.NightLight")
    Q_PROPERTY(bool available MEMBER yes CONSTANT)
    Q_PROPERTY(bool running MEMBER yes CONSTANT)
    Q_PROPERTY(bool daylight MEMBER daylight)
    Q_PROPERTY(bool inhibited MEMBER no CONSTANT)
    Q_PROPERTY(qulonglong scheduledTransitionDateTime MEMBER next)
public:
    bool yes = true, no = false, daylight = false;
    qulonglong next = 1000;
    QList<uint> previews;
    int stops = 0;
public Q_SLOTS:
    void preview(uint kelvin) { previews << kelvin; }
    void stopPreview() { ++stops; }
};

class TestLight : public QObject
{
    Q_OBJECT

    QTemporaryDir m_dir;
    static QVariant of(const ScreenBrightness &b, int i, const char *key) { return b.displays().value(i).toMap().value(QString::fromLatin1(key)); }
    // A ddcutil with one screen, whose value is in a file. Like real ones, it misses every other command.
    QString tool(bool dead = false)
    {
        const QString path = m_dir.filePath(dead ? QStringLiteral("dead") : QStringLiteral("ddcutil"));
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly))
            return {};
        f.write(QStringLiteral("#!/bin/sh\ncd '%1'\n"
                               "case \"$*\" in detect*) printf 'Invalid display\\n   I2C bus:          /dev/i2c-11\\n   Monitor:          AUO::\\n\\nDisplay 1\\n   I2C bus:          /dev/i2c-15\\n   Monitor:          SAM:LU28R55:HX5\\n'; exit;; esac\n"
                               "%2\n"
                               "if [ -e missed ]; then rm missed; else touch missed; echo 'DDC communication failed'; exit 1; fi\n"
                               "case \"$*\" in *getvcp*) echo \"VCP 10 C $(cat value) 50\";; *setvcp*) echo \"$*\" >> sets; for v; do :; done; echo $v > value;; esac\n")
                    .arg(m_dir.path(), dead ? QStringLiteral("exit 1") : QString())
                    .toUtf8());
        f.setPermissions(f.permissions() | QFile::ExeOwner);
        return path;
    }
    QByteArray read(const QString &name)
    {
        QFile f(m_dir.filePath(name));
        return f.open(QIODevice::ReadOnly) ? f.readAll().trimmed() : QByteArray();
    }

private Q_SLOTS:
    void init()
    {
        QFile f(m_dir.filePath(QStringLiteral("value")));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("20");
        QFile::remove(m_dir.filePath(QStringLiteral("sets")));
        QFile::remove(m_dir.filePath(QStringLiteral("missed")));
    }

    void readsDdcutil()
    {
        const QString text = QStringLiteral("Failed to find connector name for /dev/i2c-15\nInvalid display\n   I2C bus:          /dev/i2c-11\n   Monitor:          AUO::\n\n"
                                            "Display 1\n   I2C bus:          /dev/i2c-15\n   drm_connector_id: 0\n   Monitor:          SAM:LU28R55:HX5W600902\n\n"
                                            "Display 2\n   I2C bus:          /dev/i2c-4\n   Monitor:          DEL::\n");
        const QList<ScreenBrightness::Found> expected{{15, QStringLiteral("LU28R55")}, {4, QString()}};
        QCOMPARE(ScreenBrightness::parseDetect(text), expected);
        QVERIFY(ScreenBrightness::parseDetect(QString()).isEmpty());
        QCOMPARE(ScreenBrightness::parseValue(QStringLiteral("noise\nVCP 10 C 40 100\n")), (std::pair{40, 100}));
        QCOMPARE(ScreenBrightness::parseValue(QStringLiteral("VCP 10 ERR")).second, 0);
        QVERIFY(ScreenBrightness::isInternal(QStringLiteral("eDP-1-1")));
        QVERIFY(!ScreenBrightness::isInternal(QStringLiteral("DP-1")));
    }

    void screenPlasmaKnows()
    {
        auto bus = QDBusConnection::sessionBus();
        FakeScreens screens;
        FakeScreen screen;
        const QString path = QStringLiteral("/org/kde/ScreenBrightness");
        QVERIFY(bus.registerObject(path, &screens, QDBusConnection::ExportAllContents));
        QVERIFY(bus.registerObject(path + QStringLiteral("/display0"), &screen, QDBusConnection::ExportAllContents));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.ScreenBrightness")));

        ScreenBrightness light(tool());
        QTRY_COMPARE(light.displays().size(), 1);
        QCOMPARE(of(light, 0, "name").toString(), QStringLiteral("LU28R55"));
        QCOMPARE(of(light, 0, "percent").toInt(), 50);
        light.setPercent(QStringLiteral("display0"), 70);
        QCOMPARE(of(light, 0, "percent").toInt(), 70);
        QTRY_COMPARE(screen.value, 7000);
        QCOMPARE(screen.flags, QList<uint>{1});
        // Never all the way to dark.
        light.setPercent(QStringLiteral("display0"), 0);
        QTRY_COMPARE(screen.value, 100);
        light.step(2);
        QTRY_COMPARE(screen.value, 1100);

        // The keyboard's keys, and the late answer to its own change, which is ignored.
        Q_EMIT screens.BrightnessChanged(QStringLiteral("display0"), 3000, QStringLiteral(":other"), QString());
        QTRY_COMPARE(of(light, 0, "percent").toInt(), 30);
        Q_EMIT screens.BrightnessChanged(QStringLiteral("display0"), 9000, bus.baseService(), QString());
        QTest::qWait(100);
        QCOMPARE(of(light, 0, "percent").toInt(), 30);
        // Plasma has the only external screen, so ddcutil isn't asked for it too.
        light.refresh();
        QTest::qWait(300);
        QCOMPARE(light.displays().size(), 1);

        // A laptop's own screen that is off: there's no such screen here.
        screen.internal = true;
        light.refresh();
        QTRY_COMPARE(of(light, 0, "id").toString(), QStringLiteral("ddc-15"));
        QCOMPARE(light.displays().size(), 1);
        QVERIFY(bus.unregisterService(QStringLiteral("org.kde.ScreenBrightness")));
        bus.unregisterObject(path + QStringLiteral("/display0"));
        bus.unregisterObject(path);
    }

    void screenOnlyDdcutilReaches()
    {
        ScreenBrightness light(tool());
        QTest::qWait(200);
        // Nothing asked for it yet.
        QVERIFY(light.displays().isEmpty());
        light.setEnabled(true);
        QTRY_COMPARE(of(light, 0, "percent").toInt(), 40);
        QCOMPARE(of(light, 0, "name").toString(), QStringLiteral("LU28R55"));
        // A drag: the last value arrives, without sending every one on the way.
        for (int p = 41; p <= 80; ++p)
            light.setPercent(QStringLiteral("ddc-15"), p);
        QCOMPARE(of(light, 0, "percent").toInt(), 80);
        QTRY_COMPARE(read(QStringLiteral("value")), QByteArray("40"));
        QVERIFY(read(QStringLiteral("sets")).count('\n') < 5);
        QVERIFY(read(QStringLiteral("sets")).startsWith("--bus 15 "));
    }

    void screenThatNeverAnswers()
    {
        ScreenBrightness light(tool(true));
        light.refresh();
        QTRY_COMPARE(light.displays().size(), 1);
        QTest::qWait(300);
        QCOMPARE(of(light, 0, "percent").toInt(), -1);
        light.setPercent(QStringLiteral("ddc-15"), 50);
        light.step(1);
        QCOMPARE(of(light, 0, "percent").toInt(), -1);
    }

    void warmth()
    {
        QCOMPARE(NightLight::warmthOf(6500), 0);
        QCOMPARE(NightLight::warmthOf(1000), 100);
        QCOMPARE(NightLight::warmthOf(9000), 0);
        for (int w = 0; w <= 100; ++w)
            QCOMPARE(NightLight::warmthOf(NightLight::kelvinOf(w)), w);
    }

    void nightLight()
    {
        auto bus = QDBusConnection::sessionBus();
        const QString file = m_dir.filePath(QStringLiteral("kwinrc"));
        {
            KConfig c(file);
            c.group(QStringLiteral("NightColor")).writeEntry("Active", false);
            c.group(QStringLiteral("NightColor")).writeEntry("Mode", "Constant");
            c.group(QStringLiteral("NightColor")).writeEntry("NightTemperature", 3750);
            c.sync();
        }
        const auto saved = [&](const char *key) { return KConfig(file).group(QStringLiteral("NightColor")).readEntry(key, QString()); };
        FakeNight night;
        const QString path = QStringLiteral("/org/kde/KWin/NightLight");
        QVERIFY(bus.registerObject(path, &night, QDBusConnection::ExportAllContents));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.KWin")));

        NightLight light(file);
        QTRY_VERIFY(light.property("available").toBool());
        QCOMPARE(light.warmth(), 50);
        QVERIFY(!light.tinting());
        QCOMPARE(light.property("nextChange").toDouble(), 1000000.);
        light.setOn(true);
        QCOMPARE(saved("Active"), QStringLiteral("true"));
        QVERIFY(light.tinting());
        light.step(2);
        QCOMPARE(light.warmth(), 60);
        // An answer from KWin before it's saved doesn't bring the old one back.
        light.refresh();
        QTest::qWait(30);
        QCOMPARE(light.warmth(), 60);
        QTRY_COMPARE(saved("NightTemperature"), QStringLiteral("3200"));
        QCOMPARE(saved("Mode"), QStringLiteral("Constant"));
        // Already on the screen: nothing to preview.
        QVERIFY(night.previews.isEmpty());

        // By day it shows for a moment. Moving it switches it on.
        light.setOn(false);
        night.daylight = true;
        light.refresh();
        QTest::qWait(50);
        light.setWarmth(100);
        QTRY_COMPARE(night.previews, QList<uint>{1000});
        QTRY_COMPARE(night.stops, 1);
        QCOMPARE(saved("Active"), QStringLiteral("true"));
        QVERIFY(!light.tinting());
        QVERIFY(bus.unregisterService(QStringLiteral("org.kde.KWin")));
        light.refresh();
        QTRY_VERIFY(!light.property("available").toBool());
    }
};

QTEST_MAIN(TestLight)
#include "tst_light.moc"

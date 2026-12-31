#include "windowactivator.h"

#include <QJSEngine>
#include <QTest>

class TestWindowActivator : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void hints()
    {
        QCOMPARE(WindowActivator::hintFromOrigin(QStringLiteral("web.whatsapp.com")), QStringLiteral("whatsapp"));
        QCOMPARE(WindowActivator::hintFromOrigin(QStringLiteral("mail.google.com")), QStringLiteral("google"));
        QCOMPARE(WindowActivator::hintFromOrigin(QStringLiteral("www.bbc.co.uk")), QStringLiteral("bbc"));
        QCOMPARE(WindowActivator::hintFromOrigin(QStringLiteral("discord.com")), QStringLiteral("discord"));
        QCOMPARE(WindowActivator::hintFromOrigin(QStringLiteral("localhost")), QStringLiteral("localhost"));
        QCOMPARE(WindowActivator::hintFromOrigin(QString()), QString());
    }

    // The script in a made-up KWin: who has the keyboard after it, when the island lets go at once or late.
    void theKeyboardGoesBack_data()
    {
        QTest::addColumn<QString>("before");
        QTest::addColumn<QString>("after");
        QTest::newRow("to the one in front") << QStringLiteral("island.wantsInput = false") << QStringLiteral("front");
        QTest::newRow("a moment later") << QStringLiteral("letGoAt = 3") << QStringLiteral("front");
        QTest::newRow("it still wants it") << QString() << QStringLiteral("waldrich-island");
        QTest::newRow("another has it") << QStringLiteral("island.wantsInput = false; workspace.activeWindow = back") << QStringLiteral("back");
        QTest::newRow("none in front") << QStringLiteral("island.wantsInput = false; front.minimized = true") << QStringLiteral("back");
        QTest::newRow("on another desktop") << QStringLiteral("island.wantsInput = false; front.desktops = [2]") << QStringLiteral("back");
        QTest::newRow("nobody left") << QStringLiteral("island.wantsInput = false; workspace.stackingOrder = [island]") << QStringLiteral("waldrich-island");
    }
    void theKeyboardGoesBack()
    {
        QFETCH(QString, before);
        QFETCH(QString, after);
        QJSEngine kwin;
        const QJSValue made = kwin.evaluate(QStringLiteral("var win = (name, more) => Object.assign({ resourceClass: name, normalWindow: true, wantsInput: true, desktops: [1], activities: [] }, more);\n"
                                     "var back = win('back'), front = win('front'), panel = win('panel', { normalWindow: false }), island = win('waldrich-island', { normalWindow: false });\n"
                                     "var workspace = { stackingOrder: [back, front, panel, island], activeWindow: island, currentDesktop: 1 };\n"
                                     "var letGoAt = -1, tick = null, runs = 0;\n"
                                     "function QTimer() { this.on = false; this.start = () => { this.on = true }; this.stop = () => { this.on = false }; this.timeout = { connect: f => { tick = f } }; made = this }\n"
                                     "var made;\n"));
        QVERIFY2(!made.isError(), qPrintable(made.toString()));
        QVERIFY(!kwin.evaluate(before).isError());
        const QJSValue run = kwin.evaluate(WindowActivator::backScript());
        QVERIFY2(!run.isError(), qPrintable(run.toString()));
        kwin.evaluate(QStringLiteral("while (made.on && ++runs < 50) { if (runs === letGoAt) island.wantsInput = false; tick() }"));
        QVERIFY(kwin.evaluate(QStringLiteral("runs")).toInt() < 20);
        QCOMPARE(kwin.evaluate(QStringLiteral("workspace.activeWindow.resourceClass")).toString(), after);
    }

    void scriptQuotesItsInputs()
    {
        const QString s = WindowActivator::script(QStringLiteral("brave-browser"), QStringLiteral("whatsapp"));
        QVERIFY(s.contains(QStringLiteral("const entry = \"brave-browser\".toLowerCase();")));
        // Web-app windows of the browser count too.
        QVERIFY(s.contains(QStringLiteral("const family = entry.replace(")));
        QVERIFY(s.contains(QStringLiteral("const hint = \"whatsapp\".toLowerCase();")));
        QVERIFY(s.contains(QStringLiteral("workspace.activeWindow = best;")));
        // Without a bus name to report to, a miss does nothing.
        QVERIFY(!s.contains(QStringLiteral("callDBus")));
        const QString launching = WindowActivator::script(QStringLiteral("brave-browser"), QString(), QStringLiteral(":1.42"));
        QVERIFY(launching.contains(QStringLiteral("else {\n    callDBus(\":1.42\", \"/WindowActivator\", \"lu.waldrich.Island.WindowActivator\", \"noWindow\", \"brave-browser\");")));
        // Quotes and newlines in a hint can't break out of the string.
        const QString evil = WindowActivator::script(QStringLiteral("x"), QStringLiteral("a\"; workspace.windowList().forEach(w => w.closeWindow()); \"\n"));
        QVERIFY(evil.contains(QStringLiteral("const hint = \"a\\\"; workspace.windowList().forEach(w => w.closeWindow()); \\\"\\n\".toLowerCase();")));
    }
};

QTEST_GUILESS_MAIN(TestWindowActivator)
#include "tst_windowactivator.moc"

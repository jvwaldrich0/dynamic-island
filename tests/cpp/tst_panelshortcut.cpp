#include "panelshortcut.h"

#include <KGlobalAccel>
#include <QAction>
#include <QKeySequence>
#include <QSignalSpy>
#include <QTest>

class TestPanelShortcut : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    // Meta on its own and Alt+Space, so the search opens with either key.
    void testSearchDefaults()
    {
        PanelShortcut shortcut;
        auto *search = shortcut.findChild<QAction *>(QStringLiteral("search"));
        QVERIFY(search);
        const QList<QKeySequence> expected{QKeySequence(Qt::Key_Meta), QKeySequence(Qt::ALT | Qt::Key_Space)};
        QCOMPARE(KGlobalAccel::self()->defaultShortcut(search), expected);
    }

    // The other defaults stay as they were.
    void testOtherDefaultsUnchanged()
    {
        PanelShortcut shortcut;
        const auto keysOf = [&](const char *name) {
            auto *action = shortcut.findChild<QAction *>(QString::fromLatin1(name));
            return action ? KGlobalAccel::self()->defaultShortcut(action) : QList<QKeySequence>();
        };
        QCOMPARE(keysOf("toggle-panel"), QList<QKeySequence>{QKeySequence(Qt::META | Qt::Key_N)});
        QCOMPARE(keysOf("show-clipboard"), QList<QKeySequence>{QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_V)});
        QCOMPARE(keysOf("voice"), QList<QKeySequence>{QKeySequence(Qt::META | Qt::Key_Space)});
    }

    // Only the sidebars in use have one, and it takes no keys by itself.
    void testSidebars()
    {
        PanelShortcut shortcut;
        const auto action = [&](const char *name) { return shortcut.findChild<QAction *>(QString::fromLatin1(name)); };
        QVERIFY(!action("sidebar-left") && !action("sidebar-right"));
        QSignalSpy changed(&shortcut, &PanelShortcut::sidesChanged);
        shortcut.setSides({QStringLiteral("right")});
        QCOMPARE(changed.count(), 1);
        QVERIFY(action("sidebar-right") && !action("sidebar-left"));
        QCOMPARE(KGlobalAccel::self()->defaultShortcut(action("sidebar-right")), QList<QKeySequence>());
        QCOMPARE(shortcut.sideKeys(), (QVariantMap{{QStringLiteral("right"), QString()}}));
        QSignalSpy asked(&shortcut, &PanelShortcut::sideActivated);
        action("sidebar-right")->trigger();
        QCOMPARE(asked.value(0).value(0).toString(), QStringLiteral("right"));
        shortcut.setSides({});
        QVERIFY(!action("sidebar-right"));
        QVERIFY(shortcut.sideKeys().isEmpty());
    }
};

QTEST_MAIN(TestPanelShortcut)
#include "tst_panelshortcut.moc"

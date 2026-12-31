#include "panelshortcut.h"

#include <KGlobalAccel>
#include <KGlobalShortcutInfo>
#include <QAction>
#include <QCoreApplication>
#include <QProcess>
#include <QTimer>
#include <algorithm>

static const QList<QKeySequence> kSearchKeys{QKeySequence(Qt::Key_Meta), QKeySequence(Qt::ALT | Qt::Key_Space)};

PanelShortcut::PanelShortcut(QObject *parent)
    : QObject(parent)
    , m_action(new QAction(this))
    , m_clipboard(new QAction(this))
    , m_search(new QAction(this))
    , m_voice(new QAction(this))
{
    m_action->setObjectName(QStringLiteral("toggle-panel"));
    m_action->setText(QStringLiteral("Open or close the panel"));
    const QList<QKeySequence> keys{QKeySequence(Qt::META | Qt::Key_N)};
    KGlobalAccel::self()->setDefaultShortcut(m_action, keys);
    // Autoloading keeps a key the user picked in System Settings instead of resetting it.
    KGlobalAccel::self()->setShortcut(m_action, keys, KGlobalAccel::Autoloading);
    connect(m_action, &QAction::triggered, this, &PanelShortcut::activated);

    m_clipboard->setObjectName(QStringLiteral("show-clipboard"));
    m_clipboard->setText(QStringLiteral("Open clipboard history"));
    const QList<QKeySequence> clipKeys{QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_V)};
    KGlobalAccel::self()->setDefaultShortcut(m_clipboard, clipKeys);
    KGlobalAccel::self()->setShortcut(m_clipboard, clipKeys, KGlobalAccel::Autoloading);
    connect(m_clipboard, &QAction::triggered, this, &PanelShortcut::clipboardActivated);

    m_search->setObjectName(QStringLiteral("search"));
    m_search->setText(QStringLiteral("Search apps, files and settings"));
    KGlobalAccel::self()->setDefaultShortcut(m_search, kSearchKeys);
    KGlobalAccel::self()->setShortcut(m_search, kSearchKeys, KGlobalAccel::Autoloading);
    connect(m_search, &QAction::triggered, this, &PanelShortcut::searchActivated);

    m_voice->setObjectName(QStringLiteral("voice"));
    m_voice->setText(QStringLiteral("Speak to Claude"));
    const QList<QKeySequence> voiceKeys{QKeySequence(Qt::META | Qt::Key_Space)};
    KGlobalAccel::self()->setDefaultShortcut(m_voice, voiceKeys);
    KGlobalAccel::self()->setShortcut(m_voice, voiceKeys, KGlobalAccel::Autoloading);
    connect(m_voice, &QAction::triggered, this, &PanelShortcut::voiceActivated);

    connect(KGlobalAccel::self(), &KGlobalAccel::globalShortcutChanged, this, [this](QAction *action) {
        if (action == m_search)
            Q_EMIT searchKeysChanged();
        else if (std::find(m_sides.cbegin(), m_sides.cend(), action) != m_sides.cend())
            Q_EMIT sidesChanged();
    });
}

void PanelShortcut::setSides(const QStringList &sides)
{
    if (sides == m_sides.keys())
        return;
    const auto before = m_sides.keys();
    for (const QString &side : before)
        // Plasma keeps the keys for the next time.
        if (!sides.contains(side))
            delete m_sides.take(side);
    for (const QString &side : sides) {
        if (m_sides.contains(side))
            continue;
        auto *action = new QAction(this);
        action->setObjectName(QStringLiteral("sidebar-") + side);
        action->setText(side == QLatin1String("left") ? QStringLiteral("Open or close the left sidebar") : QStringLiteral("Open or close the right sidebar"));
        KGlobalAccel::self()->setDefaultShortcut(action, {});
        KGlobalAccel::self()->setShortcut(action, {}, KGlobalAccel::Autoloading);
        connect(action, &QAction::triggered, this, [this, side] { Q_EMIT sideActivated(side); });
        m_sides.insert(side, action);
    }
    Q_EMIT sidesChanged();
}

QVariantMap PanelShortcut::sideKeys() const
{
    QVariantMap keys;
    for (auto it = m_sides.cbegin(); it != m_sides.cend(); ++it)
        keys.insert(it.key(), QKeySequence::listToString(KGlobalAccel::self()->shortcut(it.value()), QKeySequence::NativeText));
    return keys;
}

void PanelShortcut::openSettings()
{
    QProcess::startDetached(QStringLiteral("systemsettings"), {QStringLiteral("kcm_keys")});
}

QStringList PanelShortcut::searchKeys() const
{
    QStringList mine;
    const auto keys = KGlobalAccel::self()->shortcut(m_search);
    for (const QKeySequence &key : keys) {
        if (key.isEmpty())
            continue;
        // Plasma lets two programs hold the same keys, and the one that asked first gets them.
        const auto holders = KGlobalAccel::globalShortcutsByKey(key);
        const bool taken = std::any_of(holders.begin(), holders.end(), [this](const KGlobalShortcutInfo &holder) {
            return holder.uniqueName() != m_search->objectName() || holder.componentUniqueName() != QCoreApplication::applicationName();
        });
        if (!taken)
            mine << key.toString(QKeySequence::PortableText);
    }
    return mine;
}

void PanelShortcut::takeSearchKey(const QString &key)
{
    // As text "Meta" is only a modifier; as a key it's the one pressed on its own.
    const QKeySequence keys = key == QLatin1String("Meta") ? QKeySequence(Qt::Key_Meta) : QKeySequence::fromString(key, QKeySequence::PortableText);
    QList<QKeySequence> all = KGlobalAccel::self()->shortcut(m_search);
    if (!all.contains(keys))
        all << keys;
    KGlobalAccel::stealShortcutSystemwide(keys);
    // That takes them from everyone, the island too, and word of it comes back a moment later;
    // asked for any sooner, they would be lost again.
    QTimer::singleShot(300, this, [this, all] {
        KGlobalAccel::self()->setShortcut(m_search, all, KGlobalAccel::NoAutoloading);
        Q_EMIT searchKeysChanged();
    });
}

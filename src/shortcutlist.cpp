#include "shortcutlist.h"

#include <KGlobalAccel>
#include <KKeySequenceRecorder>
#include <KService>
#include <QCollator>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QIcon>
#include <QStandardPaths>
#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
constexpr int kPatience = 3000;
// For what is waited for, after a click.
constexpr int kAtOnce = 1000;

QDBusMessage service(const QString &method, const QVariantList &arguments = {}, const QString &path = u"/kglobalaccel"_s)
{
    auto message = QDBusMessage::createMethodCall(u"org.kde.kglobalaccel"_s, path, path == "/kglobalaccel"_L1 ? u"org.kde.KGlobalAccel"_s : u"org.kde.kglobalaccel.Component"_s, method);
    message.setArguments(arguments);
    return message;
}

QString idOf(const QString &component, const QString &action) { return component + u'\n' + action; }

QString textOf(const QKeySequence &keys) { return keys.toString(QKeySequence::NativeText); }

QStringList listed(const QList<QKeySequence> &keys, QKeySequence::SequenceFormat format)
{
    QStringList out;
    for (const QKeySequence &one : keys)
        out << one.toString(format);
    return out;
}

// The service keeps them in no order.
QList<QKeySequence> tidy(QList<QKeySequence> keys)
{
    keys.removeIf([](const QKeySequence &one) { return one.isEmpty(); });
    std::sort(keys.begin(), keys.end(), [](const QKeySequence &a, const QKeySequence &b) { return a.count() != b.count() ? a.count() < b.count() : a.toString() < b.toString(); });
    keys.erase(std::unique(keys.begin(), keys.end()), keys.end());
    return keys;
}

QString iconOf(const QString &component)
{
    KService::Ptr app = KService::serviceByStorageId(component);
    if (!app && component.endsWith(".desktop"_L1))
        // Those of Plasma's that are only there for their keys.
        if (const QString path = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"kglobalaccel/"_s + component); !path.isEmpty())
            app = new KService(path);
    static const QHash<QString, QString> known{{u"ActivityManager"_s, u"preferences-desktop-activities"_s},
                                               {u"KDE Keyboard Layout Switcher"_s, u"input-keyboard"_s},
                                               {u"org_kde_powerdevil"_s, u"preferences-system-power-management"_s},
                                               {u"plasmashell"_s, u"plasma"_s},
                                               {u"waldrich-island"_s, u"lu.waldrich.Island"_s}};
    for (const QString &name : {app ? app->icon() : QString(), known.value(component), component})
        if (!name.isEmpty() && (name.startsWith(u'/') || QIcon::hasThemeIcon(name)))
            return name;
    return u"preferences-desktop-keyboard-shortcut"_s;
}
}

ShortcutList::ShortcutList(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<QKeySequence>();
    qDBusRegisterMetaType<QList<QKeySequence>>();
    qDBusRegisterMetaType<KGlobalShortcutInfo>();
    qDBusRegisterMetaType<QList<KGlobalShortcutInfo>>();
    qDBusRegisterMetaType<KGlobalAccel::MatchType>();
    // Changed elsewhere meanwhile, in System Settings or by an app that starts.
    m_reload.setSingleShot(true);
    m_reload.setInterval(150);
    connect(&m_reload, &QTimer::timeout, this, &ShortcutList::load);
    QDBusConnection::sessionBus().connect(u"org.kde.kglobalaccel"_s, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s, u"yourShortcutsChanged"_s, this, SLOT(changedOutside()));
}

ShortcutList::~ShortcutList() = default;

QVariantList ShortcutList::rows() const
{
    QVariantList out;
    for (const Row &one : m_rows)
        out << QVariantMap{
            {u"id"_s, one.id},
            {u"app"_s, one.action[KGlobalAccel::ComponentFriendly]},
            {u"component"_s, one.action[KGlobalAccel::ComponentUnique]},
            {u"icon"_s, one.icon},
            {u"name"_s, one.action[KGlobalAccel::ActionFriendly]},
            {u"keys"_s, listed(one.keys, QKeySequence::PortableText)},
            {u"texts"_s, listed(one.keys, QKeySequence::NativeText)},
            {u"defaults"_s, listed(one.defaults, QKeySequence::NativeText).join(u", "_s)},
            {u"changed"_s, one.keys != one.defaults},
        };
    return out;
}

const ShortcutList::Row *ShortcutList::row(const QString &id) const
{
    const auto it = std::find_if(m_rows.begin(), m_rows.end(), [&id](const Row &one) { return one.id == id; });
    return it == m_rows.end() ? nullptr : &*it;
}

void ShortcutList::load()
{
    const int round = ++m_round;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(service(u"allComponents"_s), kPatience), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, round] {
        watcher->deleteLater();
        if (round != m_round)
            return;
        const QDBusPendingReply<QList<QDBusObjectPath>> reply = *watcher;
        if (reply.isError() || reply.value().isEmpty()) {
            m_rows.clear();
            m_state = u"missing"_s;
            Q_EMIT rowsChanged();
            return;
        }
        const auto found = std::make_shared<QList<KGlobalShortcutInfo>>();
        const auto left = std::make_shared<qsizetype>(reply.value().size());
        for (const QDBusObjectPath &path : reply.value()) {
            auto *one = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(service(u"allShortcutInfos"_s, {}, path.path()), kPatience), this);
            connect(one, &QDBusPendingCallWatcher::finished, this, [this, one, round, found, left] {
                one->deleteLater();
                const QDBusPendingReply<QList<KGlobalShortcutInfo>> reply = *one;
                if (!reply.isError())
                    *found += reply.value();
                if (--*left == 0 && round == m_round)
                    show(*found);
            });
        }
    });
}

void ShortcutList::show(const QList<KGlobalShortcutInfo> &found)
{
    m_rows.clear();
    QHash<QString, QString> icons;
    for (const KGlobalShortcutInfo &one : found) {
        const QString component = one.componentUniqueName();
        if (!icons.contains(component))
            icons.insert(component, iconOf(component));
        const QString app = one.componentFriendlyName().isEmpty() ? component : one.componentFriendlyName(), name = one.friendlyName().isEmpty() ? one.uniqueName() : one.friendlyName();
        m_rows << Row{idOf(component, one.uniqueName()), {component, one.uniqueName(), app, name}, icons.value(component), tidy(one.keys()), tidy(one.defaultKeys())};
    }
    QCollator order;
    order.setNumericMode(true);
    order.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(m_rows.begin(), m_rows.end(), [&order](const Row &a, const Row &b) {
        for (int part : {KGlobalAccel::ComponentFriendly, KGlobalAccel::ComponentUnique, KGlobalAccel::ActionFriendly})
            if (const int off = order.compare(a.action[part], b.action[part]))
                return off < 0;
        return a.id < b.id;
    });
    m_state = u"ready"_s;
    Q_EMIT rowsChanged();
}

QString ShortcutList::pressed() const { return m_recorder && !m_recording.isEmpty() ? textOf(m_recorder->currentKeySequence()) : QString(); }

void ShortcutList::record(const QString &id, int index, QWindow *window)
{
    stopRecording();
    setProblem({});
    answer(false);
    if (!row(id) || !window)
        return;
    // It keeps the desktop's own shortcuts from being run by what's pressed.
    m_recorder = new KKeySequenceRecorder(window, this);
    m_recorder->setMultiKeyShortcutsAllowed(false);
    m_recorder->setPatterns(KKeySequenceRecorder::Modifier | KKeySequenceRecorder::Key | KKeySequenceRecorder::ModifierAndKey);
    connect(m_recorder, &KKeySequenceRecorder::currentKeySequenceChanged, this, &ShortcutList::recordingChanged);
    connect(m_recorder, &KKeySequenceRecorder::gotKeySequence, this, [this](const QKeySequence &keys) {
        const QString id = m_recording;
        const int index = m_index;
        // Not from inside its own signal.
        QMetaObject::invokeMethod(this, [this, id, index, keys] {
            if (m_recording != id)
                return;
            if (keys == QKeySequence(Qt::Key_Escape))
                return stopRecording();
            if (const QString why = refusal(keys); !why.isEmpty()) {
                // Others can be tried at once.
                setProblem(why);
                m_recorder->startRecording();
                return;
            }
            stopRecording();
            take(id, index, keys);
        }, Qt::QueuedConnection);
    });
    // Another window came to the front.
    connect(window, &QWindow::activeChanged, m_recorder, [this, window] {
        if (!window->isActive())
            stopRecording();
    });
    m_recording = id;
    m_index = index;
    m_recorder->startRecording();
    Q_EMIT recordingChanged();
}

void ShortcutList::stopRecording()
{
    if (m_recording.isEmpty())
        return;
    m_recording.clear();
    if (m_recorder) {
        m_recorder->disconnect(this);
        m_recorder->cancelRecording();
        m_recorder->deleteLater();
        m_recorder = nullptr;
    }
    Q_EMIT recordingChanged();
}

QString ShortcutList::refusal(const QKeySequence &keys)
{
    if (keys.isEmpty() || keys[0].key() == Qt::Key_unknown || keys[0].key() == Qt::Key(0))
        return u"Plasma doesn't know this key."_s;
    if (keys.count() > 1)
        return u"Only keys pressed together can be used."_s;
    const Qt::Key key = keys[0].key();
    const Qt::KeyboardModifiers held = keys[0].keyboardModifiers() & ~Qt::KeypadModifier;
    const QString text = textOf(keys);
    if (key == Qt::Key_Meta || key == Qt::Key_Super_L || key == Qt::Key_Super_R)
        return held & ~Qt::MetaModifier ? text + u" is held down for other shortcuts. Add another key."_s : QString();
    static const QList<Qt::Key> modifiers{Qt::Key_Shift, Qt::Key_Control, Qt::Key_Alt, Qt::Key_AltGr, Qt::Key_Hyper_L, Qt::Key_Hyper_R, Qt::Key_CapsLock, Qt::Key_NumLock, Qt::Key_ScrollLock};
    if (modifiers.contains(key))
        return text + u" is held down for other shortcuts. Add another key."_s;
    if (held & Qt::GroupSwitchModifier)
        return u"AltGr types characters."_s;
    if (held == (Qt::ControlModifier | Qt::AltModifier) && key >= Qt::Key_F1 && key <= Qt::Key_F12)
        return text + u" switches to a text console before Plasma sees it."_s;
    if (!(held & ~Qt::ShiftModifier)) {
        static const QList<Qt::Key> writing{Qt::Key_Escape, Qt::Key_Tab, Qt::Key_Backtab, Qt::Key_Backspace, Qt::Key_Return, Qt::Key_Enter, Qt::Key_Insert, Qt::Key_Delete, Qt::Key_Home, Qt::Key_End, Qt::Key_Left, Qt::Key_Right, Qt::Key_Up, Qt::Key_Down, Qt::Key_PageUp, Qt::Key_PageDown, Qt::Key_Clear};
        if (key < Qt::Key_Escape || writing.contains(key))
            return text + u" is needed for typing. Hold Meta, Ctrl or Alt with it."_s;
    }
    return {};
}

QString ShortcutList::commonUse(const QKeySequence &keys)
{
    static const QList<std::pair<QKeySequence::StandardKey, QString>> uses{{QKeySequence::Copy, u"copies"_s},          {QKeySequence::Cut, u"cuts"_s},         {QKeySequence::Paste, u"pastes"_s},     {QKeySequence::Undo, u"undoes"_s},
                                                                           {QKeySequence::Redo, u"redoes"_s},          {QKeySequence::SelectAll, u"selects everything"_s}, {QKeySequence::Save, u"saves"_s}, {QKeySequence::Open, u"opens a file"_s},
                                                                           {QKeySequence::New, u"makes a new one"_s},  {QKeySequence::AddTab, u"opens a tab"_s}, {QKeySequence::Close, u"closes"_s},     {QKeySequence::Quit, u"quits"_s},
                                                                           {QKeySequence::Print, u"prints"_s},         {QKeySequence::Find, u"finds"_s},       {QKeySequence::Refresh, u"loads again"_s}, {QKeySequence::HelpContents, u"opens the help"_s}};
    for (const auto &[standard, does] : uses)
        if (QKeySequence::keyBindings(standard).contains(keys))
            return does;
    return {};
}

void ShortcutList::take(const QString &id, int index, const QKeySequence &pressed)
{
    setProblem({});
    const Row *one = row(id);
    if (!one)
        return;
    if (const QString why = refusal(pressed); !why.isEmpty())
        return setProblem(why);
    Keys keys = one->keys;
    if (keys.contains(pressed)) {
        if (keys.value(index) != pressed)
            setProblem(u"It has %1 already."_s.arg(textOf(pressed)));
        return;
    }
    if (index >= 0 && index < keys.size())
        keys[index] = pressed;
    else
        keys << pressed;
    change(id, keys, u"%1 is now on %2"_s.arg(one->action[KGlobalAccel::ActionFriendly], textOf(pressed)));
}

void ShortcutList::removeKeys(const QString &id, int index)
{
    setProblem({});
    const Row *one = row(id);
    if (!one || index < 0 || index >= one->keys.size())
        return;
    Keys keys = one->keys;
    const QString gone = textOf(keys.takeAt(index));
    change(id, keys, u"%1 no longer has %2"_s.arg(one->action[KGlobalAccel::ActionFriendly], gone));
}

void ShortcutList::reset(const QString &id)
{
    setProblem({});
    if (const Row *one = row(id); one && one->keys != one->defaults)
        change(id, one->defaults, u"%1 has its first keys again"_s.arg(one->action[KGlobalAccel::ActionFriendly]));
}

void ShortcutList::change(const QString &id, const Keys &keys, const QString &text, const QStringList &agreed, bool sure)
{
    const Row *one = row(id);
    if (!one)
        return;
    // As they are now, which the list may not know yet.
    Keys had;
    if (!keysOf(one->action, &had))
        return setProblem(u"Plasma's shortcut service doesn't answer."_s);
    // Changed elsewhere, or keys pressed one after the other, of which the list only knows the first: what is
    // written from here would lose some.
    if (had != one->keys) {
        load();
        return setProblem(u"It has other keys than the list showed, so nothing was changed. Try again, or change it in System Settings."_s);
    }
    struct Holder {
        QString id;
        Step before, after;
        QString text;
    };
    QList<Holder> holders;
    QStringList common;
    for (const QKeySequence &key : keys) {
        if (had.contains(key))
            continue;
        if (const QString does = commonUse(key); !does.isEmpty())
            common << u"%1 %2 in most apps, which wouldn't get it any more."_s.arg(textOf(key), does);
        const auto found = KGlobalAccel::globalShortcutsByKey(key);
        for (const KGlobalShortcutInfo &other : found) {
            const QString otherId = idOf(other.componentUniqueName(), other.uniqueName());
            if (otherId == id)
                continue;
            auto holder = std::find_if(holders.begin(), holders.end(), [&otherId](const Holder &known) { return known.id == otherId; });
            if (holder == holders.end()) {
                Step step{{other.componentUniqueName(), other.uniqueName(), other.componentFriendlyName(), other.friendlyName()}, {}};
                if (!keysOf(step.action, &step.keys))
                    return setProblem(u"Plasma's shortcut service doesn't answer."_s);
                holders << Holder{otherId, step, step, {}};
                holder = holders.end() - 1;
            }
            holder->after.keys.removeAll(key);
            holder->text = u"%1 is “%2” in %3."_s.arg(textOf(key), other.friendlyName(), other.componentFriendlyName());
        }
    }
    const bool known = std::all_of(holders.begin(), holders.end(), [&agreed](const Holder &one) { return agreed.contains(one.id); });
    if (!known || (!common.isEmpty() && !sure)) {
        QStringList lines, ids;
        for (const Holder &holder : std::as_const(holders)) {
            lines << holder.text + (holder.after.keys.isEmpty() ? u" It would be left without keys."_s : u" It keeps %1."_s.arg(listed(tidy(holder.after.keys), QKeySequence::NativeText).join(u" and "_s)));
            ids << holder.id;
        }
        m_asked = {id, keys, text, ids};
        setQuestion({{u"id"_s, id}, {u"text"_s, (lines + common).join(u'\n')}});
        return;
    }
    QList<Step> steps, back{Step{one->action, had}};
    for (const Holder &holder : std::as_const(holders)) {
        steps << holder.after;
        back << holder.before;
    }
    steps << Step{one->action, keys};
    if (apply(steps))
        setChange(text, back);
}

void ShortcutList::answer(bool yes)
{
    if (m_question.isEmpty())
        return;
    const auto asked = std::exchange(m_asked, {});
    setQuestion({});
    if (yes)
        change(asked.id, asked.keys, asked.text, asked.agreed, true);
}

void ShortcutList::undo()
{
    if (m_back.isEmpty())
        return;
    setProblem({});
    const QList<Step> back = std::exchange(m_back, {});
    m_changeText.clear();
    Q_EMIT changeTextChanged();
    apply(back);
}

bool ShortcutList::apply(const QList<Step> &steps)
{
    QList<Step> before;
    bool fine = true;
    for (const Step &step : steps) {
        Step was{step.action, {}};
        fine = keysOf(step.action, &was.keys);
        if (!fine)
            break;
        before.prepend(was);
        Keys now;
        fine = setKeys(step.action, step.keys) && keysOf(step.action, &now) && tidy(now) == tidy(step.keys);
        if (!fine)
            break;
    }
    if (!fine) {
        for (const Step &step : std::as_const(before))
            setKeys(step.action, step.keys);
        setProblem(u"Plasma didn't take the change, so nothing was changed."_s);
    }
    load();
    return fine;
}

bool ShortcutList::keysOf(const QStringList &action, Keys *keys)
{
    const QDBusReply<Keys> reply = QDBusConnection::sessionBus().call(service(u"shortcutKeys"_s, {action}), QDBus::Block, kAtOnce);
    if (reply.isValid())
        *keys = tidy(reply.value());
    return reply.isValid();
}

bool ShortcutList::setKeys(const QStringList &action, const Keys &keys)
{
    return QDBusConnection::sessionBus().call(service(u"setForeignShortcutKeys"_s, {action, QVariant::fromValue(keys)}), QDBus::Block, kAtOnce).type() == QDBusMessage::ReplyMessage;
}

void ShortcutList::setQuestion(const QVariantMap &question)
{
    if (question == m_question)
        return;
    m_question = question;
    Q_EMIT questionChanged();
}

void ShortcutList::setProblem(const QString &problem)
{
    if (problem == m_problem)
        return;
    m_problem = problem;
    Q_EMIT problemChanged();
}

void ShortcutList::setChange(const QString &text, const QList<Step> &back)
{
    m_back = back;
    m_changeText = text;
    Q_EMIT changeTextChanged();
}

#include "appsearch.h"

#include <KConfigGroup>
#include <KDesktopFile>
#include <KFileUtils>
#include <KConfig>
#include <KIO/ApplicationLauncherJob>
#include <KIO/OpenFileManagerWindowJob>
#include <KIO/OpenUrlJob>
#include <KRunner/AbstractRunner>
#include <KRunner/Action>
#include <KRunner/QueryMatch>
#include <KRunner/ResultsModel>
#include <KRunner/RunnerManager>
#include <KService>
#include <KSharedConfig>
#include <KWaylandExtras>
#include <KWindowSystem>
#include <PlasmaActivities/ResourceInstance>
#include <PlasmaActivities/Stats/Query>
#include <PlasmaActivities/Stats/ResultSet>
#include <PlasmaActivities/Stats/Terms>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusVariant>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <algorithm>

namespace
{
constexpr int kFrequent = 12;
// More than fits is only more to draw.
constexpr int kMostResults = 60;
constexpr int kMostDocuments = 5;
constexpr int kMostRecent = 5;
constexpr int kMostFiles = 8;
// How long only loose matches wait for a better one, in ms from the last letter.
constexpr int kHold = 400;
// The same for anything while there is no word from the apps: KRunner tells after 200.
constexpr int kApps = 250;
// How long the search waits for all the runners, and the recent ones for all the apps, in ms.
constexpr int kPatience = 800;
constexpr int kRecentPatience = 400;
const QLatin1String kScheme("applications:");
// Waldrich Markdown's results, whose key is this and the document's path.
const QLatin1String kDocument("waldrich-markdown:");
// Waldrich Games', this and its key.
const QLatin1String kGame("waldrich-games:");
// Something recent: this, the app and its id there.
const QLatin1String kRecent("recent:");
// A file or folder of FileFinder: this and its path. Not "file:", which Baloo's begin with.
const QLatin1String kFile("home-file:");
const QLatin1String kShell("krunner_shell");
// One of the island's own.
const QLatin1String kOwn("island:");

KService::Ptr markdown()
{
    return KService::serviceByDesktopName(QStringLiteral("lu.waldrich.Markdown"));
}

bool isApp(const QString &runner) { return runner == QLatin1String("krunner_services") || runner == QLatin1String("krunner_systemsettings"); }

// The app is one of KRunner's sources by itself. Turned off there, it isn't to be found here either.
bool answers(const QString &app)
{
    return !QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("krunner/dbusplugins/") + app + QStringLiteral(".desktop")).isEmpty();
}
}

AppSearch::AppSearch(QObject *parent)
    : QObject(parent)
{
    // The runners answer one after the other, each with several changes to the model.
    m_reading.setSingleShot(true);
    m_reading.setInterval(15);
    connect(&m_reading, &QTimer::timeout, this, &AppSearch::read);
    connect(&m_finder, &FileFinder::changed, this, [this] {
        read();
        if (!m_finder.looking()) {
            Q_EMIT queryingChanged();
            Q_EMIT noteChanged();
        }
    });
    m_holding.setSingleShot(true);
    connect(&m_holding, &QTimer::timeout, this, &AppSearch::read);
    m_patience.setSingleShot(true);
    m_patience.setInterval(kPatience);
    connect(&m_patience, &QTimer::timeout, this, [this] {
        if (!m_model->querying())
            return;
        read();
        Q_EMIT queryingChanged();
    });
}

AppSearch::~AppSearch() = default;

void AppSearch::prepare()
{
    if (!m_model) {
        m_model = new KRunner::ResultsModel(this);
        // KRunner's own setting for what comes first, and its default.
        const KConfigGroup first = KSharedConfig::openConfig(QStringLiteral("krunnerrc"))->group(QStringLiteral("Plugins")).group(QStringLiteral("Favorites"));
        m_model->setFavoriteIds(first.readEntry("plugins", QStringList{QStringLiteral("krunner_services"), QStringLiteral("krunner_systemsettings")}));
        const auto later = [this] {
            m_fresh = true;
            if (!m_reading.isActive())
                m_reading.start();
        };
        connect(m_model, &QAbstractItemModel::modelReset, this, later);
        connect(m_model, &QAbstractItemModel::layoutChanged, this, later);
        connect(m_model, &QAbstractItemModel::rowsInserted, this, later);
        connect(m_model, &QAbstractItemModel::rowsRemoved, this, later);
        connect(m_model, &QAbstractItemModel::rowsMoved, this, later);
        connect(m_model, &QAbstractItemModel::dataChanged, this, later);
        connect(m_model, &KRunner::ResultsModel::queryingChanged, this, [this] {
            // What was found last must be there before anyone hears that the search is over.
            if (!m_model->querying()) {
                m_fresh = true;
                read();
            }
            Q_EMIT queryingChanged();
        });
        connect(m_model, &KRunner::ResultsModel::queryStringChangeRequested, this, &AppSearch::queryRequested);
    } else if (m_loaded) {
        m_model->runnerManager()->reloadConfiguration(); // with the apps installed since
    }
    askRecent();
    askIndex();

    using namespace KActivities::Stats;
    using namespace KActivities::Stats::Terms;
    // More than are shown, as some may be gone by now.
    const ResultSet used(UsedResources | HighScoredFirst | Agent::any() | Type::any() | Activity::any() | Url::startsWith(kScheme) | Limit(3 * kFrequent));
    QStringList ids;
    for (const auto &result : used)
        ids << result.resource().mid(kScheme.size());
    const QVariantList frequent = apps(ids, kFrequent);
    if (frequent != m_frequent) {
        m_frequent = frequent;
        Q_EMIT frequentChanged();
    }

    m_documents.clear();
    if (markdown() && !answers(QStringLiteral("lu.waldrich.Markdown")))
        m_documents = QSettings(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/waldrich-markdown/waldrich-markdown.conf"), QSettings::IniFormat)
                          .value(QStringLiteral("recent"))
                          .toStringList();
    m_gamesAnswer = answers(QStringLiteral("lu.waldrich.Games"));
}

void AppSearch::setRecent(const QVariantList &recent)
{
    if (recent == m_recent)
        return;
    m_recent = recent;
    Q_EMIT recentChanged();
}

void AppSearch::askRecent()
{
    const int round = ++m_round;
    m_waiting = 0;
    m_coming.clear();
    if (!m_recents)
        return setRecent({});
    const auto config = KSharedConfig::openConfig(QStringLiteral("krunnerrc"));
    config->reparseConfiguration();
    const KConfigGroup chosen = config->group(QStringLiteral("Plugins"));
    const QStringList files = KFileUtils::findAllUniqueFiles(QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, QStringLiteral("krunner/dbusplugins"), QStandardPaths::LocateDirectory), {QStringLiteral("*.desktop")});
    for (const QString &file : files) {
        const KDesktopFile desktop(file);
        const KConfigGroup app = desktop.desktopGroup();
        const QString id = app.readEntry("X-KDE-PluginInfo-Name");
        // As KRunner decides it.
        if (!app.readEntry("X-Waldrich-Recent", false) || !chosen.readEntry(id + QStringLiteral("Enabled"), app.readEntry("X-KDE-PluginInfo-EnabledByDefault", false)))
            continue;
        const QString service = app.readEntry("X-Plasma-DBusRunner-Service"), path = app.readEntry("X-Plasma-DBusRunner-Path", QStringLiteral("/runner")), name = desktop.readName();
        auto message = QDBusMessage::createMethodCall(service, path, QStringLiteral("lu.waldrich.App1"), QStringLiteral("Recent"));
        message << kMostRecent;
        ++m_waiting;
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, kRecentPatience), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, round, id, service, path, name] {
            watcher->deleteLater();
            if (round != m_round)
                return;
            const QDBusMessage reply = watcher->reply();
            if (reply.type() == QDBusMessage::ReplyMessage && reply.signature() == QLatin1String("a(ssssx)")) {
                const auto rows = reply.arguments().at(0).value<QDBusArgument>();
                rows.beginArray();
                for (int i = 0; i < kMostRecent && !rows.atEnd(); ++i) {
                    QString key, title, subtitle, icon;
                    qlonglong time = 0;
                    rows.beginStructure();
                    rows >> key >> title >> subtitle >> icon >> time;
                    rows.endStructure();
                    m_coming << QVariantMap{
                        {QStringLiteral("key"), QString(kRecent + id + QLatin1Char(':') + key)},
                        {QStringLiteral("runner"), id},
                        {QStringLiteral("title"), title},
                        {QStringLiteral("subtitle"), subtitle},
                        {QStringLiteral("category"), name},
                        {QStringLiteral("icon"), icon},
                        {QStringLiteral("actions"), QVariantList()},
                        {QStringLiteral("time"), time},
                        {QStringLiteral("service"), service},
                        {QStringLiteral("path"), path},
                        {QStringLiteral("id"), key},
                    };
                }
            }
            // Together, so that nothing moves under the pointer.
            if (--m_waiting > 0)
                return;
            std::stable_sort(m_coming.begin(), m_coming.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value(QStringLiteral("time")).toLongLong() > b.toMap().value(QStringLiteral("time")).toLongLong(); });
            setRecent(m_coming.first(qMin<qsizetype>(kMostRecent, m_coming.size())));
        });
    }
    if (m_waiting == 0)
        setRecent({});
}

QVariantList AppSearch::owned(const QVariantList &own, const QString &query)
{
    QVariantList list;
    const QStringList words = plain(query).split(QLatin1Char(' '), Qt::SkipEmptyParts);
    if (query.trimmed().size() < 3)
        return list;
    for (const QVariant &value : own) {
        const QVariantMap one = value.toMap();
        const QString title = one.value(QStringLiteral("title")).toString();
        if (!begins(plain(title + QLatin1Char(' ') + one.value(QStringLiteral("words")).toString()), words))
            continue;
        list << QVariantMap{
            {QStringLiteral("key"), QString(kOwn + one.value(QStringLiteral("key")).toString())},
            {QStringLiteral("runner"), QStringLiteral("island")},
            {QStringLiteral("title"), title},
            {QStringLiteral("subtitle"), one.value(QStringLiteral("subtitle"))},
            {QStringLiteral("category"), QStringLiteral("Island")},
            {QStringLiteral("icon"), one.value(QStringLiteral("icon"))},
            {QStringLiteral("actions"), QVariantList()},
        };
    }
    return list;
}

QVariantList AppSearch::games(const QVariantList &recent, const QString &query)
{
    QVariantList list;
    const QStringList words = query.simplified().split(QLatin1Char(' '), Qt::SkipEmptyParts);
    if (query.trimmed().size() < 2)
        return list;
    for (const QVariant &one : recent) {
        const QVariantMap game = one.toMap();
        const QString name = game.value(QStringLiteral("name")).toString();
        if (name.isEmpty() || !std::all_of(words.begin(), words.end(), [&name](const QString &word) { return name.contains(word, Qt::CaseInsensitive); }))
            continue;
        list << QVariantMap{
            {QStringLiteral("key"), QString(kGame + game.value(QStringLiteral("key")).toString())},
            {QStringLiteral("runner"), QStringLiteral("waldrich-games")},
            {QStringLiteral("title"), name},
            {QStringLiteral("subtitle"), QStringLiteral("Play")},
            {QStringLiteral("category"), QStringLiteral("Waldrich Games")},
            {QStringLiteral("icon"), QStringLiteral("lu.waldrich.Games")},
            {QStringLiteral("actions"), QVariantList()},
        };
    }
    return list;
}

QVariantList AppSearch::documents(const QStringList &paths, const QString &query, int most)
{
    QVariantList list;
    const QStringList words = query.simplified().split(QLatin1Char(' '), Qt::SkipEmptyParts);
    if (query.trimmed().size() < 2)
        return list;
    for (const QString &path : paths) {
        // Only its text: asking the disk whether it's there could wait on a network folder that's gone.
        const QFileInfo file(path);
        const QString folder = file.path();
        const QString text = file.fileName() + QLatin1Char('\n') + folder.section(QLatin1Char('/'), -1);
        if (!file.isAbsolute() || !std::all_of(words.begin(), words.end(), [&text](const QString &word) { return text.contains(word, Qt::CaseInsensitive); }))
            continue;
        const QString home = QDir::homePath();
        list << QVariantMap{
            {QStringLiteral("key"), QString(kDocument + path)},
            {QStringLiteral("runner"), QStringLiteral("waldrich-markdown")},
            {QStringLiteral("title"), file.fileName()},
            {QStringLiteral("subtitle"), folder == home || folder.startsWith(home + QLatin1Char('/')) ? QLatin1Char('~') + folder.mid(home.size()) : folder},
            {QStringLiteral("category"), QStringLiteral("Waldrich Markdown")},
            {QStringLiteral("icon"), QStringLiteral("lu.waldrich.Markdown")},
            {QStringLiteral("actions"), QVariantList()},
        };
        if (list.size() == most)
            break;
    }
    return list;
}

QString AppSearch::plain(const QString &text)
{
    QString out;
    out.reserve(text.size());
    if (std::all_of(text.begin(), text.end(), [](QChar c) { return c.unicode() < 128; }))
        return text.toLower();
    for (const QChar c : text.normalized(QString::NormalizationForm_KD))
        if (c.category() != QChar::Mark_NonSpacing)
            out += c.toCaseFolded();
    return out;
}

bool AppSearch::begins(const QString &text, const QStringList &words)
{
    return !words.isEmpty() && std::all_of(words.begin(), words.end(), [&text](const QString &word) {
        for (qsizetype at = text.indexOf(word); at >= 0; at = text.indexOf(word, at + 1))
            if (at == 0 || !text[at - 1].isLetterOrNumber())
                return true;
        return false;
    });
}

bool AppSearch::isCommand(const QString &query)
{
    // Not every program's name followed by words: "file manager" isn't one.
    static const QRegularExpression typed(QStringLiteral(R"(^\s*[\w./~+-]+(\s.*)?(\s-{1,2}\w|\s(~|\.{1,2})?/|[|&;<>$`])|^\s*(~|\.{0,2})/\S+\s)"));
    return typed.match(query).hasMatch();
}

bool AppSearch::wantsRoot(const QString &query)
{
    static const QRegularExpression root(QStringLiteral(R"((^|[\s/;&|(`"'])(sudo|sudoedit|su|doas|pkexec|run0|kdesu|kdesudo|gksu|gksudo)($|[\s;&|)`"']))"));
    return root.match(query).hasMatch();
}

QVariantList AppSearch::ranked(const QVariantList &results, const QString &query)
{
    const QString typed = plain(query).simplified();
    const QStringList words = typed.split(QLatin1Char(' '), Qt::SkipEmptyParts);
    const bool command = isCommand(query);
    QList<std::pair<int, QVariantMap>> list;
    for (const QVariant &one : results) {
        QVariantMap result = one.toMap();
        const QString runner = result.value(QStringLiteral("runner")).toString(), title = plain(result.value(QStringLiteral("title")).toString());
        const bool app = isApp(runner);
        // An app is also known by what it is: "Web Browser".
        const bool close = begins(app ? title + QLatin1Char('\n') + plain(result.value(QStringLiteral("subtitle")).toString()) : title, words);
        const int place = runner == QLatin1String("krunner_webshortcuts") ? 8
            : runner == kShell                                             ? (command ? 0 : 7)
            : runner == QLatin1String("krunner_appstream")                 ? 6
            : runner == QLatin1String("calculator") || runner == QLatin1String("unitconverter") ? 0
            : title == typed                                               ? (app || runner == QLatin1String("island") ? 0 : 1)
            : close                                                        ? (app ? 2 : 3)
            : app                                                          ? 4
                                                                           : 5;
        result.insert(QStringLiteral("near"), place < 4);
        list << std::pair(place, result);
    }
    std::stable_sort(list.begin(), list.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
    QVariantList out;
    for (const auto &one : std::as_const(list))
        out << one.second;
    return out;
}

QVariantList AppSearch::settled(const QVariantList &shown, const QVariantList &results)
{
    QHash<QString, int> places;
    for (const QVariant &one : shown)
        places.insert(one.toMap().value(QStringLiteral("key")).toString(), places.size());
    QVariantList out = results;
    std::stable_sort(out.begin(), out.end(), [&](const QVariant &a, const QVariant &b) {
        const auto place = [&](const QVariant &one) { return places.value(one.toMap().value(QStringLiteral("key")).toString(), places.size()); };
        return place(a) < place(b);
    });
    return out;
}

void AppSearch::askIndex()
{
    const auto runners = KSharedConfig::openConfig(QStringLiteral("krunnerrc"));
    runners->reparseConfiguration();
    m_wantsFiles = runners->group(QStringLiteral("Plugins")).readEntry("baloosearchEnabled", true);
    const KConfig config(QStringLiteral("baloofilerc"));
    m_index = config.group(QStringLiteral("Basic Settings")).readEntry("Indexing-Enabled", true) ? Ready : Off;
    Q_EMIT noteChanged();
    if (m_index == Off)
        return;
    auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.baloo"), QStringLiteral("/scheduler"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    message << QStringLiteral("org.kde.baloo.scheduler") << QStringLiteral("state");
    message.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, kRecentPatience), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        const QDBusMessage reply = watcher->reply();
        // Baloo::IndexerState: the first run, looking for what it has missed, and starting.
        const int state = reply.type() == QDBusMessage::ReplyMessage ? reply.arguments().value(0).value<QDBusVariant>().variant().toInt() : -1;
        const auto index = state < 0 ? Off : QList{2, 7, 11}.contains(state) ? Building : Ready;
        if (index == m_index)
            return;
        m_index = index;
        findFiles();
        Q_EMIT noteChanged();
    });
}

void AppSearch::findFiles()
{
    if (!m_files || !m_wantsFiles || m_index == Ready || m_query.trimmed().size() < 2 || isCommand(m_query))
        return;
    // Left out of the index is left out here.
    const KConfig config(QStringLiteral("baloofilerc"));
    QStringList excluded = config.group(QStringLiteral("General")).readPathEntry("exclude folders", QStringList());
    for (QString &folder : excluded)
        folder = QDir::cleanPath(folder);
    m_finder.start(QDir::homePath(), excluded);
}

QString AppSearch::note() const
{
    if (wantsRoot(m_query))
        return QStringLiteral("Commands aren't run as root from here");
    if (!m_wantsFiles || m_index == Ready)
        return {};
    const QString why = m_index == Off ? QStringLiteral("The file index is off") : QStringLiteral("The file index is still being built");
    if (!m_files)
        return why + QStringLiteral(", so files aren't searched");
    return why + (m_finder.cut() ? QStringLiteral(": only the nearest folders were looked through") : QStringLiteral(": only names in your home folder are searched"));
}

QVariantList AppSearch::foundFiles() const
{
    QVariantList list;
    if (!m_files || !m_wantsFiles || m_index == Ready)
        return list;
    const QMimeDatabase types;
    const QString home = QDir::homePath();
    const auto found = m_finder.match(m_query, kMostFiles);
    for (const FileFinder::Entry &one : found) {
        const QString folder = one.path.section(QLatin1Char('/'), 0, -2);
        list << QVariantMap{
            {QStringLiteral("key"), QString(kFile + one.path)},
            {QStringLiteral("runner"), QStringLiteral("files")},
            {QStringLiteral("title"), one.path.section(QLatin1Char('/'), -1)},
            {QStringLiteral("subtitle"), QString(QLatin1Char('~') + folder.mid(home.size()))},
            {QStringLiteral("category"), m_index == Off ? QStringLiteral("Files and folders, without the index") : QStringLiteral("Files and folders, while the index is built")},
            // By name: nothing is opened to tell what it is.
            {QStringLiteral("icon"), one.folder ? QStringLiteral("folder") : types.mimeTypeForFile(one.path, QMimeDatabase::MatchExtension).iconName()},
            {QStringLiteral("actions"), QVariantList{QVariantMap{{QStringLiteral("text"), QStringLiteral("Open Containing Folder")}, {QStringLiteral("icon"), QStringLiteral("document-open-folder")}}}},
        };
    }
    return list;
}

QVariantList AppSearch::apps(const QStringList &ids, int most)
{
    QVariantList list;
    QStringList seen;
    for (const QString &id : ids) {
        const KService::Ptr service = KService::serviceByStorageId(id);
        if (!service || service->noDisplay() || service->exec().isEmpty() || seen.contains(service->storageId()))
            continue;
        seen << service->storageId();
        list << QVariantMap{{QStringLiteral("key"), service->storageId()}, {QStringLiteral("title"), service->name()}, {QStringLiteral("icon"), service->icon()}};
        if (list.size() == most)
            break;
    }
    return list;
}

QVariantList AppSearch::installed()
{
    QStringList ids;
    const KService::List services = KService::allServices();
    for (const KService::Ptr &service : services)
        if (service->isApplication() && service->showInCurrentDesktop())
            ids << service->storageId();
    return apps(ids, ids.size());
}

QString AppSearch::themeIcon(const QStringList &names)
{
    for (const QString &name : names)
        if (QIcon::hasThemeIcon(name))
            return name;
    return {};
}

void AppSearch::setQuery(const QString &query)
{
    if (query == m_query)
        return;
    const bool root = wantsRoot(m_query);
    m_query = query;
    if (wantsRoot(m_query) != root)
        Q_EMIT noteChanged();
    if (m_model) {
        const bool before = querying();
        m_since.start();
        m_fresh = false;
        m_patience.start();
        findFiles();
        m_model->setQueryString(query);
        m_loaded = m_loaded || !query.trimmed().isEmpty();
        // Again, as the first time it loads the runners.
        m_patience.start();
        if (querying() != before)
            Q_EMIT queryingChanged();
    }
    Q_EMIT queryChanged();
    if (query.trimmed().isEmpty())
        read();
}

bool AppSearch::querying() const
{
    return m_model && !m_query.trimmed().isEmpty() && ((m_model->querying() && m_patience.isActive()) || (m_finder.looking() && m_query.trimmed().size() > 1));
}

void AppSearch::read()
{
    m_reading.stop();
    m_holding.stop();
    QVariantList list;
    if (m_model && !m_query.trimmed().isEmpty()) {
        // Until then the model still holds what the letters before found.
        if (!m_fresh && m_model->rowCount() > 0)
            return;
        const bool root = wantsRoot(m_query);
        for (int row = 0; row < qMin(m_model->rowCount(), kMostResults); ++row) {
            const QModelIndex index = m_model->index(row, 0);
            const KRunner::QueryMatch match = m_model->getQueryMatch(index);
            const QString runner = match.runner() ? match.runner()->id() : QString();
            if (root && runner == kShell)
                continue;
            QVariantList actions;
            const auto matchActions = match.actions();
            for (const KRunner::Action &action : matchActions)
                actions << QVariantMap{{QStringLiteral("text"), action.text()}, {QStringLiteral("icon"), runner == kShell ? themeIcon({action.iconSource() + QStringLiteral("-symbolic"), action.iconSource()}) : action.iconSource()}};
            list << QVariantMap{
                {QStringLiteral("key"), match.id()},
                {QStringLiteral("runner"), runner},
                {QStringLiteral("title"), match.text()},
                {QStringLiteral("subtitle"), runner == kShell && match.subtext().isEmpty() ? QStringLiteral("Runs as a command") : match.subtext()},
                {QStringLiteral("category"), match.matchCategory()},
                {QStringLiteral("icon"), match.iconName().isEmpty() ? QVariant(match.icon()) : QVariant(match.iconName())},
                {QStringLiteral("actions"), actions},
            };
        }
        // Between two letters the model is empty for a moment; the list would blink, and what's quicker than
        // the apps would come before them.
        const bool more = querying(), early = more && m_shown != m_query;
        const auto wait = [this](int until) {
            const int left = until - int(m_since.elapsed());
            if (left > 0)
                m_holding.start(left);
            return left > 0;
        };
        if (early && list.isEmpty() && wait(kApps))
            return;
        // After the apps and settings that come first.
        const auto rest = std::find_if(list.cbegin(), list.cend(), [](const QVariant &result) { return !isApp(result.toMap().value(QStringLiteral("runner")).toString()); });
        const auto at = rest - list.cbegin();
        list = owned(m_own, m_query) + list.first(at) + (m_games && !m_gamesAnswer ? games(m_games->state().value(QStringLiteral("recent")).toList(), m_query) : QVariantList()) + documents(m_documents, m_query, kMostDocuments) + foundFiles() + list.sliced(at);
        list = ranked(list, m_query);
        // Only loose matches so far: a better one may be on its way.
        if (early && !list.isEmpty() && !list.first().toMap().value(QStringLiteral("near")).toBool() && wait(kHold))
            return;
        if (list.isEmpty() && more)
            return;
        if (m_shown == m_query)
            list = settled(m_results, list);
        m_shown = m_query;
    }
    if (list.isEmpty() && m_results.isEmpty())
        return;
    m_results = list;
    Q_EMIT resultsChanged();
}

// As KRunner's own D-Bus runner does it.
void AppSearch::openRecent(const QVariantMap &one)
{
    const auto send = [one](const QString &method, const QVariantList &arguments) {
        auto message = QDBusMessage::createMethodCall(one.value(QStringLiteral("service")).toString(), one.value(QStringLiteral("path")).toString(), QStringLiteral("org.kde.krunner1"), method);
        message.setArguments(arguments);
        QDBusConnection::sessionBus().send(message);
    };
    const auto open = [one, send] { send(QStringLiteral("Run"), {one.value(QStringLiteral("id")), QString()}); };
    if (!KWindowSystem::isPlatformWayland() || !qGuiApp->focusWindow())
        return open();
    KWaylandExtras::xdgActivationToken(qGuiApp->focusWindow(), {}).then(this, [send, open](const QString &token) {
        if (!token.isEmpty())
            send(QStringLiteral("SetActivationToken"), {token});
        open();
    });
}

void AppSearch::run(const QString &key, int action)
{
    if (!m_model)
        return;
    if (key.startsWith(kDocument)) {
        if (const KService::Ptr service = markdown()) {
            auto *job = new KIO::ApplicationLauncherJob(service);
            job->setUrls({QUrl::fromLocalFile(key.mid(kDocument.size()))});
            job->start();
        }
        return;
    }
    if (key.startsWith(kOwn)) {
        Q_EMIT ownChosen(key.mid(kOwn.size()));
        return;
    }
    if (key.startsWith(kFile)) {
        const QUrl url = QUrl::fromLocalFile(key.mid(kFile.size()));
        if (action >= 0)
            KIO::highlightInFileManager({url});
        else
            // A program found this way isn't started: that's for apps and commands.
            (new KIO::OpenUrlJob(url))->start();
        return;
    }
    if (key.startsWith(kGame)) {
        if (m_games)
            m_games->start(key.mid(kGame.size()));
        return;
    }
    if (key.startsWith(kRecent)) {
        for (const QVariant &one : std::as_const(m_recent))
            if (one.toMap().value(QStringLiteral("key")) == key)
                openRecent(one.toMap());
        return;
    }
    for (int row = 0; row < m_model->rowCount(); ++row) {
        const QModelIndex index = m_model->index(row, 0);
        if (m_model->getQueryMatch(index).id() != key)
            continue;
        if (action >= 0)
            m_model->runAction(index, action);
        else
            m_model->run(index);
        return;
    }
}

void AppSearch::launch(const QString &key)
{
    const KService::Ptr service = KService::serviceByStorageId(key);
    if (!service)
        return;
    // Counted like an app started from Plasma's own menu.
    KActivities::ResourceInstance::notifyAccessed(QUrl(kScheme + service->storageId()), QStringLiteral("org.kde.krunner"));
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->start();
}

void AppSearch::clear()
{
    setQuery(QString());
    if (m_model)
        m_model->clear();
    m_finder.clear();
    m_shown.clear();
    ++m_round;
    setRecent({});
}

void AppSearch::openSettings()
{
    if (const KService::Ptr page = KService::serviceByDesktopName(QStringLiteral("kcm_krunnersettings")))
        (new KIO::ApplicationLauncherJob(page))->start();
}

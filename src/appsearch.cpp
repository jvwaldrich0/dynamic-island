#include "appsearch.h"

#include <KConfigGroup>
#include <KDesktopFile>
#include <KFileUtils>
#include <KIO/ApplicationLauncherJob>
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
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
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

KService::Ptr markdown()
{
    return KService::serviceByDesktopName(QStringLiteral("lu.waldrich.Markdown"));
}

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
            if (!m_model->querying())
                read();
            Q_EMIT queryingChanged();
        });
        connect(m_model, &KRunner::ResultsModel::queryStringChangeRequested, this, &AppSearch::queryRequested);
    } else if (m_loaded) {
        m_model->runnerManager()->reloadConfiguration(); // with the apps installed since
    }
    askRecent();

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
    m_query = query;
    if (m_model) {
        const bool before = querying();
        m_patience.start();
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
    return m_model && m_model->querying() && m_patience.isActive() && !m_query.trimmed().isEmpty();
}

void AppSearch::read()
{
    m_reading.stop();
    QVariantList list;
    if (m_model && !m_query.trimmed().isEmpty()) {
        for (int row = 0; row < qMin(m_model->rowCount(), kMostResults); ++row) {
            const QModelIndex index = m_model->index(row, 0);
            const KRunner::QueryMatch match = m_model->getQueryMatch(index);
            QVariantList actions;
            const auto matchActions = match.actions();
            for (const KRunner::Action &action : matchActions)
                actions << QVariantMap{{QStringLiteral("text"), action.text()}, {QStringLiteral("icon"), action.iconSource()}};
            list << QVariantMap{
                {QStringLiteral("key"), match.id()},
                {QStringLiteral("runner"), match.runner() ? match.runner()->id() : QString()},
                {QStringLiteral("title"), match.text()},
                {QStringLiteral("subtitle"), match.subtext()},
                {QStringLiteral("category"), match.matchCategory()},
                {QStringLiteral("icon"), match.iconName().isEmpty() ? QVariant(match.icon()) : QVariant(match.iconName())},
                {QStringLiteral("actions"), actions},
            };
        }
        // Between two letters the model is empty for a moment; the list would blink.
        if (list.isEmpty() && querying())
            return;
        // After the apps and settings that come first.
        const auto rest = std::find_if(list.cbegin(), list.cend(), [](const QVariant &result) {
            const QString runner = result.toMap().value(QStringLiteral("runner")).toString();
            return runner != QLatin1String("krunner_services") && runner != QLatin1String("krunner_systemsettings");
        });
        const auto at = rest - list.cbegin();
        list = list.first(at) + (m_games && !m_gamesAnswer ? games(m_games->state().value(QStringLiteral("recent")).toList(), m_query) : QVariantList()) + documents(m_documents, m_query, kMostDocuments) + list.sliced(at);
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
    ++m_round;
    setRecent({});
}

void AppSearch::openSettings()
{
    if (const KService::Ptr page = KService::serviceByDesktopName(QStringLiteral("kcm_krunnersettings")))
        (new KIO::ApplicationLauncherJob(page))->start();
}

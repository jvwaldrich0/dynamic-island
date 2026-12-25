#include "appsearch.h"

#include <KConfigGroup>
#include <KIO/ApplicationLauncherJob>
#include <KRunner/AbstractRunner>
#include <KRunner/Action>
#include <KRunner/QueryMatch>
#include <KRunner/ResultsModel>
#include <KService>
#include <KSharedConfig>
#include <PlasmaActivities/ResourceInstance>
#include <PlasmaActivities/Stats/Query>
#include <PlasmaActivities/Stats/ResultSet>
#include <PlasmaActivities/Stats/Terms>
#include <QDir>
#include <QFileInfo>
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
constexpr int kMostPeople = 5;
const QLatin1String kScheme("applications:");
// Vitro Markdown's results, whose key is this and the document's path.
const QLatin1String kDocument("vitro-markdown:");
// The same of Vitro Contacts, with the number that the person has there.
const QLatin1String kPerson("vitro-contacts:");
// Vitro Games', this and its key.
const QLatin1String kGame("vitro-games:");

KService::Ptr markdown()
{
    return KService::serviceByDesktopName(QStringLiteral("io.github.jvwaldrich0.VitroMarkdown"));
}
}

AppSearch::AppSearch(QObject *parent)
    : QObject(parent)
{
    // The runners answer one after the other, each with several changes to the model.
    m_reading.setSingleShot(true);
    m_reading.setInterval(15);
    connect(&m_reading, &QTimer::timeout, this, &AppSearch::read);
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
    }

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
    if (markdown())
        m_documents = QSettings(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/vitro-markdown/vitro-markdown.conf"), QSettings::IniFormat)
                          .value(QStringLiteral("recent"))
                          .toStringList();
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
            {QStringLiteral("runner"), QStringLiteral("vitro-games")},
            {QStringLiteral("title"), name},
            {QStringLiteral("subtitle"), QStringLiteral("Play")},
            {QStringLiteral("category"), QStringLiteral("Vitro Games")},
            {QStringLiteral("icon"), QStringLiteral("io.github.jvwaldrich0.VitroGames")},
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
            {QStringLiteral("runner"), QStringLiteral("vitro-markdown")},
            {QStringLiteral("title"), file.fileName()},
            {QStringLiteral("subtitle"), folder == home || folder.startsWith(home + QLatin1Char('/')) ? QLatin1Char('~') + folder.mid(home.size()) : folder},
            {QStringLiteral("category"), QStringLiteral("Vitro Markdown")},
            {QStringLiteral("icon"), QStringLiteral("io.github.jvwaldrich0.VitroMarkdown")},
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

void AppSearch::setContacts(ContactsLink *contacts)
{
    if (m_contacts)
        disconnect(m_contacts, nullptr, this, nullptr);
    m_contacts = contacts;
    if (contacts)
        connect(contacts, &ContactsLink::found, this, [this](const QString &query, const QVariantList &people) {
            if (query != m_query)
                return; // of letters ago
            m_people = people;
            m_peopleOf = query;
            read();
        });
}

void AppSearch::setQuery(const QString &query)
{
    if (query == m_query)
        return;
    m_query = query;
    if (m_model)
        m_model->setQueryString(query);
    if (m_model && m_contacts && query.trimmed().size() > 1)
        m_contacts->find(query, kMostPeople);
    Q_EMIT queryChanged();
    if (query.trimmed().isEmpty())
        read();
}

bool AppSearch::querying() const
{
    return m_model && m_model->querying();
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
        const QVariantList people = m_peopleOf == m_query ? m_people : QVariantList();
        // Between two letters the model is empty for a moment; the list would blink. People don't wait for
        // the runners when nothing else is on show.
        const bool others = std::any_of(m_results.cbegin(), m_results.cend(), [](const QVariant &result) { return !result.toMap().value(QStringLiteral("key")).toString().startsWith(kPerson); });
        if (list.isEmpty() && m_model->querying() && (people.isEmpty() || others))
            return;
        // After the apps and settings that come first.
        const auto rest = std::find_if(list.cbegin(), list.cend(), [](const QVariant &result) {
            const QString runner = result.toMap().value(QStringLiteral("runner")).toString();
            return runner != QLatin1String("krunner_services") && runner != QLatin1String("krunner_systemsettings");
        });
        const auto at = rest - list.cbegin();
        list = list.first(at) + people + (m_games ? games(m_games->state().value(QStringLiteral("recent")).toList(), m_query) : QVariantList()) + documents(m_documents, m_query, kMostDocuments) + list.sliced(at);
    }
    if (list.isEmpty() && m_results.isEmpty())
        return;
    m_results = list;
    Q_EMIT resultsChanged();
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
    if (key.startsWith(kPerson)) {
        for (const QVariant &one : std::as_const(m_people)) {
            const QVariantMap person = one.toMap();
            if (person.value(QStringLiteral("key")).toString() != key)
                continue;
            if (action >= 0)
                Q_EMIT copyRequested(person.value(QStringLiteral("actions")).toList().value(action).toMap().value(QStringLiteral("copy")).toString());
            else if (m_contacts)
                m_contacts->show(key.mid(kPerson.size()).toLongLong());
            return;
        }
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
}

void AppSearch::openSettings()
{
    if (const KService::Ptr page = KService::serviceByDesktopName(QStringLiteral("kcm_krunnersettings")))
        (new KIO::ApplicationLauncherJob(page))->start();
}

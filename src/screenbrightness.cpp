#include "screenbrightness.h"

#include <QDBusConnection>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QGuiApplication>
#include <QRegularExpression>
#include <QScreen>
#include <QStandardPaths>
#include <memory>

namespace
{
const QString kService = QStringLiteral("org.kde.ScreenBrightness");
const QString kPath = QStringLiteral("/org/kde/ScreenBrightness");
const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
constexpr int kTries = 4;
// Plasma's own box for the change isn't needed: it's made here.
constexpr uint kNoIndicator = 1;

void ask(QObject *context, const QDBusMessage &message, std::function<void(const QDBusMessage &)> done)
{
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 5000), context);
    QObject::connect(watch, &QDBusPendingCallWatcher::finished, context, [watch, done] {
        watch->deleteLater();
        done(watch->reply());
    });
}
}

ScreenBrightness::ScreenBrightness(const QString &tool, QObject *parent)
    : QObject(parent)
    , m_tool(tool.isEmpty() ? QStandardPaths::findExecutable(QStringLiteral("ddcutil")) : tool)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kService, QStringLiteral("BrightnessChanged"), this, SLOT(onBrightnessChanged(QString, int, QString, QString)));
    for (const char *signal : {"BrightnessRangeChanged", "DisplayAdded", "DisplayRemoved"})
        bus.connect(kService, kPath, kService, QString::fromLatin1(signal), this, SLOT(readPlasma()));
    auto *watcher = new QDBusServiceWatcher(kService, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, &ScreenBrightness::readPlasma);

    // A screen just plugged in takes a moment to answer, and Plasma one to find it.
    m_settle.setSingleShot(true);
    m_settle.setInterval(3000);
    connect(&m_settle, &QTimer::timeout, this, [this] {
        m_wantOutside |= m_enabled;
        readPlasma();
    });
    connect(qGuiApp, &QGuiApplication::screenAdded, this, &ScreenBrightness::screensChanged);
    connect(qGuiApp, &QGuiApplication::screenRemoved, this, &ScreenBrightness::screensChanged);
    readPlasma();
}

QList<ScreenBrightness::Found> ScreenBrightness::parseDetect(const QString &output)
{
    static const QRegularExpression busLine(QStringLiteral("/dev/i2c-(\\d+)"));
    QList<Found> out;
    bool usable = false;
    int bus = -1;
    const auto lines = output.split(QLatin1Char('\n'));
    for (const QString &line : lines) {
        // Each screen starts unindented: "Display 1", or "Invalid display" for one that can't be used.
        if (!line.isEmpty() && !line.at(0).isSpace()) {
            usable = line.startsWith(QLatin1String("Display "));
            bus = -1;
        } else if (usable && line.contains(QLatin1String("I2C bus:"))) {
            const auto m = busLine.match(line);
            bus = m.hasMatch() ? m.captured(1).toInt() : -1;
        } else if (usable && bus >= 0 && line.trimmed().startsWith(QLatin1String("Monitor:"))) {
            // Maker:model:serial.
            out.append({bus, line.mid(line.indexOf(QLatin1Char(':')) + 1).trimmed().section(QLatin1Char(':'), 1, 1)});
        }
    }
    return out;
}

std::pair<int, int> ScreenBrightness::parseValue(const QString &output)
{
    static const QRegularExpression answer(QStringLiteral("VCP 10 C (\\d+) (\\d+)"));
    const auto m = answer.match(output);
    return m.hasMatch() ? std::pair{m.captured(1).toInt(), m.captured(2).toInt()} : std::pair{-1, 0};
}

bool ScreenBrightness::isInternal(const QString &output)
{
    static const QRegularExpression own(QStringLiteral("^(eDP|LVDS|DSI)"), QRegularExpression::CaseInsensitiveOption);
    return own.match(output).hasMatch();
}

void ScreenBrightness::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    Q_EMIT enabledChanged();
    if (on)
        refresh();
}

QVariantList ScreenBrightness::displays() const
{
    QVariantList out;
    const auto all = m_plasma + m_outside;
    for (const Screen &s : all)
        out.append(QVariantMap{{QStringLiteral("id"), s.id}, {QStringLiteral("name"), s.name}, {QStringLiteral("internal"), s.internal}, {QStringLiteral("percent"), s.percent()}});
    return out;
}

int ScreenBrightness::missing() const
{
    int external = 0;
    const auto screens = QGuiApplication::screens();
    for (const QScreen *s : screens)
        external += !isInternal(s->name());
    for (const Screen &s : m_plasma)
        external -= !s.internal;
    return external;
}

void ScreenBrightness::screensChanged()
{
    m_detected = false;
    m_settle.start();
}

void ScreenBrightness::refresh()
{
    m_wantOutside = true;
    readPlasma();
}

void ScreenBrightness::readPlasma()
{
    const int round = ++m_round;
    auto finish = [this, round](const QList<Screen> &found) {
        if (round != m_round)
            return;
        // A laptop's own screen stays on Plasma's list while it's switched off or its lid is closed.
        const auto screens = QGuiApplication::screens();
        const bool ownOn = std::any_of(screens.begin(), screens.end(), [](const QScreen *s) { return isInternal(s->name()); });
        m_plasma.clear();
        for (const Screen &s : found) {
            if (s.max > 0 && (!s.internal || ownOn))
                m_plasma.append(s);
        }
        readOutside();
        Q_EMIT changed();
    };
    auto list = QDBusMessage::createMethodCall(kService, kPath, kProperties, QStringLiteral("Get"));
    list << kService << QStringLiteral("DisplaysDBusNames");
    ask(this, list, [this, finish](const QDBusMessage &reply) {
        const QStringList names = reply.type() == QDBusMessage::ReplyMessage ? reply.arguments().value(0).value<QDBusVariant>().variant().toStringList() : QStringList();
        if (names.isEmpty())
            return finish({});
        auto found = std::make_shared<QList<Screen>>(names.size());
        auto left = std::make_shared<int>(names.size());
        for (int i = 0; i < names.size(); ++i) {
            auto get = QDBusMessage::createMethodCall(kService, kPath + QLatin1Char('/') + names.at(i), kProperties, QStringLiteral("GetAll"));
            get << kService + QStringLiteral(".Display");
            ask(this, get, [=](const QDBusMessage &answer) {
                const auto p = qdbus_cast<QVariantMap>(answer.arguments().value(0));
                (*found)[i] = {names.at(i), p.value(QStringLiteral("Label")).toString(), p.value(QStringLiteral("IsInternal")).toBool(),
                               p.value(QStringLiteral("Brightness"), -1).toInt(), p.value(QStringLiteral("MaxBrightness")).toInt()};
                if (--*left == 0)
                    finish(*found);
            });
        }
    });
}

void ScreenBrightness::onBrightnessChanged(const QString &display, int value, const QString &client, const QString &)
{
    // The answer to a slider here arrives late, and would pull it back while it's dragged.
    if (client == QDBusConnection::sessionBus().baseService())
        return;
    for (Screen &s : m_plasma) {
        if (s.id == display && s.value != value) {
            s.value = value;
            Q_EMIT changed();
        }
    }
}

void ScreenBrightness::readOutside()
{
    if (m_tool.isEmpty() || missing() <= 0) {
        m_outside.clear();
        m_detected = false;
        return;
    }
    if (!m_wantOutside)
        return;
    m_wantOutside = false;
    if (!m_detected) {
        detect();
        return;
    }
    for (const Screen &s : std::as_const(m_outside))
        readValue(s.bus);
}

void ScreenBrightness::detect()
{
    m_detected = true;
    m_toRead.append([this] {
        run({QStringLiteral("detect"), QStringLiteral("--brief")}, [this](bool, const QString &output) {
            QStringList known;
            for (const Screen &s : std::as_const(m_plasma))
                known.append(s.name);
            m_outside.clear();
            const auto all = parseDetect(output);
            for (const Found &f : all) {
                // Plasma has this one. With two alike, it has only one of them.
                const auto same = std::find_if(known.begin(), known.end(), [&f](const QString &name) { return !f.model.isEmpty() && name.contains(f.model); });
                if (same != known.end()) {
                    known.erase(same);
                    continue;
                }
                Screen s;
                s.id = QStringLiteral("ddc-%1").arg(f.bus);
                s.name = f.model.isEmpty() ? QStringLiteral("External screen") : f.model;
                s.bus = f.bus;
                m_outside.append(s);
                readValue(f.bus);
            }
            // Nothing answered: look again the next time it's asked.
            m_detected = !m_outside.isEmpty();
            Q_EMIT changed();
        });
    });
    next();
}

void ScreenBrightness::readValue(int bus, int tries)
{
    m_toRead.append([this, bus, tries] {
        run({QStringLiteral("--bus"), QString::number(bus), QStringLiteral("getvcp"), QStringLiteral("10"), QStringLiteral("--brief")}, [this, bus, tries](bool, const QString &output) {
            const auto [value, max] = parseValue(output);
            // Many screens miss a question now and then.
            if (max <= 0 && tries + 1 < kTries) {
                readValue(bus, tries + 1);
                return;
            }
            for (Screen &s : m_outside) {
                // Moved in the meantime: that's newer.
                if (s.bus != bus || m_toSet.contains(bus))
                    continue;
                s.value = value;
                s.max = max;
                Q_EMIT changed();
            }
        });
    });
    next();
}

void ScreenBrightness::next()
{
    if (m_process)
        return;
    if (!m_toSet.isEmpty()) {
        const int bus = m_toSet.firstKey();
        const int value = m_toSet.take(bus);
        run({QStringLiteral("--bus"), QString::number(bus), QStringLiteral("--noverify"), QStringLiteral("setvcp"), QStringLiteral("10"), QString::number(value)}, [this, bus, value](bool ok, const QString &) {
            if (ok) {
                m_failed.remove(bus);
            } else if (++m_failed[bus] < kTries) {
                if (!m_toSet.contains(bus))
                    m_toSet.insert(bus, value);
            } else {
                // It isn't taking them: show what it's really at.
                m_failed.remove(bus);
                readValue(bus);
            }
        });
    } else if (!m_toRead.isEmpty()) {
        m_toRead.takeFirst()();
    }
}

void ScreenBrightness::run(const QStringList &args, std::function<void(bool, const QString &)> done)
{
    auto *process = new QProcess(this);
    m_process = process;
    process->setProcessChannelMode(QProcess::MergedChannels);
    auto finish = [this, process, done](bool ok) {
        if (m_process != process)
            return;
        m_process = nullptr;
        process->deleteLater();
        done(ok, QString::fromUtf8(process->readAll()));
        next();
    };
    connect(process, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus status) { finish(status == QProcess::NormalExit && code == 0); });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    QTimer::singleShot(10000, process, &QProcess::kill);
    process->start(m_tool, args);
}

void ScreenBrightness::setPercent(const QString &id, int percent)
{
    // At 0 some screens go dark, and nothing on them can be read to turn it back up.
    percent = qBound(1, percent, 100);
    for (auto *list : {&m_plasma, &m_outside}) {
        for (Screen &s : *list) {
            if (s.id != id || s.percent() < 0 || s.percent() == percent)
                continue;
            s.value = qMax(1, qRound(percent * s.max / 100.0));
            if (s.bus >= 0) {
                m_toSet.insert(s.bus, s.value);
                next();
            } else {
                auto set = QDBusMessage::createMethodCall(kService, kPath + QLatin1Char('/') + s.id, kService + QStringLiteral(".Display"), QStringLiteral("SetBrightness"));
                set << s.value << kNoIndicator;
                QDBusConnection::sessionBus().send(set);
            }
            Q_EMIT changed();
            return;
        }
    }
}

void ScreenBrightness::step(int steps)
{
    const auto all = m_plasma + m_outside;
    for (const Screen &s : all) {
        if (s.percent() >= 0)
            setPercent(s.id, s.percent() + steps * 5);
    }
}

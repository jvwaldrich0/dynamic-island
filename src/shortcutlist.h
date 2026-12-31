#pragma once

#include <KGlobalShortcutInfo>
#include <QKeySequence>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QWindow>
#include <qqmlintegration.h>

class KKeySequenceRecorder;

// Every global shortcut of the desktop, read from Plasma's own service and changed through it, so System
// Settings shows the same. Only there while the list is open. Nothing that another shortcut holds is taken
// before answer(true).
class ShortcutList : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // By app and name: { id, app, component, icon, name, keys, texts, defaults, changed }. keys are as Qt writes them
    // everywhere, texts as they are on this keyboard, and defaults is one text for all of them.
    Q_PROPERTY(QVariantList rows READ rows NOTIFY rowsChanged)
    // "loading", "ready", or "missing" when the service doesn't answer.
    Q_PROPERTY(QString state READ state NOTIFY rowsChanged)
    // The id of the shortcut that waits for its keys, or "", and what is held down so far.
    Q_PROPERTY(QString recording READ recording NOTIFY recordingChanged)
    Q_PROPERTY(QString pressed READ pressed NOTIFY recordingChanged)
    // What has to be agreed to first: { id, text }, or empty.
    Q_PROPERTY(QVariantMap question READ question NOTIFY questionChanged)
    // Why the last thing asked for wasn't done, or "".
    Q_PROPERTY(QString problem READ problem NOTIFY problemChanged)
    // The last change, which undo() takes back, or "".
    Q_PROPERTY(QString changeText READ changeText NOTIFY changeTextChanged)

public:
    explicit ShortcutList(QObject *parent = nullptr);
    ~ShortcutList() override;

    QVariantList rows() const;
    QString state() const { return m_state; }
    QString recording() const { return m_recording; }
    QString pressed() const;
    QVariantMap question() const { return m_question; }
    QString problem() const { return m_problem; }
    QString changeText() const { return m_changeText; }

    Q_INVOKABLE void load();
    // The next keys pressed in this window go in the place of one it has, or are added for -1.
    Q_INVOKABLE void record(const QString &id, int index, QWindow *window);
    Q_INVOKABLE void stopRecording();
    // What record() does with the keys.
    void take(const QString &id, int index, const QKeySequence &keys);
    Q_INVOKABLE void removeKeys(const QString &id, int index);
    Q_INVOKABLE void reset(const QString &id);
    // Yes or no to the question.
    Q_INVOKABLE void answer(bool yes);
    Q_INVOKABLE void undo();

    // Why these can't be a global shortcut, or "".
    static QString refusal(const QKeySequence &keys);
    // What they do in most apps, which would lose it, or "".
    static QString commonUse(const QKeySequence &keys);

Q_SIGNALS:
    void rowsChanged();
    void recordingChanged();
    void questionChanged();
    void problemChanged();
    void changeTextChanged();

private Q_SLOTS:
    void changedOutside() { m_reload.start(); }

private:
    using Keys = QList<QKeySequence>;
    struct Row {
        QString id;
        // As the service wants it: the app's own name, the shortcut's, and both as people read them.
        QStringList action;
        QString icon;
        Keys keys;
        Keys defaults;
    };
    // What one shortcut has, before or after a change.
    struct Step {
        QStringList action;
        Keys keys;
    };

    const Row *row(const QString &id) const;
    void show(const QList<KGlobalShortcutInfo> &found);
    // Asks first where it has to, then does it. agreed holds the ids it may take keys from.
    void change(const QString &id, const Keys &keys, const QString &text, const QStringList &agreed = {}, bool sure = false);
    // In this order, and checked after. False, with everything as it was, when the service didn't take it.
    bool apply(const QList<Step> &steps);
    void setQuestion(const QVariantMap &question);
    void setProblem(const QString &problem);
    void setChange(const QString &text, const QList<Step> &back);

    static bool keysOf(const QStringList &action, Keys *keys);
    static bool setKeys(const QStringList &action, const Keys &keys);

    QList<Row> m_rows;
    QString m_state = QStringLiteral("loading");
    int m_round = 0;
    QTimer m_reload;
    QPointer<KKeySequenceRecorder> m_recorder;
    QString m_recording;
    int m_index = -1;
    QVariantMap m_question;
    // What answer(true) goes on with.
    struct {
        QString id;
        Keys keys;
        QString text;
        QStringList agreed;
    } m_asked;
    QString m_problem;
    QString m_changeText;
    QList<Step> m_back;
};

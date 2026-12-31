#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QString>
#include <QStringList>
#include <qqmlintegration.h>

// What's said into the microphone, as text. Whisper writes it down on this computer (data/voice.py), from
// ~/.local/share/whisper, and nothing runs between two uses. The sound is never saved.
class VoiceInput : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // "" while the microphone is off, else "listening" or "writing" (what was heard).
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    // How loud it is, 0 to 1.
    Q_PROPERTY(qreal level READ level NOTIFY levelChanged)

public:
    explicit VoiceInput(QObject *parent = nullptr);
    ~VoiceInput() override;

    QString state() const { return m_state; }
    qreal level() const { return m_level; }

    // Whisper is installed.
    Q_INVOKABLE static bool available();
    // What isn't there of all it needs, and how to get it, or "".
    Q_INVOKABLE static QString missing();
    // Listens until a pause. names are words it may not know, such as those of apps.
    Q_INVOKABLE void start(const QStringList &names = {});
    // Doesn't wait for the pause.
    Q_INVOKABLE void finish();
    // Turns the microphone off and forgets what it heard.
    Q_INVOKABLE void cancel();

Q_SIGNALS:
    void stateChanged();
    void levelChanged();
    // "" when nobody spoke.
    void heard(const QString &text);
    void failed(const QString &problem);

private:
    void setState(const QString &state);
    void read(const QByteArray &line);

    QPointer<QProcess> m_process;
    QString m_state;
    qreal m_level = 0;
};

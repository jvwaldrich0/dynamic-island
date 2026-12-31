#pragma once

#include <QByteArray>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QString>
#include <QTimer>
#include <qqmlintegration.h>

// Which song is playing, asked once with start(). It listens for ten seconds to what the computer plays, or
// to the microphone when that was chosen, and hands the sound to the SongRec installed here, which sends its
// fingerprint to Shazam. The sound is only ever in memory: SongRec reads it there too. With nothing to hear,
// nothing is sent.
class SongFinder : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Listens to the microphone instead of what the computer plays.
    Q_PROPERTY(bool microphone MEMBER m_microphone NOTIFY microphoneChanged)
    // What isn't there, and the package it's in, or "". Looked up again by look().
    Q_PROPERTY(QString missing READ missing NOTIFY looked)
    // "" while there's nothing to do, else "listening" or "asking".
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    // How much of the listening is done, 0 to 1.
    Q_PROPERTY(qreal progress READ progress NOTIFY progressChanged)
    // The last answer, all of it plain text, or why there's none. link is Shazam's page, only if it's https.
    Q_PROPERTY(QString title READ title NOTIFY answered)
    Q_PROPERTY(QString artist READ artist NOTIFY answered)
    Q_PROPERTY(QString link READ link NOTIFY answered)
    Q_PROPERTY(QString problem READ problem NOTIFY answered)

public:
    static constexpr int kRate = 16000;
    // SongRec makes its fingerprint of up to 12 seconds.
    static constexpr int kListenMs = 10 * 1000;

    explicit SongFinder(QObject *parent = nullptr);
    ~SongFinder() override;

    QString missing() const { return m_missing; }
    QString state() const { return m_state; }
    qreal progress() const;
    QString title() const { return m_answer.title; }
    QString artist() const { return m_answer.artist; }
    QString link() const { return m_answer.link; }
    QString problem() const { return m_problem; }

    Q_INVOKABLE void look();
    Q_INVOKABLE void start();
    // Gives up, whatever it's doing.
    Q_INVOKABLE void stop();
    // Forgets the answer.
    Q_INVOKABLE void clear();

    struct Answer {
        QString title;
        QString artist;
        QString link;
    };
    // From what SongRec prints, which is Shazam's own answer. Without a title nothing was recognised.
    static Answer read(const QByteArray &json);
    // Samples of one channel, as a WAV file.
    static QByteArray wav(const QByteArray &samples);
    static bool isSilent(const QByteArray &samples);

Q_SIGNALS:
    void microphoneChanged();
    void looked();
    void stateChanged();
    void progressChanged();
    void answered();

private:
    void setState(const QString &state);
    void fail(const QString &problem);
    void drop();
    void heard();
    void ask();

    QPointer<QProcess> m_process;
    QByteArray m_sound;
    // Ends the listening, or the wait for the answer.
    QTimer m_limit;
    Answer m_answer;
    QString m_problem;
    QString m_missing;
    QString m_state;
    bool m_microphone = false;
};

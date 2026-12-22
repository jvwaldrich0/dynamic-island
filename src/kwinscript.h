#pragma once

#include <QString>

// Scripts of the island's own, loaded into the running KWin and taken out again.
namespace KWinScript
{
// Copies a bundled script (":/data/kwin/<file>") out, since KWin loads them from disk, and starts it
// under this name in place of one left over from a crash.
bool load(const QString &file, const QString &name);
void unload(const QString &name);
}

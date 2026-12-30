# Arch package

`PKGBUILD` builds `waldrich-island-git`: the latest commit on `main`, installed to `/usr`.

```sh
git clone https://github.com/jvwaldrich0/waldrich-island
cd waldrich-island/packaging/aur
makepkg -si
```

`makepkg` runs the tests too; add `--nocheck` to skip them.

Speak to it (Meta+Space) needs faster-whisper in your home, which a package can't put there. After installing, run this once as yourself:

```sh
waldrich-island-whisper
```

namcap may say `plasma-pa` isn't needed. Keep it: the island loads its volume module at runtime, which namcap can't see.

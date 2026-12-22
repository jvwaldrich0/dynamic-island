# Arch package

`PKGBUILD` builds `dynamic-island-git`: the latest commit on `main`, installed to `/usr`.

```sh
git clone https://github.com/jvwaldrich0/dynamic-island
cd dynamic-island/packaging/aur
makepkg -si
```

`makepkg` runs the tests too; add `--nocheck` to skip them.

namcap may say `plasma-pa` isn't needed. Keep it: the island loads its volume module at runtime, which namcap can't see.

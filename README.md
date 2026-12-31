<div align="center">

<img src="docs/banner.svg" alt="Waldrich Island: music, alerts and your day at the top of KDE Plasma" width="100%">

![KDE Plasma 6](https://img.shields.io/badge/KDE_Plasma-6-1D99F3?logo=kde&logoColor=white)
![Wayland and X11](https://img.shields.io/badge/session-Wayland_%26_X11-3DAEE9)
![Qt 6](https://img.shields.io/badge/Qt-6-41CD52?logo=qt&logoColor=white)
[![MIT license](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**A notch at the top of your screen that shows what's playing, takes over Plasma's popups<br>opens into a panel with your music, calendar, weather and tools,<br>and keeps the addons you pick beside it.**

[Install](#install) · [Using it](#using-it) · [What it does](#what-it-does) · [Addons](#addons) · [Sidebars](#sidebars) · [Search](#search) · [Shortcuts](#shortcuts) · [Window layouts](#window-layouts) · [Top bar](#top-bar) · [Make it yours](#make-it-yours) · [Privacy](#privacy)

<a href="docs/demo.mp4"><img src="docs/demo.webp" alt="Film of the island: it shows a song and a message, opens into the panel, finds an app, asks Claude a question and approves a command, lines up its addons, snaps a dragged window into a layout and becomes a top bar over a maximized one" width="100%"></a>

<sub>Recorded on X11 with demo data. Click it for the video.</sub>

</div>

## Why

Plasma tells you things in several places: a volume box here, a notification there, the song in the tray. The island puts them in one spot at the top of the screen, small until you need it.

- **One place for alerts.** Volume, brightness, notifications, downloads, meetings about to start.
- **Music at a glance.** Cover, level meter and synced lyrics, with a seek bar when you point at it.
- **Your own bar around it.** Forty-one addons, from the system tray to your graphics card, most with a popup of their own.
- **Your day in one click.** Calendar, weather, next events, timer and to-dos.
- **Works where you are.** The same build runs on Wayland and on X11.
- **Yours to shape.** Notch, floating pill or straight corners, any colour, any size, and every alert can be turned off.

<div align="center">
<img src="docs/pill-idle.webp" alt="Idle pill with the time and the weather" width="49%">
<img src="docs/pill-music.webp" alt="Pill with the time, the cover, the song title and the level meter" width="49%">
<img src="docs/pill-peek.webp" alt="Pointing at the pill shows the artist, a seek bar and the player buttons" width="49%">
<img src="docs/pill-alert.webp" alt="A message shown in the pill" width="49%">
</div>

## Highlights

| | |
|---|---|
| **Addons** | Blocks beside the island: the menus of the app in front, system tray, music and lyrics, NVIDIA card, profile, session, AI usage, virtual desktops, KDE Connect, network, Bluetooth, screen brightness, Night Light, market prices, running downloads and copies, failed services, free space, updates, the last backup, games, the firewall, date, and every tab of the panel. See [Addons](#addons). |
| **Sidebars** | Quick buttons, notifications, the calendar, your to-dos and a timer in a panel at the side of the screen, with the parts you choose. See [Sidebars](#sidebars). |
| **A size that follows the screen** | One slider for everything, and the same proportion after a change of resolution. See [Size](#size). |
| **Search and ask** | One box for apps, files, settings and sums. Turn on [Ask Claude](#ask-claude) and it answers your questions in a floating window. See [Search](#search). |
| **Top bar** | Maximize a window and the island and the addons join into one bar above it, then come apart when you restore it. See [Top bar](#top-bar). |
| **Window layouts** | Drag a window to the island and it opens into your layouts; let go over a tile and the window takes that place. You draw the layouts yourself. |
| **Whole notifications** | The island widens to fit the message, stops before your addons and adds lines when there's no more room. It can also come off the notch as a floating island. |
| **Network** | Join a Wi-Fi network, switch a VPN on or set a proxy without leaving the island. See [Network](#network). |
| **Notification sounds** | Twenty-four to choose from, from water drops to a singing bowl, or your own file. See [Sounds](#sounds). |
| **X11** | Runs on Plasma 6 on X11 as well as Wayland. See [On X11](#on-x11). |
| **Catholic prayer** | A rosary tab and the Liturgy of the Hours, each with its own switch. |
| **The time, always** | The clock can stay on the closed pill during music, timers and alerts. |
| **Wider pill** | Up to 760 px, set separately for idle and for music or a timer. |
| **Covers without a GPU** | Album art also shows when Qt draws in software. |

## Install

### Requirements

- **KDE Plasma 6**, on Wayland or X11. It uses KWin and Plasma services, so it won't work on other desktops.
- For browser downloads to show, Plasma's browser integration add-on in your browser.

On Arch and its derivatives:

```sh
sudo pacman -S --needed cmake ninja qt6-base qt6-declarative qt6-shadertools \
    layer-shell-qt kirigami kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem libxcb qtkeychain-qt6 \
    krunner kservice kio plasma-activities plasma-activities-stats \
    plasma-workspace plasma-pa wireplumber networkmanager bluez-utils spectacle pipewire python uv
```

### Build and install

```sh
git clone https://github.com/jvwaldrich0/waldrich-island.git
cd waldrich-island
cmake -S . -B build -G Ninja -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build
cmake --install build
```

Then open **Island** from the app menu. To start it at login, turn on Settings → General → Start at login.

`cmake --install` also sets up [Speak to it](#speak-to-it): faster-whisper in its own Python environment and its model, about 1.6 GB, downloaded once. Add `-DWHISPER=OFF` to the first `cmake` line to leave it out; `waldrich-island-whisper` sets it up later, and `waldrich-island-whisper --remove` takes it away.

**Try it without installing:** run `./build/waldrich-island` after the build step.

**Update:** run `git pull && cmake --build build && cmake --install build`, then restart the island: `systemctl --user daemon-reload && systemctl --user restart waldrich-island` when it starts at login, which goes through a service in a systemd session.

**Remove:** turn off Start at login, then run `pkill -x waldrich-island` and `xargs rm < build/install_manifest.txt`.

> [!NOTE]
> The island uses Plasma's private music and volume modules. A Plasma update can change those and break the music or mixer parts.

## Using it

| Do this | What happens |
|---|---|
| Click the pill, or press <kbd>Meta</kbd>+<kbd>N</kbd> | Opens the panel |
| Press <kbd>Meta</kbd>+<kbd>N</kbd> again, or <kbd>Esc</kbd> | Closes the panel |
| Point at the pill | Shows the song title and a seek bar you can drag |
| Scroll on the pill | Changes the volume, or the minutes left while the timer shows |
| Middle-click the pill | Plays or pauses |
| Swipe on the touchpad | Switches between music and the timer |
| Right-click the pill | Quick menu: pause notifications for an hour, start a 5, 10 or 25 minute timer, hide the island for an hour, open Settings |
| Drag a window to the island | Opens your window layouts; let go over a tile to put the window there |
| Maximize a window | Joins the island and the addons into a [top bar](#top-bar) above it |
| Double-click an empty part of that bar | Restores the window in front, or maximizes it |
| Point at an addon | Opens its popup after a moment; move away to close it. In Settings → Addons you can have it open only on a click |
| Click an addon | Opens its popup at once; click again or move away to close it |
| Click the block of a [sidebar](#sidebars) | Opens it; click again, press <kbd>Esc</kbd> while it has the keyboard, or go elsewhere to close it |
| Press <kbd>Alt</kbd>+<kbd>Space</kbd>, once you give it that key | Opens the [search](#search) |
| Press <kbd>Meta</kbd>+<kbd>Space</kbd> | Listens to a question or a request for Claude; see [Speak to it](#speak-to-it) |
| Press <kbd>Meta</kbd>+<kbd>Shift</kbd>+<kbd>V</kbd> | Opens clipboard history with the search box ready |

When you open the panel with <kbd>Meta</kbd>+<kbd>N</kbd>, the keyboard works too: <kbd>1</kbd> to <kbd>9</kbd> or <kbd>Tab</kbd> switch tabs, <kbd>Space</kbd> plays or pauses, and <kbd>←</kbd> and <kbd>→</kbd> seek 5 seconds.

You can change all of these in the [list of shortcuts](#shortcuts), or in System Settings → Shortcuts. To use Meta+V for clipboard history, press it for "Open clipboard history" in that list, and agree to take it from Plasma's own clipboard popup.

## What it does

<div align="center">
<img src="docs/panel-home.webp" alt="Home tab: music, month calendar, weather, next events, timer and the Hours" width="820">
</div>

The panel opens on Home. The other tabs are one click, or one number key, away.

<div align="center">
<img src="docs/panel-music.webp" alt="Music tab with a large cover" width="49%">
<img src="docs/panel-timer.webp" alt="Timer tab with the minute tape" width="49%">
<img src="docs/panel-rosary.webp" alt="Rosary tab on the fifth Hail Mary of the first Sorrowful Mystery" width="49%">
<img src="docs/panel-todo.webp" alt="To-Do tab" width="49%">
</div>

<details>
<summary><b>The panel, tab by tab</b></summary>

- **Home:** today's Liturgy of the Hours (if turned on), music, the month calendar, weather for the next few hours, upcoming events and the timer. Click a day in the calendar to see its events; public holidays are orange and festivals have an orange dot. Click the weather for the full forecast on weather.com. Events with a Meet, Zoom or Teams link get a Join button.
- **Music:** the cover with a soft colour glow, seeking, shuffle, repeat and player volume. With more than one player open, pick which one the island follows. A button can tell [what's playing](#whats-playing) (if turned on). The lyrics button shows synced lyrics; click a line to jump to it. The level bars, seek bars and a thin edge on the pill can take the cover's main colour (Settings → Look).
- **Timer:** drag the minute tape or pick a preset, or start a Pomodoro (25 minutes of focus, 5 minute breaks, a long break every fourth). The pill's countdown is red while you focus and green on a break. With [Waldrich Clock](https://github.com/jvwaldrich0/waldrich-clock) installed these are its timers, several at once, and they go on without the island. What rings there, alarms too, stays on the pill and in the timer addon with *Snooze* and *Stop* until you answer.
- **Sound mixer:** output and input devices, mic level, and volume for each app.
- **Notifications:** the saved ones from the last 7 days, grouped by app, with new ones marked. Click one to open its app. In Settings you choose how long they're kept and which kinds and apps are saved.
- **To-Do:** add tasks, tick them off and clear the done ones.
- **Passwords:** with [Waldrich KeePass](https://github.com/jvwaldrich0/waldrich-keepass) installed, find an entry of the open vault and copy its password, username or one-time code. Enter copies the password and closes the panel. It says how long until the clipboard is cleared, and when it was. The app does the copying: the island gets the names of the entries, never a password. Waldrich KeePass has to let it in first, in its preferences.
- **Rosary:** the day's mysteries, one prayer at a time (if turned on). See [Catholic prayer](#catholic-prayer).
- **System:** how busy the processor is and how hot (a one minute graph), memory, graphics (AMD and NVIDIA), drive space, battery, network speed, and the three apps using the most. With [Waldrich Monitor](https://github.com/jvwaldrich0/waldrich-monitor) installed, one click opens it for the rest; without it, Plasma's System Monitor. Stop closes an app the normal way, after asking. It reads nothing while the tab is closed.
- **Bluetooth:** on the left your paired devices, with how much battery each has left; click one to connect or disconnect it, or point at it and use the bin to forget it. On the right, Search looks for new devices for half a minute; click one to pair and connect it, with any code or PIN asked for right there. The two switches turn Bluetooth on or off and make the computer visible to other devices. Opens from the Bluetooth button, and only when the computer has Bluetooth.
- **Network:** Wi-Fi, Ethernet, VPN and proxy, each with how it's doing. Opens from the Network button while NetworkManager runs. See [Network](#network).
- **Screens:** the brightness of each screen, and Night Light with how warm it gets.
- **The `⋯` menu:** clipboard history, notes, a shelf for dragged files (with [Waldrich Convert](https://github.com/jvwaldrich0/waldrich-convert), *Convert…* there turns them into another format), quick links to sites and folders, and a colour picker.

Deleting a note, clipboard item or task shows Undo for a few seconds.

With [Waldrich Notepad](https://github.com/jvwaldrich0/waldrich-notepad) installed, a note has **Open in Waldrich Notepad**. Both work on the same file, so what you save there is here too.

</details>

<details>
<summary><b>What the closed pill shows</b></summary>

- **Music:** cover art, the title and the artist, and a small level meter that moves with the sound. A title too long for the notch scrolls. When a song has timed lyrics, the line being sung replaces the title and the notch grows to fit it. It only scrolls when the line is wider than the screen.
- **Headphones:** when headphones or Bluetooth audio disconnect, music pauses instead of carrying on out of the speakers. Turn it off in Settings → Behaviour.
- **Timer:** the countdown. When music plays too, the pill takes turns between them.
- **Downloads and copies:** while a download, copy, extraction, conversion, a backup of [Waldrich Backup](https://github.com/jvwaldrich0/waldrich-backup) or a change of [Waldrich Store](https://github.com/jvwaldrich0/waldrich-store) runs, the pill shows the file name (or "3 jobs"), the total percent and a thin line filling along the bottom. Point at it to see each job and its time left, with a button to stop the ones of [Waldrich Archive](https://github.com/jvwaldrich0/waldrich-archive) and [Waldrich Convert](https://github.com/jvwaldrich0/waldrich-convert). On the music and timer turns, a small blue chip shows jobs are still running.
- **Games:** with [Waldrich Games](https://github.com/jvwaldrich0/waldrich-games), the game that is open and for how long, taking turns with the rest. Pointing at it shows a button to hold notices while games run and one that opens the game's page. When Waldrich Games holds them, the island is quiet too, also over a full-screen game: only critical ones and the alarms of Waldrich Clock show. The rest is in the history afterwards. The [search](#search) finds the last games by name and starts them.
- **Firewall:** a change in [Waldrich Firewall](https://github.com/jvwaldrich0/waldrich-firewall) is only on trial for 20 seconds. The question whether everything still works stays on show for all of that time, with *Keep it* and *Go back*, also with Do Not Disturb and over a full-screen app. Who was kept out comes as a notification, if you asked Waldrich Firewall for it, with a button to let it in
- **When nothing is going on:** either a glance or an animation. A glance shows the next thing worth knowing: an event starting soon, low battery on the laptop or a Bluetooth device, your next To-Do task (with a circle to tick it off), the time, the weather, or how many system updates are waiting. The updates count is off by default; click it to see the packages and update them in a terminal. The animations are aurora, wave, fireflies, a pixel cat, or your own GIF or WebP.
- **Battery:** point at the battery ring to see the charge, whether it's charging, and the time until full or empty.
- **Missed notifications:** an amber bell counts the ones you haven't looked at yet. Click it to open them.

</details>

<details>
<summary><b>Every alert</b></summary>

Short alerts pop up in the pill for:

- Volume, brightness, and Caps Lock or Num Lock. These replace Plasma's on-screen box.
- Notifications. These replace Plasma's popups. Click one to open its app (or the picture, when it's about a screenshot that was saved, as those of Waldrich Screenshot), or use the app's own buttons (Mark as read, Accept, ...) right on the alert. Typed replies still go through Plasma's popup, because only Plasma can deliver them to the app. They make a short [sound](#sounds). The island widens until the whole message fits, up to a width you choose and never over your addons; a longer one gets more lines. In the notch look it also comes off the top edge as a floating island, and melts back into it after. Both can be turned off under Settings → Alerts.
- Downloads and copies finishing or failing. Click a finished one to open its folder, the file that Waldrich Convert made, or the image itself when it's one: in [Waldrich Images](https://github.com/jvwaldrich0/waldrich-images) if installed, else in your usual image viewer.
- An app starting to use the microphone or camera, a Bluetooth device connecting, and the charger being plugged in or out.
- The internet going down while Wi-Fi is on, and coming back. Once a minute the island loads Arch's small NetworkManager test page (ping.archlinux.org) to tell.
- A calendar event 5 minutes before it starts. (An event with a reminder in Waldrich Calendar alerts at the time you chose there instead.) Click it to join when the event has a Meet, Zoom or Teams link.
- An earthquake felt near you, in Indonesia only. Every 2 minutes the island downloads BMKG's public list of felt earthquakes and works out the distance on your computer, so BMKG never learns where you are. Click it for BMKG's page.
- A VPN connecting or dropping, Tailscale and WireGuard included.
- Memory reaching 90% used, and the processor staying at 95°C or more for a minute. It can also warn when the processor stays busy for a minute, which is off at first, since a long build or a game does that too. Choose the limits in Settings → Alerts. Each warns once, then again only after it has come back down by 10. A click opens the System tab.
- A drive getting past 90% full, once until it drops back under 85%. Click it to open [Waldrich Cleaner](https://github.com/jvwaldrich0/waldrich-cleaner), Filelight or the file manager. With the notices of Waldrich Cleaner on, those come instead, for every disk.

Every notification is saved, even ones that never popped up (because of do not disturb, a locked screen, or the panel being open).

Over a full-screen game or film, alerts still show for a moment. Notifications only show there if their app is on your urgent list or the notification is marked critical, unless you turn on "Show all notifications". You can turn each kind off under Settings → Alerts → Over full-screen apps.

</details>

**Choose the icons:** open the `⋯` menu and pick Choose icons…, or go to Settings → Panel icons. Click a tab or a quick button to pin it at the top or put it in the `⋯` menu, or drag it there. The tabs go in the order you drag them to.

**Switch tabs off:** Settings → Panel icons has a switch for each tab but Home, which always stays. All are on at first. A tab that's off is in neither the bar nor the `⋯` menu, and what would open it, like the clipboard's shortcut, opens Home. The volume, Network and Bluetooth buttons work as switches instead. Without the Shelf the island takes no dropped files, unless the Shelf addon is on. Only the tab goes: notes, tasks, clipboard history and notifications are still kept, and an addon or a sidebar that shows the same goes on. The Rosary's switch is on the Catholic prayer page.

**Quick buttons:** battery, volume, network, Bluetooth (with a badge for a connected device's battery), do not disturb, keeping the screen awake, screenshot and lock. Network and Bluetooth open their tab with a click, and turn Wi-Fi or Bluetooth on and off with a right-click. The network button shows the Wi-Fi signal or the cable. They use `wpctl`, `nmcli`, `bluetoothctl`, `spectacle` and `loginctl`.

## Addons

Small blocks beside the island, all off by default. Turn them on in Settings → Addons.

<div align="center">
<img src="docs/addons.webp" alt="Desktops, processor, memory and graphics card on the left of the screen; timer, date, battery, profile and session on the right" width="820">
<img src="docs/addons-corners.webp" alt="Addons as pills in the corners of the screen, with the island as a notch" width="820">
</div>

A click opens the popup of the addons that have one. It grows out of its block with the island's own spring, and turns into the next one when you click another.

<div align="center">
<img src="docs/addons-date.webp" alt="The date's popup: clock, month, forecast and next events" width="820">
<img src="docs/addons-menu.webp" alt="The global menu: Dolphin's File menu open below its title, with the shortcuts on the right" width="820">
<img src="docs/addons-music.webp" alt="The song in its own block, with the player open below it" width="820">
<img src="docs/addons-gpu.webp" alt="The NVIDIA popup: use, memory, temperature, power and clock" width="49%">
<img src="docs/addons-claude.webp" alt="Pointing at the Claude block lists each account's session and weekly limits and when they reset" width="49%">
<img src="docs/addons-profile.webp" alt="The profile popup: photo, name, nickname and a line about you" width="49%">
<img src="docs/addons-session.webp" alt="The session popup, asking before it shuts down" width="49%">
<img src="docs/addons-todo.webp" alt="The to-do tab in its own popup, under a block with the number left" width="49%">
<img src="docs/addons-brightness.webp" alt="The brightness popup, with a slider for each of two screens" width="49%">
<img src="docs/addons-nightlight.webp" alt="The Night Light popup: a switch and a slider for how warm the screen gets" width="49%">
<img src="docs/addons-timer.webp" alt="The timer tab in its own popup" width="49%">
</div>

| Addon | Shows | Click |
|---|---|---|
| **System tray** | The icons of your apps, without the ones you hide. Plasma's own tray keeps working. | Left, middle, right click and scroll do what they do in Plasma's tray |
| **AI usage** | How much of the session, the week or both is used, or left, for each account of Claude and Codex, in the order you choose. Pointing at it lists every limit and when it resets. | Reads it again |
| **Date, time and weather** | The three together. The date can be short, long or in numbers, and the time and the weather can be left out. The island stops showing what's here. | Opens a popup with the clock, the month, the forecast and your next events |
| **Weather** | The temperature on its own, with the city if you like, when it isn't with the date | Opens the same popup |
| **Processor, memory, heat and network** | Any of: use of each, the processor's speed and temperature, how full the drive is, network speed, and time since it was turned on | The System tab |
| **NVIDIA graphics** | Any of: use, temperature, memory, power and speed. Needs `nvidia-smi`, and never wakes a sleeping card. | The card in full |
| **Battery** | The level, on computers that have one | The System tab |
| **Music and lyrics** | The song or the line being sung, with the cover, the buttons and level bars. The island leaves the music to it; switched off, the music goes back to the middle. | The player. Middle click pauses, scrolling changes the volume |
| **Global menu** | The app in front and its menus: File, Edit, View and the rest. The ones past the width you choose go behind ». | Opens that menu, and pointing at the next one moves to it. The app's name has what its window can do. |
| **Profile** | Your photo, name and nickname, from your account or your own | A card with all of it, plus a line about you |
| **Session** | A power button | Lock, sleep, hibernate, log in as someone else, log out, restart and shut down: the ones you keep. The last three ask first. |
| **Liturgy of the Hours** | The next Hour and its time, whether or not the Hours are on Home | The day's Hours; clicking one opens its text |
| **Virtual desktops** | A mark for each desktop, as dots, numbers or names, with the one you're on highlighted | Goes to that desktop. Scrolling goes to the next or previous one |
| **KDE Connect** | Your phone's battery, and whether it's charging. With more than one device, you choose which. | Your devices, with a button to ring, send the clipboard or send a file, for those the device allows |
| **Bluetooth** | The connected device with the least battery, its icon and how much is left, and how many more are connected | A switch for Bluetooth, your paired devices to connect or disconnect with a click, and a way to pair a new one |
| **Network** | How good the Wi-Fi signal is, or that the cable is in use, with a shield while a VPN is on, and a dot when [Waldrich Network](https://github.com/jvwaldrich0/waldrich-network) met a new device. The network's name too, if you like | The panel's Network tab, whole |
| **Screen brightness** | How bright each screen is | A slider for each screen. Scrolling on the block changes them all |
| **Night Light** | How warm Plasma's Night Light makes the screen, or that it's off | A switch and a slider for how warm it gets. Scrolling changes it too. By day, the screen shows the new warmth for a moment |
| **Market prices** | Crypto, gold, silver and other metals, and stocks from B3 and the US exchanges, in the currency you choose, with the day's change. Several take turns. | All of them, each with its icon and a small chart of its day, and the latest news about them. A click opens one in the browser |
| **Downloads, copies and archives** | How far they are together, while something runs | Each one with its progress and time left, and a button to stop those of Waldrich Archive and Waldrich Convert |
| **Failed services** | How many failed, until you look at them. Needs [Waldrich Logs](https://github.com/jvwaldrich0/waldrich-logs) | Each one with the reason; a click opens its log. *Clear* empties the list |
| **Updates** | How many updates wait, how far an installation is, or that the computer has to restart. There only when there is something to say. Needs [Waldrich Store](https://github.com/jvwaldrich0/waldrich-store) | What waits, and the way to its window, which shows everything that will change before it starts |
| **Last backup** | How long ago the last complete backup was, orange when it is late or failed, or how far the one that runs is. Needs [Waldrich Backup](https://github.com/jvwaldrich0/waldrich-backup) | When it was, what is wrong, *Back up now* or *Stop*, and the way to its window to get files back |
| **Firewall** | A shield, "Off" while nothing is closed, orange when it is on and doesn't protect, and the seconds that are left of a change on trial. Needs [Waldrich Firewall](https://github.com/jvwaldrich0/waldrich-firewall) | Whether it protects, the switch (it asks for the password of an administrator), *It works, keep it* and *Go back* for a change on trial, who was kept out last, and the way to its rules and to the programs that listen |
| **Games** | How long the game that is open has been played; a controller otherwise. Needs [Waldrich Games](https://github.com/jvwaldrich0/waldrich-games) | The game and its time, the switch that holds notices while a game runs, and the ones played last, to start again |
| **Free space** | What is left on the fullest disk, orange or red when it is little. Needs [Waldrich Cleaner](https://github.com/jvwaldrich0/waldrich-cleaner) | Every disk; a click shows what takes the room there. *Clean up…* opens its cleaning, which deletes nothing before you choose |
| **Search** | A magnifying glass | The island's [search](#search), without its key |
| **The panel's tabs** | Timer, sound mixer, notifications, to-do, passwords, clipboard, notes, shelf, quick links, colours, rosary and updates, each as an icon with its number | That tab on its own |

- **Arranging them:** in Settings → Addons, drag each one to the left or the right of the island, in the order you want, or out of use. A click opens its options. From the keyboard, the arrows move the chosen one and <kbd>Delete</kbd> takes it out.
- **Place:** next to the island or in the screen's corners.
- **Style:** notch, float or rect, the same as the island or not. Every addon can have its own block, share one with the addon before it, or each side can be a single block.
- They move aside when the island grows. When there's no room left, the ones furthest from where their side starts fold away until there is. They also hide over full-screen apps.
- Brightness and Night Light are also together in the panel, in the **Screens** tab. Night Light keeps the schedule you chose in System Settings. An external screen that Plasma doesn't list, which can happen on X11, is reached with `ddcutil` if it's installed; the screen has to allow DDC/CI in its own menu.
- The global menu shows what apps share with Plasma, which Qt, KDE and most Electron apps do. Apps that were already open may need to be opened again. Firefox, Spotify and others that don't share theirs show their name and what their window can do. Some apps hide their own menu bar while the addon is on.
- Claude's usage needs the [Usage for Claude](https://github.com/jvwaldrich0/plasmoid-usage-for-claude) widget and Claude Code installed, since it uses that widget's reader. The widget doesn't have to be on a panel.
- Codex's usage comes from the files Codex keeps in `~/.codex/sessions`, so it's as old as the last time you used it. The popup says how old.
- Antigravity isn't there: Google [doesn't support](https://discuss.ai.google.dev/t/policy-clarification-using-agy-p-usage-output-format-json-for-a-personal-local-dashboard-google-ai-pro/203369) other apps asking its command-line tool for the limits on personal plans, and has no public way to read them.
- KDE Connect needs `kdeconnect` installed and a paired device. Without either, or with the device out of reach, the block takes no room and Settings says why.
- Not every Bluetooth device says how much battery it has. Pairing a new one opens Plasma's own window, from `bluedevil`.
- The network addon needs NetworkManager, which Plasma uses too.
- Market prices are for a glance, not for trading. Crypto is read every 5 minutes and compared with 24 hours before; metals every 10 minutes, compared with the last price read the day before, so their change shows from the second day. Stocks need a free key of your own, from [brapi.dev](https://brapi.dev) for B3 and [Twelve Data](https://twelvedata.com) for the US. They are read every 10 to 30 minutes, less often with a long list to stay within the free plans, and only while the exchange is open. Without internet the last prices stay, with their age.
- The news are the week's, from Google News, with what you follow in the headline. Choose English or Portuguese, or turn them off, in Settings → Addons → Market prices.

<div align="center">
<img src="docs/settings-addons.webp" alt="Addons settings: a column of cards for each side of the island, the options of the one picked, and the addons not in use below" width="620">
</div>

## Sidebars

A panel that comes out at the right or the left side of the screen, both off by default. Turn one on in Settings → Sidebars.

<div align="center">
<img src="docs/sidebars.webp" alt="The right sidebar open below the top bar: quick buttons, notifications, a month calendar with the next events, and the to-do list" width="820">
</div>

It shows the same as the island's panel, below the strip at the top and beside a dock on that side, on the screen the island is on. What doesn't fit scrolls. Its look, size and colours are the island's.

| | |
|---|---|
| **Parts** | Quick buttons, notifications, calendar, to-do and timer, and at the left an [assistant](#assistant), a [translator, dictation and text from an image](#translator-dictation-and-text-from-an-image). Drag them into the order you want, or use <kbd>↑</kbd> and <kbd>↓</kbd>, and switch each one on or off. |
| **Options** | Which quick buttons, how tall the notifications and the to-do list get before they scroll, whether the calendar has what's next below it, and the width of the sidebars. |
| **Open it** | With its block beside the island; with a shortcut you choose in System Settings → Shortcuts → Island (none at first); or, if you turn it on, by pushing the pointer against that edge of the screen. |
| **Close it** | With the block or the shortcut again, <kbd>Esc</kbd>, a click in another window, or by moving the pointer away for a moment. The pin keeps it open until you close it. |

- Opened with the shortcut it takes the keyboard: <kbd>Tab</kbd> goes from one thing to the next, <kbd>Return</kbd> or <kbd>Space</kbd> uses it, <kbd>Delete</kbd> removes a notification or a task, and the arrows walk over the days of the calendar. Opened with the pointer it leaves the keyboard where it was, until you click the field to add a task.
- The edge does nothing where a dock or a panel is on that side, hidden or not, where another screen begins, or while a window is dragged there to tile it.
- A dock that hides itself keeps no room free, so the sidebar opens at the edge of the screen there, in the dock's place.
- Turned off, there is nothing of it: no window and nothing running. Closed, there is no window either.

### Assistant

The left sidebar can have an assistant to ask and talk to. It's switched off until you turn it on in Settings → Sidebars → Left sidebar, and no one is chosen to answer until you do.

<div align="center">
<img src="docs/assistant.webp" alt="The left sidebar with a question to the assistant and its answer: a list, a link and a box with a command to copy" width="720">
</div>

| Who answers | What it needs | Where what you type goes |
|---|---|---|
| **Claude Code** | Claude Code, installed and signed in | Anthropic, through your own Claude Code; it counts towards your plan's limits |
| **Ollama** | An [Ollama](https://ollama.com) that runs, with a model. The island doesn't install or start it | Nowhere, with the usual address on this computer |
| **Anthropic's API** | A key of yours | Anthropic, which charges the account of the key |
| **Another provider** | An address that speaks as OpenAI's chat completions do, and its key if it wants one | That address |

- It only talks: it gets no tools, can't run commands or search the web, and sees nothing of the computer. Only what you type and the conversation so far are sent.
- A key is kept in the system's wallet, for the address it was typed for, and nowhere else. It's only sent over https, or to this computer, and never on to where a server redirects.
- The conversation is kept in memory, also while the sidebar is closed. **+** starts a new one, and so does choosing another provider; the old one is gone then.
- Answers are shown as text: pictures and HTML in them aren't loaded, and a link opens only when you click it.
- It was tried with made-up servers and a made-up Claude Code, not yet with a real provider.

### Translator, dictation and text from an image

Three more parts for the left sidebar, each switched off until you turn it on.

<div align="center">
<img src="docs/tools.webp" alt="The left sidebar with the words read from a picture, the same words in the translator with their translation below, and a button to dictate" width="720">
</div>

| | What it does | What it needs |
|---|---|---|
| **Translator** | Type or paste a text, choose the languages, and press Return or **Translate**. The first language can be left open; with one chosen, the arrows turn the two round. | One of the [assistant's](#assistant) providers. The choice is the same for both, and the assistant can stay switched off |
| **Dictation** | Press **Speak** and talk; it stops at a pause, or with **Stop**. More is added to what's there, and you can change it. Portuguese, for now | What [Speak to it](#speak-to-it) needs |
| **Text from an image** | Reads the words in a part of the screen you mark, in a picture that was copied, or in a file you drop on the part or first hold over the sidebar's block. | [Tesseract](https://github.com/tesseract-ocr/tesseract) with a language, in packages of its own such as `tesseract-data-eng` on Arch, and Spectacle for a part of the screen |

- What's missing is said in the part. Nothing is installed for you.
- What was said or read can be sent on to the translator with a button. It's only put there: you still press **Translate**.
- The translator sends the text to the provider only when you ask for it, never while you type.
- The microphone is on only while the button is red, and is turned off when the sidebar closes. The sound stays on this computer and isn't kept.
- Pictures are read on this computer. The one of the screen is in a folder only you can open for as long as it takes to read it. The sidebar steps aside while you mark the part, and comes back with the words.
- Dictation was tried with a made-up Whisper and the translator with made-up providers. Reading was tried with the real Tesseract and Spectacle, in nested sessions and with Tesseract's Afrikaans, the only language that was there.

## Network

<div align="center">
<img src="docs/network.webp" alt="The Network addon's popup: Wi-Fi, Ethernet, VPN and proxy on the left, and the Wi-Fi networks around on the right" width="70%">
</div>

The same four pages are in the panel's Network tab and in the Network addon.

- **Wi-Fi:** the networks around, with the saved ones first. Click one to connect or disconnect; a new one asks for its password right there, and again if it was wrong. Point at a saved one and use the bin to forget it. The switch turns Wi-Fi on or off.
- **Ethernet:** each network port, its speed and address, and whether there's a cable in it. Click to connect or disconnect.
- **VPN:** the ones you have, to switch on or off or forget, and Add from a file for a WireGuard (`.conf`) or OpenVPN (`.ovpn`) one. A new one waits for you to switch it on. Those that belong to another program, such as Tailscale or NetBird, are only shown.
- **Proxy:** off, manual (web, SOCKS and the addresses to leave out) or automatic. It's KDE's own setting, the same as in System Settings, so it's for apps that follow it, such as Dolphin and Chrome. Firefox and the terminal have their own.

With [Waldrich Network](https://github.com/jvwaldrich0/waldrich-network) installed, a line below them opens it, to see which programs use the network and who else is in it. Turn on *Tell me when a new device appears* there, and that line and a dot on the addon say how many are new until you looked. The island itself asks nothing of your network.

Hidden networks, company ones that ask for a user name (802.1X) and other kinds of VPN are set up in System Settings. When a saved network or a VPN needs a password again, Plasma's own window asks for it.

## Search

The island opens into a search box with the apps you use most. Type to find apps, open windows, files and folders, settings, sums and conversions, or a command to run. With the Meta key [handed over](#its-keys-and-what-it-looks-through), it's Meta, a few letters and Enter.

<p align="center">
<img src="docs/search.webp" alt="The island open as a search box, with the apps used most in two rows below it" width="820">
</p>

| Key | |
|---|---|
| Arrows | Move through the apps or the results |
| Enter | Opens the picked one, or copies the answer of a sum |
| Tab | Goes through what else the picked one can do, then on to the next |
| Esc, or the search key again | Closes it |

The apps of Waldrich are found too, without the island knowing which are installed: each one answers by itself, as the [protocol](https://github.com/jvwaldrich0/waldrich/blob/main/docs/protocol.md) says. With [Contacts](https://github.com/jvwaldrich0/waldrich-contacts), for example, type part of a name, a company or a phone number. An app that you install meanwhile is there the next time you open the search, and one that doesn't answer holds it up for less than a second.

What has the name you typed comes first, before apps that only fit loosely, and what's on show stays where it is while more comes in.

<p align="center">
<img src="docs/search-files.webp" alt="Files and folders found by name without the file index, then an event of the calendar" width="820">
</p>

- **Files and folders** come from Plasma's file index (Baloo). While it's off or still being built, the island looks for names in your home folder itself, and says so: for at most a second and a half, eight folders deep, nearest first. It leaves out hidden folders, links, network drives and what you keep out of the index, and forgets the names when the search closes. Turn it off in Settings → Behaviour → Search.
- **Commands** run only when you press Enter on them; Tab picks a terminal for them. One with an option or a path, like `ls -la`, comes first, any other last. Commands with `sudo` and the like aren't offered.

Below the apps you use most are up to five things you used last in the apps that tell, such as files and games, as many as fit. They are asked only when the search opens. Turn them off in Settings → Behaviour → Search.

### Ask Claude

The search can offer to ask Claude, right after the apps and settings it finds, or first when it finds none. Pick it, press Enter and the search box comes off the island as a floating window, with the answer written into it as it arrives. It answers with the newest Sonnet, and can look things up on the web.

<div align="center">
<img src="docs/ask.webp" alt="A question asked from the search, answered in a floating window below the island, with buttons to pin, minimise and close it" width="720">
</div>

- **The terminal**, if you allow it in Settings: ask about your computer, or for something to be done on it. Commands that only look things up run by themselves. Any other shows in the window first, exactly as it would run, and waits for Run (<kbd>Ctrl</kbd>+<kbd>Enter</kbd>), Don't, or Run all in this conversation.

<div align="center">
<img src="docs/ask-terminal.webp" alt="Claude counted the screenshots by itself and waits for permission to move them, with the command and the buttons Run, Run all in this conversation and Don't" width="720">
</div>

- **Go on asking** in the line at the bottom. The button beside it stops an answer.
- **Pin** keeps the window in front. Without it, picking another window folds it into the island.
- **Minimise**, or Esc, folds it into the island too. A star there turns while Claude is working and gets a green dot when there's an answer to read, or an orange one when a command waits for you; click it to bring the window back.
- **Close** forgets the conversation. Nothing of it is saved.
- Drag it by its top to move it.

It's off until you turn it on in Settings → Behaviour → Search. It needs [Claude Code](https://code.claude.com) installed and signed in, and each question counts towards your plan's limits.

### Speak to it

Press Meta+Space and talk: "abra o Spotify", "quais aplicativos temos?". The island listens until you pause for a second and a half, or until you press Meta+Space or Enter. What it heard shows for a moment and goes to Claude; another Meta+Space goes on with the same conversation. Esc turns the microphone off and sends nothing, and typing turns it into a search.

- An installed app opens at once, and commands that only look things up run by themselves.
- Anything else, such as deleting, moving, installing or changing a setting, shows the exact command and waits for your click. Saying yes isn't enough, and there is no "Run all" in a conversation with something spoken in it.
- It takes any voice near the microphone for yours.

It understands Portuguese, for now. It needs "Ask Claude from the search" turned on, the terminal for anything but questions, `pw-record`, and [faster-whisper](https://github.com/SYSTRAN/faster-whisper) with its `large-v3-turbo` model. Installing the island sets those up in `~/.local/share/whisper/venv`; from a package, run `waldrich-island-whisper` once. The speech becomes text on your computer.

### Its keys and what it looks through

Alt+Space belongs to KRunner until you hand it over: Settings → Behaviour → Search has a button for it, and one for the Meta key on its own. KRunner keeps its other keys, such as Alt+F2.

It finds what KRunner finds, since it asks the same sources. Choose them in System Settings → Search, or with "Choose what it searches…" in the same place. An app turned off there isn't asked what was used last either, and neither are your folders looked through with File Search off.

## Shortcuts

Every shortcut of the desktop in one list, by app, to look up and to change. Search it by what a shortcut does, whose it is or its keys: `meta+e` finds what has them.

<p align="center">
<img src="docs/shortcuts.webp" alt="The list of shortcuts, asking before Meta+E is taken from Dolphin" width="720">
</p>

| Key | |
|---|---|
| Up and Down | Pick a shortcut |
| Enter | Waits for its new keys; Esc leaves it as it is |
| Tab | Goes through its keys, one more, and back to its first ones |
| Delete | Removes the keys picked with Tab |
| Ctrl+Z | Takes the last change back |
| Esc | Closes the list |

- Keys that something else has are only taken after you agree, and it says what loses them. The same goes for keys most apps use, like Ctrl+C. Keys needed for typing are refused.
- The changes go through Plasma's own shortcut service, so System Settings shows the same. The island's keys that only work inside it are listed too, but can't be changed.
- Open it from the search as "shortcuts", from Settings → Shortcuts, or with keys of your own. A button there gives it Meta+Tab, after telling whose that is. It can be turned off there.
- An app that never registered a shortcut with Plasma isn't in the list, nor are the ones inside apps.
- It was tried in nested KWin sessions on Wayland and Xwayland, not in a real X11 session.

## Window layouts

Drag a window to the island and it turns into your layouts. The tile under the pointer lights up, a preview grows out of it to the place it stands for, and letting go puts the window there. Layouts that don't fit side by side go in more rows.

<p align="center">
<img src="docs/layouts.webp" alt="A window held over the island, which shows seven layouts in two rows; the middle tile is lit and its place between two snapped windows is previewed" width="820">
</p>

| While dragging | |
|---|---|
| Hold Alt | The window fills every tile from the one you were on to the one you're on now |
| Hold Ctrl | The tiles of the layout in use show on the screen itself, to drop on (or always, or never) |
| Touch the left, right or bottom edge | Snaps to the nearest tile of the layout in use |
| Drag a snapped window away | It gets its own size back |
| Esc | Leaves the window where it was |

Each screen remembers the layout last used on it. The island opens its layouts only on its own screen; Ctrl and the edges work on all of them.

Draw your layouts in Settings → Window layouts, on the page or over the whole screen: click a tile to split it, hold Ctrl to split the other way, right-click to take a tile out, and drag the edges between tiles. There you also set the gap between windows, the gap around the screen (up to 400 px, enough to keep windows clear of addons in the corners), how close to the island a window has to come, the size of the drawings and the speed of the preview. **Copy as text** and **Paste from text** move layouts between computers, and read what Tiling Shell and KZones save. If you have KZones, one button brings its layouts and gaps over; turn KZones off after that, or both will act on the same drag.

<p align="center">
<img src="docs/settings-layouts.webp" alt="Window layouts settings: seven layouts as cards, the editor with three numbered tiles, and sliders for the reach, the size and the gap" width="520">
</p>

Ctrl+Alt+arrows move the active window from tile to tile and Ctrl+Alt+D goes to the next layout. Meta+Shift+Space puts every window in a tile. More actions, such as a key per tile or one per layout, wait for keys in System Settings → Shortcuts → KWin, under "Island layouts".

The idea comes from [Tiling Shell](https://github.com/domferr/tilingshell) for GNOME and [KZones](https://github.com/gerritdevriese/kzones). The code here is its own.

## Top bar

Maximize a window and the island and its addons melt into one bar along the top of the screen, with the window right below it. Restore the window and they come apart again.

<div align="center">
<img src="docs/topbar.webp" alt="A window is maximized and the island and its addons join into one bar above it; the music peek opens from the bar, a message drops off it, and a double click brings everything apart again" width="820">
<img src="docs/topbar-peek.webp" alt="Pointing at the song in the bar: the cover, the player buttons and the seek bar hang below it" width="49%">
<img src="docs/topbar-alert.webp" alt="A message that came off the bar's lower edge as a floating island" width="49%">
</div>

- It also forms for windows side by side that reach along the whole top, and stays while a smaller window is in front of a maximized one.
- Everything works as before: the panel, the peek and the menu hang from the bar, and a notification drops off its lower edge.
- Double-click an empty part of the bar to restore the window in front, or to maximize it.
- The bar's room at the top is always kept free, so windows are maximized below it in one go. Your window layouts stay where they were if their gap around the screen is wider than the bar; with a smaller gap, tiles at the top now start below it.
- With the top bar off, nothing is reserved: windows go under the island. [Waldrich Dock](https://github.com/jvwaldrich0/waldrich-dock) on the top edge still starts below it.
- It's only on the island's screen, and folds away behind full-screen apps. On X11 there's no room kept when another screen is right above that one.

It's on from the start. Turn it off, or keep the screen's corners square below it, in Settings → Look.

<p align="center">
<img src="docs/settings-topbar.webp" alt="Look settings: with maximized windows, join the island and the addons into a top bar, and round the screen's corners below it" width="520">
</p>

## Make it yours

The gear button in the panel opens Settings.

<div align="center">
<img src="docs/look-light.webp" alt="Floating pill in light colours with a pink accent" width="49%">
<img src="docs/look-navy.webp" alt="Floating pill in navy with a light blue accent" width="49%">
<img src="docs/settings-look.webp" alt="Look settings: style, accent colour, island colour and opacity" width="49%">
<img src="docs/settings-size.webp" alt="The size slider, with the switch that keeps the proportion when the resolution changes" width="49%">
<img src="docs/settings-alerts.webp" alt="Alerts settings: which ones show, and the notification sound and its volume" width="49%">
<img src="docs/settings-catholic.webp" alt="Catholic prayer settings: language, rosary and the time of each Hour" width="49%">
</div>

| | What you can change |
|---|---|
| **Style** | **Notch**, grown out of the top edge; **Float**, a pill with a gap to the edge; or **Rect**, on the edge with straight corners. The panel, the notifications, the top bar and the addons follow it, and switching animates. |
| **Colours** | Dark, light, Plasma's colour scheme, or any colour you pick; text turns dark or light to stay readable. Any accent colour, and music controls can take the cover's. With a look applied by `waldrich-look`, from [Vitro](https://github.com/jvwaldrich0/vitro), the accent and dark or light follow it until you pick your own; reduced motion and high contrast too. |
| **Opacity** | See-through, with KWin's blur behind it if you want. The blur strength slider changes KWin's own setting, so it affects every blurred window. |
| **Size** | Everything together, the closed island and the open panel each on their own, and the corners. See [Size](#size). |
| **Clock** | 12-hour or 24-hour, and on the closed pill all the time if you like. |
| **When idle** | The next thing worth knowing, or an animation: aurora, wave, fireflies, a pixel cat, or your own GIF or WebP. |
| **Alerts** | Which ones show, their [sound](#sounds), which show over full-screen apps, and which apps are urgent. |
| **Top bar** | Whether the island and the addons join into one with maximized windows, and the round corners below it. |
| **Addons** | Which ones, where, in what order and with what in them. See [Addons](#addons). |
| **Sidebars** | Which side, with what in it, in what order, and how it opens. See [Sidebars](#sidebars). |
| **Panel** | Its icons, quick links, calendars, weather and Catholic prayer. |

### Size

<div align="center">
<img src="docs/sizes.webp" alt="The same island and addons at 75, 100 and 135 percent" width="820">
</div>

- **Size** goes from 60 to 200% and takes the island, the addons, the panel and the popups with it. It stops where the panel would no longer fit the screen.
- **Another resolution or monitor:** the island keeps the share of the screen it had where you chose its size. On its own it never shrinks below 70%, so the text stays readable. Turn this off with "Keep the same proportion when the resolution changes".
- **Height when closed** goes from 20 to 80 px. The addons have their own, in Settings → Addons, and the same height until you move either one.
- **Popup height**, in Settings → Addons, makes the addons' popups up to twice as tall, as far as the screen allows. It's for the ones with lists, text or graphs, such as the clipboard, notes, notifications and System; the others are as tall as what they show.
- **Width when closed** goes up to 760 px, set apart for when it's idle and for music or a timer.
- **The open panel** goes from 800 to 1200 px wide, as far as the screen allows, and from 380 to 640 px tall. It opens while you move the sliders, to show the size. Home and Screens are only as tall as what's in them.
- **Reset these sizes** puts the closed and the open sizes back.

### Sounds

- A notification makes a short sound. Pick one in Settings → Alerts and you hear it right away; the volume is there too. You can also use an audio file of yours, or none.
- There are twenty-four: iPhone style, Glass, Marimba, Drop, Water drop, Raindrops, Bubbles, Pop, Bell, Triangle, Doorbell, Wind chimes, Singing bowl, Piano, Harp, Kalimba, Xylophone, Flute, Whistle, Bird, Knock, Arcade, Sonar and Dawn.
- They're all made from scratch by [`tools/chimes.py`](tools/chimes.py). iPhone style is three quick notes in that manner, with a tune of its own; Apple's recordings aren't included.
- It stays quiet under do not disturb, for notifications an app marks as minor or silent, and when one only updates another.
- An app that plays its own sound still does. If you hear two, turn off that app's.

### Calendar

- Public holidays and festivals come from Google's public holiday calendar for your country. That's the country your weather location is in, or else the one from your system language (en_IN gives India, for example). Pick another country, or turn festivals or holidays off, in Settings → Calendar.
- For your own events, paste your calendar's secret iCal address. In Google Calendar it's under Settings → your calendar → Integrate calendar → Secret address in iCal format. The address is kept in the settings file and never shown or logged.
- No secret address there (some companies turn it off)? Sign in with Google in Settings → Calendar instead. It needs a client of your own, once: in the [Google Cloud console](https://console.cloud.google.com), make a project, enable the Google Calendar API, set up the Google Auth Platform (audience *Internal* for a company account), create a client of the type *Desktop app* and download its JSON. The island only asks to read calendars and shows your main one, from three months back to a year ahead. The client and the sign-in are kept in your wallet, so the JSON can be deleted afterwards. With an *External* app still in testing, Google ends the sign-in every 7 days.
- With [Waldrich Calendar](https://github.com/jvwaldrich0/waldrich-calendar) installed, its events show here too, beside the ones above. An event in both shows once, and a Google calendar or address that the app already synchronizes isn't downloaded again; if the app's sign-in ends, the island uses its own. The 5-minute alert is left out for events that the app reminds of.
- With [Waldrich Contacts](https://github.com/jvwaldrich0/waldrich-contacts) installed, birthdays show on their day, from a year ago to a year ahead, unless a calendar of yours has them already.

### What's playing?

A button in the corner of the Music tab that tells which song is playing, for what has no title of its own: a film, a game, a stream. It's off until you turn it on in Settings → Behaviour.

<div align="center">
<img src="docs/recognition.webp" alt="The Music tab with the answer in its corner: the song's title and artist, and buttons to search for it, open Shazam's page and copy it" width="720">
</div>

- It needs [SongRec](https://github.com/marin-m/SongRec), whose package is called `songrec`, and `parec` from `libpulse` (`pulseaudio-utils` on Debian and Ubuntu). What's missing is said after a press; nothing is installed for you.
- A press listens for ten seconds to what the computer plays, or to the microphone if you choose that in the settings, with a red bar and a **Stop**. Closing the panel or going to another tab stops it too.
- SongRec then sends a fingerprint of the sound to Shazam: a list of its strongest notes, not the sound. With nothing to hear, nothing is sent. The sound is never on the disk.
- The answer stays until you close it or ask again, and isn't saved. **Search** and **Shazam** open your browser, only when you click them.
- It was tried with a made-up SongRec, not yet with Shazam itself, and with made-up sounds instead of a real speaker or microphone.

### Catholic prayer

- Both parts are off by default, each with its own switch in Settings → Catholic prayer.
- **Rosary:** a tab with the five decades, one prayer at a time, with the day's mysteries already chosen (you can pick others). <kbd>Space</kbd> or <kbd>→</kbd> goes on, <kbd>←</kbd> goes back. Closing the panel keeps your place until the island is restarted.
- **Liturgy of the Hours:** the Hours you pray, at the times you set, on Home, with an alert at each. Clicking one opens the day's text in your browser: [Universalis](https://universalis.com) in English, [Liturgia das Horas Online](https://liturgiadashoras.online) in Portuguese. The texts aren't included, since the translations are copyrighted.
- The prayers are in English or Portuguese, following your system language and then the country of your weather location, or your own choice.

## On X11

The same build runs on both; it picks the right way when it starts. X11 has no layer shell, so there the island is a borderless window that KWin treats as an on-screen display, centred at the top of the primary screen. What differs:

- A tab you type in (clipboard history, notes, To-Do, Passwords) takes the keyboard as soon as it shows, and closing the panel gives it back to the window you were in.
- While KWin's compositing is off (Alt+Shift+F12), nothing can be see-through, so the island is clipped to its shape and its edges look rougher.
- For KWin, clicking anything in a sidebar makes it the active window. The keyboard still stays with the window you were typing in.
- The styles, the sizes and the sidebars were checked in nested sessions, on Wayland and through Xwayland, not yet in a real X11 session.

## Privacy

The island has no account of its own. What you write and what you copy stays on your computer. These are the services the island talks to, and what each one gets:

| For | It asks | And sends |
|---|---|---|
| Weather | [Open-Meteo](https://open-meteo.com) | Your coordinates, or the city you typed |
| Your location | geojs.io, or nobody if you set a city | Your IP address |
| A missing place name | BigDataCloud | Your coordinates |
| Holidays and your events | Google's public holiday calendar, and the calendar addresses you paste | The country of the holidays |
| Your Google calendar, once you sign in | Google, through your own Google Cloud client | Your sign-in, which can only read calendars |
| Lyrics, while they're on screen | [BetterLyrics](https://lyrics-api.boidu.dev) (also for QQ Music), [lrc.red](https://lrc.red), then [LRCLIB](https://lrclib.net) | Artist, title, album and length |
| What's playing? (off by default) | Shazam, which is Apple's, through your own SongRec, once for each press of the button | A fingerprint of ten seconds of sound and the time. SongRec sends a made-up place, not yours. **Search** opens DuckDuckGo with the title and artist, when you click it |
| The cover | The address your player gives, or the iTunes Search API when it gives none | Artist and title, to iTunes only |
| Is the internet up? | ping.archlinux.org, once a minute while Wi-Fi is on | Nothing else |
| Claude usage (off by default) | Anthropic, by running your own Claude Code's `/usage` every 5 minutes | Whatever Claude Code sends; the island never opens your sign-in |
| Ask Claude in the search (off by default) | Anthropic, by running your own Claude Code, only when you press Enter on it or speak to it | Your question, as text and never the sound, and the conversation in that window. Claude Code runs without your settings and with no tools but its web search. With the terminal on, also the names of your installed apps, the commands it runs and what they print. The island never opens your sign-in |
| The assistant and the translator in the sidebar (off by default) | The one you choose: Anthropic, through your Claude Code or with your key; an Ollama; or an address you type. Only when you send a question, and for the list of models while you set it up | What you type and the conversation so far, or the text to translate, and your key to the address it's for |
| Crypto prices (off by default) | [Kraken](https://www.kraken.com), every 5 minutes | The symbols you follow |
| Metal prices (off by default) | [gold-api.com](https://gold-api.com), every 10 minutes | The metals you follow |
| B3 stocks (off by default) | [brapi.dev](https://brapi.dev), every 30 minutes or more, and once at each start for the logos | The symbols you follow and your own key |
| US stocks (off by default) | [Twelve Data](https://twelvedata.com), every 10 minutes or more | The symbols you follow and your own key |
| News about what you follow (off by default, with the prices) | [Google News](https://news.google.com), when you open the Market prices popup, at most every 15 minutes | The names and symbols you follow |
| Exchange rates, for prices in another currency | [Frankfurter](https://frankfurter.dev), twice a day | Nothing |
| Currency conversions in the search | The European Central Bank, through KDE's unit converter, which gets the day's rates | Nothing else |
| Waiting updates (off by default) | Your Arch mirrors, through `checkupdates` | Nothing else |
| Earthquakes (Indonesia only) | BMKG's public list, every 2 minutes | Nothing; the distance is worked out on your computer |

Lyrics, each lyrics source and cover lookups can be turned off in Settings → Behaviour. The Liturgy of the Hours sends nothing until you click an hour. Codex's usage and KDE Connect are read on your computer. Prices are asked for only while the Market prices addon is on and the island is showing: turn it off in Settings → Addons, or remove an item to stop asking for it.

<details>
<summary><b>Where things are stored</b></summary>

| What | Where |
|---|---|
| Settings | `~/.config/waldrich-island.conf` (only you can read it, since it can hold calendar addresses and your keys for stock prices) |
| Clipboard history | `~/.local/share/waldrich-island/clipboard` |
| Notes | `~/.local/share/waldrich-island/notes`, one text file per note |
| To-Do list | `~/.local/share/waldrich-island/todo.json`, or in [Waldrich Tasks](https://github.com/jvwaldrich0/waldrich-tasks) when it is installed: the island then shows what is due today or overdue there |
| Timers | Nowhere, or in [Waldrich Clock](https://github.com/jvwaldrich0/waldrich-clock) when it is installed |
| Passwords | Nothing is kept here. They stay in [Waldrich KeePass](https://github.com/jvwaldrich0/waldrich-keepass) |
| Saved notifications | `~/.local/share/waldrich-island/notifications.json` (only you can read it, since it holds message text) |

</details>

## Contributing

Bug reports, ideas and pull requests are welcome; [CONTRIBUTING.md](CONTRIBUTING.md) has the details. Run the tests with:

```sh
cd build && ctest
```

## References

- [Dynamic Island](https://github.com/Alnyz/dynamic-island) by Alnyz and its contributors (MIT): this project started from its code.
- Its [Plasma 5 port](https://github.com/Alnyz/dynamic-island/tree/port/plasma5-x11) by [@viktorg1](https://github.com/viktorg1): the approach the X11 support follows.
- Notchy and the Dynamic Island on Apple's devices: the idea.
- The coin icons are from [cryptocurrency-icons](https://github.com/spothq/cryptocurrency-icons) (CC0), and EURC's is made from its USDC. Logos belong to their companies and are not part of this project.
- The notification sounds are made from scratch by [`tools/chimes.py`](tools/chimes.py).

## License

[MIT](LICENSE). Not affiliated with KDE or Apple.

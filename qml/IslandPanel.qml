import QtQuick

// The panel with everything the island holds. The island opens it whole; an addon's popup shows one
// of its tabs on its own (bare).
HomePanel {
    id: panel
    required property var island
    songClock: panel.island.songClock
    showJoin: panel.island.glances.meetings !== false
    onLinkRequested: url => {
        panel.closeRequested()
        panel.island.linkRequested(url)
    }
    shelf: panel.island.shelf
    onShelfChanged: panel.island.shelf = shelf
    convertible: panel.island.convertible
    onConvertRequested: files => {
        panel.closeRequested()
        panel.island.convertRequested(files)
    }
    links: panel.island.links
    colors: panel.island.colors
    onColorPickRequested: {
        panel.closeRequested()
        panel.island.colorPickRequested()
    }
    onCopyRequested: text => panel.island.copyRequested(text)
    clipboard: panel.island.clipboard
    notes: panel.island.notes
    todos: panel.island.todos
    vault: panel.island.vault
    graphics: panel.island.graphics
    updatePackages: panel.island.updatePackages
    btDevices: panel.island.btDevices
    bluetooth: panel.island.bluetooth
    network: panel.island.network
    proxy: panel.island.proxy
    screens: panel.island.screens
    night: panel.island.night
    onUpgradeRequested: {
        panel.closeRequested()
        panel.island.upgradeRequested()
    }
    lyrics: panel.island.lyrics
    finder: panel.island.finder
    holidays: panel.island.holidays
    observances: panel.island.observances
    history: panel.island.history
    newNotifications: panel.island.newNotifications
    onNotificationsLeft: panel.island.notificationsLeft()
    onNotificationClicked: (entry, origin) => {
        panel.closeRequested()
        panel.island.notificationClicked(entry, origin)
    }
    pinned: panel.island.pinned
    // An addon's popup is the addon's own.
    tabsOff: panel.bare ? [] : panel.island.tabsOff
    onPinnedPicked: keys => panel.island.pinnedPicked(keys)
    onQuickHiddenPicked: keys => panel.island.quickHiddenPicked(keys)
    player: panel.island.player
    playerChoices: panel.island.playerChoices
    onPlayerPicked: p => panel.island.playerPicked(p)
    artUrl: panel.island.artUrl
    musicTint: panel.island.coverTinted ? panel.island.coverTint : palette.brightText
    accentTint: panel.island.musicTint
    timer: panel.island.timer
    weather: panel.island.weather
    calendar: panel.island.calendar
    hours: panel.island.hours
    rosary: panel.island.rosary
    now: panel.island.now
    showQuickButtons: panel.island.systemControls
    quickHidden: panel.island.quickHidden
    showTime: panel.island.panelTime
    showDate: panel.island.panelDate
    hour12: panel.island.hour12
    sound: panel.island.sound
    onSettingsRequested: {
        panel.closeRequested()
        panel.island.settingsRequested()
    }
}

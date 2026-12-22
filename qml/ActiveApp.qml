import QtQuick
import org.kde.taskmanager as TaskManager
import Island

// The app in front, for the Global menu addon: its name, icon, menus and what its window can do.
Item {
    id: app
    // While the island has the keyboard no app is in front; the last one stays.
    property bool held: false
    property string name: ""
    property var icon: ""
    // Changes with the window.
    property string key: ""
    // For A.windowEntries().
    property var can: ({})
    property alias menus: bar.menus
    signal loaded(int id, var entries)
    signal stale()

    function load(id, opening) { bar.load(id, opening) }
    function pick(id) { bar.pick(id) }
    function shut(id) { bar.shut(id) }
    function run(what) {
        const at = tasks.activeTask
        if (!at.valid)
            return
        if (what === "new")
            tasks.requestNewInstance(at)
        else if (what === "minimize")
            tasks.requestToggleMinimized(at)
        else if (what === "maximize")
            tasks.requestToggleMaximized(at)
        else if (what === "fullscreen")
            tasks.requestToggleFullScreen(at)
        else if (what === "close")
            tasks.requestClose(at)
    }

    AppMenu {
        id: bar
        enabled: true
        onLoaded: (id, entries) => app.loaded(id, entries)
        onStale: app.stale()
    }
    TaskManager.TasksModel {
        id: tasks
        // A group has no menu of its own.
        groupMode: TaskManager.TasksModel.GroupDisabled
        onActiveTaskChanged: app.look()
        onDataChanged: (first, last) => {
            const at = tasks.activeTask
            if (at.valid && at.row >= first.row && at.row <= last.row)
                app.look()
        }
    }
    function look() {
        // Between two windows there is a moment with none in front.
        soon.interval = tasks.activeTask.valid ? 30 : 250
        soon.restart()
    }
    onHeldChanged: look()
    Timer {
        id: soon
        interval: 30
        running: true
        onTriggered: app.read()
    }
    function read() {
        const at = tasks.activeTask
        const roles = TaskManager.AbstractTasksModel
        if (!at.valid) {
            if (!held) {
                bar.follow("", "")
                key = name = icon = ""
            }
            return
        }
        const get = role => tasks.data(at, role)
        const id = String(get(roles.WinIdList))
        name = get(roles.AppName) || get(Qt.DisplayRole) || ""
        icon = get(Qt.DecorationRole)
        can = {
            fresh: get(roles.CanLaunchNewInstance) === true, minimize: get(roles.IsMinimizable) === true,
            maximize: get(roles.IsMaximizable) === true, maximized: get(roles.IsMaximized) === true,
            fullScreen: get(roles.IsFullScreenable) === true, close: get(roles.IsClosable) === true
        }
        bar.follow(get(roles.ApplicationMenuServiceName) || "", get(roles.ApplicationMenuObjectPath) || "")
        key = id
    }
}

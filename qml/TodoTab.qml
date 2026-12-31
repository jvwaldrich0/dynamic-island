import QtQuick

// The To-Do list with its TodoStore.
TodoList {
    id: tab
    required property var store
    // The UndoBar a deleted task can be brought back from.
    required property var undo
    // One is being opened in Waldrich Tasks.
    signal opened()
    items: store.items
    addItem: text => store.add(text)
    setDone: (id, done) => store.setDone(id, done)
    removeItem: id => {
        const removed = store.remove(id)
        if (removed.item)
            undo.offer("Task deleted", () => tab.store.restore(removed))
    }
    clearDone: () => store.clearDone()
    openItem: store.linked ? id => {
        store.show(id)
        opened()
    } : null
}

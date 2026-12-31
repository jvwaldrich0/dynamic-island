cmake_minimum_required(VERSION 3.24)
project(waldrich-island LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Gui Quick QuickTest DBus Network Widgets ShaderTools Concurrent)
find_package(KF6CalendarCore REQUIRED)
find_package(KF6GuiAddons REQUIRED)
find_package(KF6Config REQUIRED)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6IdleTime REQUIRED)
find_package(KF6GlobalAccel REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6Runner REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6KIO REQUIRED)
find_package(PlasmaActivities REQUIRED)
find_package(PlasmaActivitiesStats REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(DBUS1 REQUIRED IMPORTED_TARGET dbus-1)
pkg_check_modules(XCB REQUIRED IMPORTED_TARGET xcb xcb-shape)
find_package(LayerShellQt REQUIRED)
find_package(Qt6Keychain REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)

qt_add_executable(waldrich-island src/main.cpp src/x11window.h src/x11window.cpp)
set_source_files_properties(qml/Motion.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(waldrich-island
    URI Island
    SOURCES src/networkcontrol.h src/networkcontrol.cpp src/proxysettings.h src/proxysettings.cpp src/inputregion.h src/inputregion.cpp src/notifier.h src/notifier.cpp src/systemstatus.h src/systemstatus.cpp src/systemstats.h src/systemstats.cpp src/appconfig.h src/appconfig.cpp src/calendarsource.h src/calendarsource.cpp src/googleaccount.h src/googleaccount.cpp src/wallet.h src/wallet.cpp src/answerstream.h src/answerstream.cpp src/assistant.h src/assistant.cpp src/clipboardhistory.h src/clipboardhistory.cpp src/notesstore.h src/notesstore.cpp src/todostore.h src/todostore.cpp src/clocklink.h src/clocklink.cpp src/calendarlink.h src/calendarlink.cpp src/contactslink.h src/contactslink.cpp src/logslink.h src/logslink.cpp src/diskslink.h src/diskslink.cpp src/storelink.h src/storelink.cpp src/backuplink.h src/backuplink.cpp src/gameslink.h src/gameslink.cpp src/firewalllink.h src/firewalllink.cpp src/networklink.h src/networklink.cpp src/vaultlink.h src/vaultlink.cpp src/covercolor.h src/covercolor.cpp src/blursettings.h src/blursettings.cpp src/windowactivator.h src/windowactivator.cpp src/imageopener.h src/imageopener.cpp src/converter.h src/converter.cpp src/notificationwatcher.h src/notificationwatcher.cpp src/notificationlog.h src/notificationlog.cpp src/bluetoothwatcher.h src/bluetoothwatcher.cpp src/plasmasettings.h src/plasmasettings.cpp src/camerawatcher.h src/camerawatcher.cpp src/capslockwatcher.h src/capslockwatcher.cpp src/updateswatcher.h src/updateswatcher.cpp src/jobwatcher.h src/jobwatcher.cpp src/kwinscript.h src/kwinscript.cpp src/fullscreenwatcher.h src/fullscreenwatcher.cpp src/windowtiler.h src/windowtiler.cpp src/panelshortcut.h src/panelshortcut.cpp src/shortcutlist.h src/shortcutlist.cpp src/edgewatcher.h src/edgewatcher.cpp src/appsearch.h src/appsearch.cpp src/filefinder.h src/filefinder.cpp src/claudechat.h src/claudechat.cpp src/voiceinput.h src/voiceinput.cpp src/imagetext.h src/imagetext.cpp src/songfinder.h src/songfinder.cpp src/mpriseeks.h src/mpriseeks.cpp src/soundplayer.h src/soundplayer.cpp src/trayhost.h src/trayhost.cpp src/traymenu.h src/traymenu.cpp src/claudeusage.h src/claudeusage.cpp src/codexusage.h src/codexusage.cpp src/virtualdesktops.h src/virtualdesktops.cpp src/kdeconnect.h src/kdeconnect.cpp src/nvidiastats.h src/nvidiastats.cpp src/usersession.h src/usersession.cpp src/appmenu.h src/appmenu.cpp src/screenbrightness.h src/screenbrightness.cpp src/nightlight.h src/nightlight.cpp src/waldrichlook.h src/waldrichlook.cpp src/shell.h src/shell.cpp
    QML_FILES qml/Main.qml qml/logic.js qml/PlayerSource.qml qml/MprisPlayers.qml qml/Bars.qml qml/Island.qml qml/ControlButton.qml qml/CoverArt.qml qml/MusicPlayer.qml qml/ShortcutsWindow.qml qml/SongCard.qml qml/HomePanel.qml qml/TimerModel.qml qml/TimerCard.qml qml/QuickButtons.qml qml/weather.js qml/WeatherSource.qml qml/WeatherCard.qml qml/MonthCalendar.qml qml/UpNext.qml qml/MusicCard.qml qml/Prefs.qml qml/Tape.qml qml/TimerTab.qml qml/Pill.qml qml/PixelCat.qml qml/IdleArt.qml qml/VolumeSlider.qml qml/Mixer.qml qml/SoundSource.qml qml/SettingsWindow.qml qml/ClipboardTab.qml qml/NotesTab.qml qml/AlertView.qml qml/ShelfTab.qml qml/QuickLinksTab.qml qml/ColorTab.qml qml/JobsModel.qml qml/JobTile.qml qml/JobRow.qml qml/JobsCard.qml qml/FailuresCard.qml qml/DisksCard.qml qml/StoreCard.qml qml/BackupCard.qml qml/GamesCard.qml qml/FirewallCard.qml qml/NotificationHistory.qml qml/NotificationsTab.qml qml/TodoList.qml qml/VaultTab.qml qml/LyricsSource.qml qml/LyricsView.qml qml/UpdatesTab.qml qml/Slide.qml qml/TourCard.qml qml/PillMenu.qml qml/PeekSeekBar.qml qml/LivePosition.qml qml/CoverFlyer.qml qml/HoursCard.qml qml/catholic.js qml/HoursSource.qml qml/RosaryModel.qml qml/RosaryTab.qml qml/SystemTab.qml qml/addons.js qml/NotchShape.qml qml/AddonBar.qml qml/TopBar.qml qml/AddonPod.qml qml/AddonChip.qml qml/AddonsSettings.qml qml/AddonArranger.qml qml/AddonPopup.qml qml/GpuCard.qml qml/ProfileCard.qml qml/SessionCard.qml qml/IslandPanel.qml qml/TrayIcons.qml qml/UsageDetail.qml qml/DesktopMarks.qml qml/PhoneCard.qml qml/market.js qml/PriceSource.qml qml/NewsSource.qml qml/PriceTicker.qml qml/PriceIcon.qml qml/BluetoothCard.qml qml/BluetoothTab.qml qml/NetworkTab.qml qml/IconPicker.qml qml/DeviceRow.qml qml/SlideSwitch.qml qml/PricesCard.qml qml/UsageRing.qml qml/ActiveApp.qml qml/MenuTitles.qml qml/MenuCard.qml qml/tiles.js qml/Tiling.qml qml/LayoutThumb.qml qml/TileChoices.qml qml/TileOverlay.qml qml/LayoutEditor.qml qml/LayoutEditorWindow.qml qml/TilingSettings.qml qml/search.js qml/shortcuts.js qml/SearchBox.qml qml/chat.js qml/Conversation.qml qml/Sparkle.qml qml/ChatTurn.qml qml/ChatCard.qml qml/ChatWindow.qml qml/sidebar.js qml/Sidebars.qml qml/Sidebar.qml qml/SidebarPanel.qml qml/SidebarsSettings.qml qml/SidebarHubs.qml qml/ProviderSetup.qml qml/AssistantHub.qml qml/TranslatorHub.qml qml/TranslatorPart.qml qml/DictationHub.qml qml/DictationPart.qml qml/ImageTextHub.qml qml/ImageTextPart.qml qml/ImageTextSettings.qml qml/TextArea.qml qml/PartHead.qml qml/CopyButton.qml qml/translate.js qml/AssistantSource.qml qml/AssistantPart.qml qml/AssistantSettings.qml qml/ChatInput.qml qml/ChatList.qml qml/PartsArranger.qml qml/TodoTab.qml qml/UndoBar.qml qml/FocusRing.qml qml/SlimScrollBar.qml qml/LightCard.qml qml/Motion.qml
)
target_include_directories(waldrich-island PRIVATE src)
qt_add_resources(waldrich-island "kwin" PREFIX "/" FILES data/voice.py data/kwin/fullscreen.js data/kwin/tiling.js data/kwin/edges.js data/cross.svg data/rosary.svg)
# The coins of the Market prices addon (K.COINS).
file(GLOB COINS RELATIVE ${CMAKE_SOURCE_DIR} CONFIGURE_DEPENDS data/coins/*.svg)
qt_add_resources(waldrich-island "coins" PREFIX "/" FILES ${COINS})
file(GLOB NETWORK RELATIVE ${CMAKE_SOURCE_DIR} CONFIGURE_DEPENDS data/network/*.svg)
qt_add_resources(waldrich-island "network" PREFIX "/" FILES ${NETWORK})
qt_add_shaders(waldrich-island "shaders" PREFIX "/" FILES shaders/aurora.frag shaders/wave.frag shaders/fireflies.frag)
target_link_libraries(waldrich-island PRIVATE Qt6::Widgets Qt6::Quick Qt6::DBus Qt6::Network Qt6::Concurrent KF6::CalendarCore KF6::GuiAddons KF6::ConfigCore KF6::CoreAddons KF6::IdleTime KF6::GlobalAccel KF6::WindowSystem KF6::Runner KF6::Service KF6::KIOGui Plasma::Activities Plasma::ActivitiesStats PkgConfig::DBUS1 PkgConfig::XCB LayerShellQt::Interface qt6keychain)

include(GNUInstallDirs)
install(TARGETS waldrich-island)
# Made by tools/chimes.py.
install(DIRECTORY data/chimes DESTINATION ${CMAKE_INSTALL_DATADIR}/waldrich-island)

# Speak to it (Meta+Space) needs faster-whisper and its model in the user's home. A package installs the
# tool for each user to run once; installing for yourself runs it too, unless WHISPER is off.
option(WHISPER "Install faster-whisper and its model for the current user on cmake --install" ON)
install(PROGRAMS tools/whisper.sh DESTINATION ${CMAKE_INSTALL_BINDIR} RENAME waldrich-island-whisper)
if(WHISPER)
    install(CODE "set(whisper_script \"${CMAKE_SOURCE_DIR}/tools/whisper.sh\")")
    install(CODE [[
        execute_process(COMMAND id -u OUTPUT_VARIABLE uid OUTPUT_STRIP_TRAILING_WHITESPACE)
        if(NOT "$ENV{DESTDIR}" STREQUAL "" OR uid STREQUAL "0")
            message(STATUS "Voice: each user runs waldrich-island-whisper once to set it up")
        else()
            execute_process(COMMAND bash "${whisper_script}" RESULT_VARIABLE failed)
            if(failed)
                message(WARNING "Voice wasn't set up. Everything else is installed; run waldrich-island-whisper to try again.")
            endif()
        endif()
    ]])
endif()

enable_testing()
find_program(QMLTESTRUNNER qmltestrunner HINTS ${QT6_INSTALL_PREFIX}/${QT6_INSTALL_BINS} /usr/lib/qt6/bin REQUIRED)
# One for each file, to run side by side.
file(GLOB QML_TESTS CONFIGURE_DEPENDS ${CMAKE_SOURCE_DIR}/tests/tst_*.qml)
foreach(file ${QML_TESTS})
    get_filename_component(name ${file} NAME_WE)
    string(REPLACE "tst_" "qml_" name ${name})
    add_test(NAME ${name} COMMAND ${QMLTESTRUNNER} -input ${file} -import ${CMAKE_BINARY_DIR})
    # Hidden window: the tests simulate the mouse, and a visible one pops up on screen and catches the real pointer.
    set_tests_properties(${name} PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)
endforeach()
# The longest one first.
set_tests_properties(qml_island PROPERTIES COST 1000)

# Waldrich shows one entry for the island and the dock.
option(MENU_ENTRY "Show the island in the app menu" ON)
if(MENU_ENTRY)
    set(NO_DISPLAY false)
else()
    set(NO_DISPLAY true)
endif()
configure_file(data/waldrich-island.desktop.in waldrich-island.desktop @ONLY)
install(FILES ${CMAKE_BINARY_DIR}/waldrich-island.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# In share, not lib: systemd looks there under any prefix, ~/.local included.
configure_file(data/waldrich-island.service.in waldrich-island.service @ONLY)
install(FILES ${CMAKE_BINARY_DIR}/waldrich-island.service DESTINATION ${CMAKE_INSTALL_DATADIR}/systemd/user)

find_package(Qt6 REQUIRED COMPONENTS Test)
# A private session bus, so the fake players never meet the real ones.
qt_add_executable(tst_mpriseeks tests/cpp/tst_mpriseeks.cpp src/mpriseeks.cpp src/mpriseeks.h)
target_include_directories(tst_mpriseeks PRIVATE src)
target_link_libraries(tst_mpriseeks PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_mpriseeks COMMAND dbus-run-session -- $<TARGET_FILE:tst_mpriseeks>)
qt_add_executable(tst_systemstatus tests/cpp/tst_systemstatus.cpp src/systemstatus.cpp src/systemstatus.h)
target_include_directories(tst_systemstatus PRIVATE src)
target_link_libraries(tst_systemstatus PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::IdleTime)
add_test(NAME cpp_systemstatus COMMAND tst_systemstatus)
qt_add_executable(tst_systemstats tests/cpp/tst_systemstats.cpp src/systemstats.cpp src/systemstats.h src/systemstatus.cpp src/systemstatus.h)
target_include_directories(tst_systemstats PRIVATE src)
target_link_libraries(tst_systemstats PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::IdleTime KF6::ConfigCore)
add_test(NAME cpp_systemstats COMMAND tst_systemstats)

qt_add_executable(tst_calendar tests/cpp/tst_calendar.cpp src/calendarsource.cpp src/calendarsource.h src/calendarlink.cpp src/calendarlink.h src/contactslink.cpp src/contactslink.h src/googleaccount.cpp src/googleaccount.h src/wallet.cpp src/wallet.h)
target_include_directories(tst_calendar PRIVATE src)
target_link_libraries(tst_calendar PRIVATE Qt6::Test Qt6::Network Qt6::DBus Qt6::Qml Qt6::Concurrent KF6::CalendarCore qt6keychain)
add_test(NAME cpp_calendar COMMAND tst_calendar)
# On a bus of its own, with a made-up Waldrich Calendar: never the real one.
qt_add_executable(tst_calendarlink tests/cpp/tst_calendarlink.cpp src/calendarsource.cpp src/calendarsource.h src/calendarlink.cpp src/calendarlink.h src/contactslink.cpp src/contactslink.h src/googleaccount.cpp src/googleaccount.h src/wallet.cpp src/wallet.h)
target_include_directories(tst_calendarlink PRIVATE src)
target_link_libraries(tst_calendarlink PRIVATE Qt6::Test Qt6::Network Qt6::DBus Qt6::Qml Qt6::Concurrent KF6::CalendarCore qt6keychain)
add_test(NAME cpp_calendarlink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_calendarlink>)

# The same with a made-up Waldrich Contacts.
qt_add_executable(tst_contactslink tests/cpp/tst_contactslink.cpp src/calendarsource.cpp src/calendarsource.h src/calendarlink.cpp src/calendarlink.h src/contactslink.cpp src/contactslink.h src/googleaccount.cpp src/googleaccount.h src/wallet.cpp src/wallet.h)
target_include_directories(tst_contactslink PRIVATE src)
target_link_libraries(tst_contactslink PRIVATE Qt6::Test Qt6::Network Qt6::DBus Qt6::Qml Qt6::Concurrent KF6::CalendarCore qt6keychain)
add_test(NAME cpp_contactslink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_contactslink>)

qt_add_executable(tst_appconfig tests/cpp/tst_appconfig.cpp src/appconfig.cpp src/appconfig.h)
target_include_directories(tst_appconfig PRIVATE src)
target_link_libraries(tst_appconfig PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_appconfig COMMAND tst_appconfig)

qt_add_executable(tst_clipboard tests/cpp/tst_clipboard.cpp src/clipboardhistory.cpp src/clipboardhistory.h)
target_include_directories(tst_clipboard PRIVATE src)
target_link_libraries(tst_clipboard PRIVATE Qt6::Test Qt6::Gui Qt6::Qml KF6::GuiAddons)
add_test(NAME cpp_clipboard COMMAND tst_clipboard)

qt_add_executable(tst_notes tests/cpp/tst_notes.cpp src/notesstore.cpp src/notesstore.h)
target_include_directories(tst_notes PRIVATE src)
target_link_libraries(tst_notes PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_notes COMMAND tst_notes)

qt_add_executable(tst_todo tests/cpp/tst_todo.cpp src/todostore.cpp src/todostore.h)
target_include_directories(tst_todo PRIVATE src)
target_link_libraries(tst_todo PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_todo COMMAND tst_todo)
# On a bus of its own, with a made-up Waldrich Clock: never the real one.
qt_add_executable(tst_clock tests/cpp/tst_clock.cpp src/clocklink.cpp src/clocklink.h)
target_include_directories(tst_clock PRIVATE src)
target_link_libraries(tst_clock PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_clock COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_clock>)
# The same with a made-up Waldrich Logs.
qt_add_executable(tst_logslink tests/cpp/tst_logslink.cpp src/logslink.cpp src/logslink.h)
target_include_directories(tst_logslink PRIVATE src)
target_link_libraries(tst_logslink PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_logslink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_logslink>)
# The same with a made-up Waldrich Cleaner.
qt_add_executable(tst_diskslink tests/cpp/tst_diskslink.cpp src/diskslink.cpp src/diskslink.h)
target_include_directories(tst_diskslink PRIVATE src)
target_link_libraries(tst_diskslink PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_diskslink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_diskslink>)

qt_add_executable(tst_storelink tests/cpp/tst_storelink.cpp src/storelink.cpp src/storelink.h)
target_include_directories(tst_storelink PRIVATE src)
target_link_libraries(tst_storelink PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_storelink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_storelink>)

qt_add_executable(tst_backuplink tests/cpp/tst_backuplink.cpp src/backuplink.cpp src/backuplink.h)
target_include_directories(tst_backuplink PRIVATE src)
target_link_libraries(tst_backuplink PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_backuplink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_backuplink>)

qt_add_executable(tst_firewalllink tests/cpp/tst_firewalllink.cpp src/firewalllink.cpp src/firewalllink.h)
target_include_directories(tst_firewalllink PRIVATE src)
target_link_libraries(tst_firewalllink PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_firewalllink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_firewalllink>)

qt_add_executable(tst_gameslink tests/cpp/tst_gameslink.cpp src/gameslink.cpp src/gameslink.h)
target_include_directories(tst_gameslink PRIVATE src)
target_link_libraries(tst_gameslink PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_gameslink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_gameslink>)

qt_add_executable(tst_networklink tests/cpp/tst_networklink.cpp src/networklink.cpp src/networklink.h)
target_include_directories(tst_networklink PRIVATE src)
target_link_libraries(tst_networklink PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_networklink COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_networklink>)
# On a bus of its own, with a made-up Waldrich KeePass: never the real one.
qt_add_executable(tst_vault tests/cpp/tst_vault.cpp src/vaultlink.cpp src/vaultlink.h)
target_include_directories(tst_vault PRIVATE src)
target_link_libraries(tst_vault PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_vault COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_vault>)

qt_add_executable(tst_covercolor tests/cpp/tst_covercolor.cpp src/covercolor.cpp src/covercolor.h)
target_include_directories(tst_covercolor PRIVATE src)
target_link_libraries(tst_covercolor PRIVATE Qt6::Test Qt6::Gui Qt6::Network Qt6::Qml)
add_test(NAME cpp_covercolor COMMAND tst_covercolor)

qt_add_executable(tst_soundplayer tests/cpp/tst_soundplayer.cpp src/soundplayer.cpp src/soundplayer.h)
target_include_directories(tst_soundplayer PRIVATE src)
target_compile_definitions(tst_soundplayer PRIVATE SOURCE_DIR="${CMAKE_SOURCE_DIR}")
target_link_libraries(tst_soundplayer PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_soundplayer COMMAND tst_soundplayer)

qt_add_executable(tst_blursettings tests/cpp/tst_blursettings.cpp src/blursettings.cpp src/blursettings.h)
target_include_directories(tst_blursettings PRIVATE src)
target_link_libraries(tst_blursettings PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::ConfigCore)
add_test(NAME cpp_blursettings COMMAND tst_blursettings)

qt_add_executable(tst_windowactivator tests/cpp/tst_windowactivator.cpp src/windowactivator.cpp src/windowactivator.h)
target_include_directories(tst_windowactivator PRIVATE src)
target_link_libraries(tst_windowactivator PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::WindowSystem)
add_test(NAME cpp_windowactivator COMMAND tst_windowactivator)

# With a made-up waldrich-look and folders of its own.
qt_add_executable(tst_waldrichlook tests/cpp/tst_waldrichlook.cpp src/waldrichlook.cpp src/waldrichlook.h)
target_include_directories(tst_waldrichlook PRIVATE src)
target_link_libraries(tst_waldrichlook PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_waldrichlook COMMAND tst_waldrichlook)

qt_add_executable(tst_history tests/cpp/tst_history.cpp src/notificationlog.cpp src/notificationlog.h)
target_include_directories(tst_history PRIVATE src)
target_link_libraries(tst_history PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_history COMMAND tst_history)

qt_add_executable(tst_watchers tests/cpp/tst_watchers.cpp src/converter.cpp src/converter.h src/imageopener.cpp src/imageopener.h src/notificationwatcher.cpp src/notificationwatcher.h src/jobwatcher.cpp src/jobwatcher.h src/bluetoothwatcher.cpp src/bluetoothwatcher.h
    src/plasmasettings.cpp src/plasmasettings.h src/camerawatcher.cpp src/camerawatcher.h src/capslockwatcher.cpp src/capslockwatcher.h src/updateswatcher.cpp src/updateswatcher.h src/edgewatcher.cpp src/edgewatcher.h src/kwinscript.cpp src/kwinscript.h src/fullscreenwatcher.cpp src/fullscreenwatcher.h src/inputregion.cpp src/inputregion.h src/x11window.cpp src/x11window.h)
target_include_directories(tst_watchers PRIVATE src)
target_link_libraries(tst_watchers PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::ConfigCore KF6::WindowSystem PkgConfig::DBUS1 PkgConfig::XCB LayerShellQt::Interface)
add_test(NAME cpp_watchers COMMAND tst_watchers)
set_tests_properties(cpp_watchers PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

qt_add_executable(tst_addons tests/cpp/tst_addons.cpp src/trayhost.cpp src/trayhost.h src/traymenu.cpp src/traymenu.h src/claudeusage.cpp src/claudeusage.h src/codexusage.cpp src/codexusage.h src/nvidiastats.cpp src/nvidiastats.h src/usersession.cpp src/usersession.h src/appmenu.cpp src/appmenu.h
    src/inputregion.cpp src/inputregion.h src/x11window.cpp src/x11window.h)
target_include_directories(tst_addons PRIVATE src)
target_link_libraries(tst_addons PRIVATE Qt6::Test Qt6::Widgets Qt6::DBus Qt6::Qml KF6::WindowSystem PkgConfig::XCB LayerShellQt::Interface)
add_test(NAME cpp_addons COMMAND tst_addons)
set_tests_properties(cpp_addons PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

qt_add_executable(tst_appsearch tests/cpp/tst_appsearch.cpp src/appsearch.cpp src/appsearch.h src/filefinder.cpp src/filefinder.h src/gameslink.cpp src/gameslink.h)
target_include_directories(tst_appsearch PRIVATE src)
target_link_libraries(tst_appsearch PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::Runner KF6::Service KF6::KIOGui KF6::WindowSystem Plasma::Activities Plasma::ActivitiesStats)
add_test(NAME cpp_appsearch COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_appsearch>)
set_tests_properties(cpp_appsearch PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

qt_add_executable(tst_claudechat tests/cpp/tst_claudechat.cpp src/claudechat.cpp src/claudechat.h)
target_include_directories(tst_claudechat PRIVATE src)
target_link_libraries(tst_claudechat PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_claudechat COMMAND tst_claudechat)

# With a made-up server for the three protocols, a made-up Claude Code and no wallet.
qt_add_executable(tst_assistant tests/cpp/tst_assistant.cpp src/assistant.cpp src/assistant.h src/answerstream.cpp src/answerstream.h src/claudechat.cpp src/claudechat.h src/wallet.cpp src/wallet.h)
target_include_directories(tst_assistant PRIVATE src)
target_link_libraries(tst_assistant PRIVATE Qt6::Test Qt6::Network Qt6::Qml qt6keychain)
add_test(NAME cpp_assistant COMMAND tst_assistant)

qt_add_executable(tst_voiceinput tests/cpp/tst_voiceinput.cpp src/voiceinput.cpp src/voiceinput.h)
qt_add_resources(tst_voiceinput "voice" PREFIX "/" FILES data/voice.py)
target_include_directories(tst_voiceinput PRIVATE src)
target_link_libraries(tst_voiceinput PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_voiceinput COMMAND tst_voiceinput)

qt_add_executable(tst_filefinder tests/cpp/tst_filefinder.cpp src/filefinder.cpp src/filefinder.h src/appsearch.cpp src/appsearch.h src/gameslink.cpp src/gameslink.h)
target_include_directories(tst_filefinder PRIVATE src)
target_link_libraries(tst_filefinder PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::Runner KF6::Service KF6::KIOGui KF6::WindowSystem Plasma::Activities Plasma::ActivitiesStats)
add_test(NAME cpp_filefinder COMMAND tst_filefinder)

# With a made-up shortcut service on a bus of its own: never the shortcuts of who runs it.
qt_add_executable(tst_shortcutlist tests/cpp/tst_shortcutlist.cpp src/shortcutlist.cpp src/shortcutlist.h)
target_include_directories(tst_shortcutlist PRIVATE src)
target_link_libraries(tst_shortcutlist PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::GlobalAccel KF6::GuiAddons KF6::Service)
add_test(NAME cpp_shortcutlist COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_shortcutlist>)
set_tests_properties(cpp_shortcutlist PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# With a made-up recorder and SongRec: never the real sound, and no question to Shazam.
qt_add_executable(tst_songfinder tests/cpp/tst_songfinder.cpp src/songfinder.cpp src/songfinder.h)
target_include_directories(tst_songfinder PRIVATE src)
target_link_libraries(tst_songfinder PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_songfinder COMMAND tst_songfinder)

# With a made-up Tesseract and Spectacle, and a clipboard of its own.
qt_add_executable(tst_imagetext tests/cpp/tst_imagetext.cpp src/imagetext.cpp src/imagetext.h)
target_include_directories(tst_imagetext PRIVATE src)
target_link_libraries(tst_imagetext PRIVATE Qt6::Test Qt6::Gui Qt6::Concurrent Qt6::Qml KF6::GuiAddons)
add_test(NAME cpp_imagetext COMMAND tst_imagetext)
set_tests_properties(cpp_imagetext PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# A private session bus that starts no services, with a made-up KWin, KDE Connect and BlueZ on it.
qt_add_executable(tst_services tests/cpp/tst_services.cpp src/virtualdesktops.cpp src/virtualdesktops.h src/kdeconnect.cpp src/kdeconnect.h src/bluetoothwatcher.cpp src/bluetoothwatcher.h src/kwinscript.cpp src/kwinscript.h src/windowtiler.cpp src/windowtiler.h)
target_include_directories(tst_services PRIVATE src)
target_link_libraries(tst_services PRIVATE Qt6::Test Qt6::Widgets Qt6::DBus Qt6::Qml KF6::ConfigCore KF6::GuiAddons)
add_test(NAME cpp_services COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_services>)
set_tests_properties(cpp_services PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# The same kind of bus, with a made-up power service, Night Light and ddcutil.
qt_add_executable(tst_light tests/cpp/tst_light.cpp src/screenbrightness.cpp src/screenbrightness.h src/nightlight.cpp src/nightlight.h)
target_include_directories(tst_light PRIVATE src)
target_link_libraries(tst_light PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::ConfigCore)
add_test(NAME cpp_light COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_light>)
set_tests_properties(cpp_light PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# The same again, with a made-up NetworkManager.
qt_add_executable(tst_network tests/cpp/tst_network.cpp src/networkcontrol.cpp src/networkcontrol.h src/proxysettings.cpp src/proxysettings.h)
target_include_directories(tst_network PRIVATE src)
target_link_libraries(tst_network PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::ConfigCore)
add_test(NAME cpp_network COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_network>)

# The default global shortcuts, as registered with KGlobalAccel (no daemon needed to read them back).
qt_add_executable(tst_panelshortcut tests/cpp/tst_panelshortcut.cpp src/panelshortcut.cpp src/panelshortcut.h)
target_include_directories(tst_panelshortcut PRIVATE src)
target_link_libraries(tst_panelshortcut PRIVATE Qt6::Test Qt6::Gui Qt6::Qml KF6::GlobalAccel)
add_test(NAME cpp_panelshortcut COMMAND dbus-run-session -- $<TARGET_FILE:tst_panelshortcut>)
set_tests_properties(cpp_panelshortcut PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

qt_add_executable(tst_instance tests/cpp/tst_instance.cpp)
target_compile_definitions(tst_instance PRIVATE ISLAND="$<TARGET_FILE:waldrich-island>")
target_link_libraries(tst_instance PRIVATE Qt6::Test Qt6::DBus)
add_dependencies(tst_instance waldrich-island)
add_test(NAME cpp_instance COMMAND dbus-run-session --config-file=${CMAKE_SOURCE_DIR}/tests/cpp/bus.conf -- $<TARGET_FILE:tst_instance>)

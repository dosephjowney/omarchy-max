// MaxChatWindow — Full resizable Mac OS 8 Platinum desktop window for Max (Quickshell FloatingWindow).
// Gets real Hyprland Platinum titlebars, App Switcher entry, drag/resize/tile, and shares live state
// seamlessly with Max's compact Office 98 speech balloon via MaxClient.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

FloatingWindow {
  id: win
  required property var theme
  required property var client
  signal collapseToBalloon()

  visible: false
  title: "Max — " + (client.activeThread ? client.activeThread.title : "Classic Mac Assistant")
  color: theme.bar
  implicitWidth: 840
  implicitHeight: 620

  property bool sidebarOpen: true
  property bool groupByWorkspace: false
  property bool agentPickerOpen: false
  property bool modelPickerOpen: false
  property bool effortPickerOpen: false
  property bool workspacePickerOpen: false
  property bool importSheetOpen: false
  property bool dragActive: false
  property int slashIndex: 0
  property string importAgentFilter: "all"
  property string importSearchQuery: ""
  property var menuThread: null
  property real menuY: 60
  property string renamingThreadId: ""
  property string copiedCodeKey: ""
  property bool runningPulse: false
  readonly property bool anyThreadRunning: {
    if (client.running) return true
    var list = client.threads || []
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].status === "running") return true
    }
    return false
  }

  // Classic ~2Hz blink for running thread dots (avoids 60fps full-window QSG repaints).
  Timer {
    interval: 550
    running: win.visible && win.anyThreadRunning
    repeat: true
    onRunningChanged: {
      if (!running) win.runningPulse = false
    }
    onTriggered: win.runningPulse = !win.runningPulse
  }

  function startNewChat() {
    var ag = client.activeThread ? client.activeThread.agent : client.defaultAgent
    if (client.followActiveWindow) {
      client.fetchWorkspaces(function(ok, d) {
        var ws = (d && d.active_window_cwd) ? d.active_window_cwd : client.defaultWorkspace
        client.createThread(ag, ws)
      })
    } else {
      var ws2 = client.activeThread ? client.activeThread.workspace : client.defaultWorkspace
      client.createThread(ag, ws2)
    }
    Qt.callLater(function() { composer.forceActiveFocus() })
  }

  // Window-wide keyboard shortcuts
  Shortcut {
    sequence: "Ctrl+N"
    onActivated: win.startNewChat()
  }
  Shortcut {
    sequence: "Ctrl+K"
    onActivated: {
      win.sidebarOpen = true
      Qt.callLater(function() { searchInput.forceActiveFocus(); searchInput.selectAll() })
    }
  }
  Shortcut {
    sequence: "Ctrl+L"
    onActivated: composer.forceActiveFocus()
  }
  Shortcut {
    sequence: "Ctrl+B"
    onActivated: win.sidebarOpen = !win.sidebarOpen
  }
  Shortcut {
    sequence: "Ctrl+Shift+P"
    onActivated: client.togglePlanMode()
  }
  Shortcut {
    sequence: "Ctrl+M"
    onActivated: client.toggleVoice(false)
  }
  Shortcut {
    sequence: "Escape"
    onActivated: {
      if (win.importSheetOpen) win.importSheetOpen = false
      else if (win.renamingThreadId.length > 0) win.renamingThreadId = ""
      else if (win.agentPickerOpen || win.modelPickerOpen || win.effortPickerOpen || win.workspacePickerOpen || win.menuThread !== null) win.closeAllPopovers()
      else if (client.running) client.cancelActive()
    }
  }

  readonly property bool slashOpen: {
    var t = composer ? composer.text : ""
    return t.indexOf("/") === 0 && t.indexOf("\n") === -1 && t.indexOf(" ") === -1 && filteredCommands.length > 0
  }

  readonly property var filteredCommands: {
    var t = composer ? composer.text : ""
    if (t.indexOf("/") !== 0) return []
    var q = t.slice(1).toLowerCase()
    var out = []
    var all = client.commands || []
    for (var i = 0; i < all.length; i++) {
      var nm = (all[i].name || "").toLowerCase()
      var ds = (all[i].description || "").toLowerCase()
      if (!q || nm.indexOf(q) !== -1 || ds.indexOf(q) !== -1) {
        out.push(all[i])
        if (out.length >= 10) break
      }
    }
    return out
  }

  function closeAllPopovers() {
    agentPickerOpen = false
    modelPickerOpen = false
    effortPickerOpen = false
    workspacePickerOpen = false
    menuThread = null
  }

  function currentModelLabel() {
    var mVal = (client.activeThread && client.activeThread.model) ? client.activeThread.model : (client.agentOptions.current_model || "")
    var list = client.agentOptions.models || []
    for (var i = 0; i < list.length; i++) {
      if (list[i].value === mVal) {
        var nm = list[i].name || mVal
        return nm.length > 18 ? (nm.slice(0, 17) + "…") : nm
      }
    }
    if (!mVal || mVal === "default") return "Default"
    return mVal.length > 18 ? (mVal.slice(0, 17) + "…") : mVal
  }

  function currentEffortLabel() {
    var eVal = (client.activeThread && client.activeThread.effort) ? client.activeThread.effort : (client.agentOptions.current_effort || "")
    var list = client.agentOptions.efforts || []
    for (var i = 0; i < list.length; i++) {
      if (list[i].value === eVal) return list[i].name || eVal
    }
    return eVal || "Default"
  }

  function pickSlashCommand(cmdObj) {
    if (!cmdObj) return
    var nm = cmdObj.name || ""
    if (nm === "plan" || nm === "new" || nm === "terminal" || nm === "clear") {
      client.sendPrompt("/" + nm)
    } else {
      composer.text = "/" + nm + " "
      composer.cursorPosition = composer.text.length
    }
    win.slashIndex = 0
  }

  readonly property var sidebarRows: {
    var list = client.threads || []
    var rows = []
    var pinned = []
    var normal = []
    var archived = []
    for (var i = 0; i < list.length; i++) {
      var t = list[i]
      if (t.archived) archived.push(t)
      else if (t.pinned) pinned.push(t)
      else normal.push(t)
    }
    if (pinned.length > 0) {
      rows.push({ kind: "header", label: "★ PINNED" })
      for (var p = 0; p < pinned.length; p++) rows.push({ kind: "thread", thread: pinned[p] })
    }
    if (win.groupByWorkspace) {
      var groups = {}
      var order = []
      for (var n = 0; n < normal.length; n++) {
        var ws = win.workspaceLabel(normal[n].workspace)
        if (!groups[ws]) { groups[ws] = []; order.push(ws) }
        groups[ws].push(normal[n])
      }
      for (var g = 0; g < order.length; g++) {
        var gk = order[g]
        rows.push({ kind: "header", label: "📁 " + gk })
        for (var j = 0; j < groups[gk].length; j++) rows.push({ kind: "thread", thread: groups[gk][j] })
      }
    } else if (normal.length > 0) {
      if (pinned.length > 0 || archived.length > 0) rows.push({ kind: "header", label: "RECENT" })
      for (var r = 0; r < normal.length; r++) rows.push({ kind: "thread", thread: normal[r] })
    }
    if (archived.length > 0) {
      rows.push({ kind: "header", label: "ARCHIVED" })
      for (var a = 0; a < archived.length; a++) rows.push({ kind: "thread", thread: archived[a] })
    }
    return rows
  }

  function relTime(ts) {
    if (!ts) return ""
    var diff = Math.max(0, Math.floor(Date.now() / 1000 - ts))
    if (diff < 60) return "just now"
    if (diff < 3600) return Math.floor(diff / 60) + "m ago"
    if (diff < 86400) return Math.floor(diff / 3600) + "h ago"
    return Math.floor(diff / 86400) + "d ago"
  }

  Timer {
    id: searchDebounce
    interval: 180
    repeat: false
    onTriggered: client.refreshThreads()
  }

  Timer {
    id: importSearchDebounce
    interval: 220
    repeat: false
    onTriggered: client.fetchNativeSessions(win.importAgentFilter, win.importSearchQuery)
  }

  Connections {
    target: client
    function onWindowOpenChanged() {
      win.visible = client.windowOpen
      client.reportUiState(false, client.windowOpen)
    }
  }

  onVisibleChanged: {
    if (!visible && client.windowOpen) {
      client.windowOpen = false
      client.reportUiState(false, false)
    } else if (visible) {
      client.reportUiState(false, true)
      client.refreshThreads()
      if (client.activeThreadId) client.selectThread(client.activeThreadId)
      Qt.callLater(function() { composer.forceActiveFocus() })
    }
  }

  Timer {
    id: copyFlashTimer
    interval: 1400
    repeat: false
    onTriggered: win.copiedCodeKey = ""
  }

  Connections {
    target: client
    function onScrollNeeded() {
      if (win.visible) scrollDelay.restart()
    }
  }

  Timer {
    id: scrollDelay
    interval: 90
    repeat: false
    onTriggered: {
      if (msgFlick.count > 0 || client.liveMessage !== null) {
        msgFlick.positionViewAtEnd()
      }
    }
  }

  // Palette helpers (works cleanly on Mac OS 8 light/dark and standalone on any theme)
  readonly property color surfaceBg: theme.dark ? "#1b1b20" : "#ffffff"
  readonly property color cardBg: theme.dark ? "#222228" : "#f5f5f2"
  readonly property color userBg: theme.dark ? "#2a2b3d" : "#e8ebfa"
  readonly property color codeBg: theme.dark ? "#13151a" : "#f2f3f6"
  readonly property color codeHeaderBg: theme.dark ? "#1e2129" : "#e3e4ea"
  readonly property color borderCol: theme.dark ? "#4a4a58" : "#666666"
  readonly property color subtleBorder: theme.dark ? "#353542" : "#c8c8cc"
  readonly property color mutedText: theme.dark ? "#9a9aa8" : "#5e5e68"

  function workspaceLabel(path) {
    var p = String(path || "")
    if (!p) return "~/Work"
    var home = Quickshell.env("HOME")
    if (home && p.indexOf(home) === 0) return "~" + p.slice(home.length)
    return p
  }

  function toolIcon(kind) {
    if (kind === "read") return "📖"
    if (kind === "search") return "🔍"
    if (kind === "edit") return "✏"
    if (kind === "execute") return "⚡"
    if (kind === "think") return "💭"
    return "🔧"
  }

  // Reusable Platinum 3D beveled button
  component PlatButton: Rectangle {
    id: btn
    property string label: ""
    property bool active: false
    property bool primary: false
    property bool disabled: false
    signal clicked()

    implicitHeight: 24
    implicitWidth: btnTxt.implicitWidth + 16
    color: btnMouse.pressed ? theme.highlight : (active ? theme.highlight : theme.bar)
    border.width: 1
    border.color: primary ? (theme.dark ? theme.highlight : "#000000") : win.borderCol
    opacity: disabled ? 0.5 : 1.0

    Rectangle {
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1
      height: 1; color: theme.bevelTop; visible: !btnMouse.pressed && !btn.active
    }
    Rectangle {
      anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 1
      height: 1; color: theme.bevelBottom; visible: !btnMouse.pressed && !btn.active
    }
    Text {
      id: btnTxt
      anchors.centerIn: parent
      text: btn.label
      textFormat: Text.PlainText
      font.family: theme.font
      font.pixelSize: 11
      font.bold: btn.primary
      color: (btnMouse.pressed || btn.active) ? "#ffffff" : theme.text
    }
    MouseArea {
      id: btnMouse
      anchors.fill: parent
      enabled: !btn.disabled
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        theme.playSound("menu-click", "0.24")
        btn.clicked()
      }
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: 0

    // =========================================================================
    // Top Mac OS 8 Platinum Toolbar
    // =========================================================================
    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: 38
      color: theme.bar

      Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 1; color: theme.bevelTop }
      Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: theme.line }

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 6

        PlatButton {
          label: win.sidebarOpen ? "◧" : "☰"
          onClicked: win.sidebarOpen = !win.sidebarOpen
        }

        PlatButton {
          label: "+ New"
          onClicked: win.startNewChat()
        }

        // Agent selector button
        PlatButton {
          id: agentBtn
          label: (client.activeThread ? client.activeThread.agent : client.defaultAgent) + " ▾"
          active: win.agentPickerOpen
          onClicked: {
            var next = !win.agentPickerOpen
            win.closeAllPopovers()
            win.agentPickerOpen = next
          }
        }

        // Model selector button
        PlatButton {
          id: modelBtn
          visible: (client.agentOptions.models || []).length > 0
          label: win.currentModelLabel() + " ▾"
          active: win.modelPickerOpen
          onClicked: {
            var next = !win.modelPickerOpen
            win.closeAllPopovers()
            win.modelPickerOpen = next
          }
        }

        // Reasoning Effort selector button
        PlatButton {
          id: effortBtn
          visible: (client.agentOptions.efforts || []).length > 0
          label: "⚡ " + win.currentEffortLabel() + " ▾"
          active: win.effortPickerOpen
          onClicked: {
            var next = !win.effortPickerOpen
            win.closeAllPopovers()
            win.effortPickerOpen = next
          }
        }

        // Workspace picker button
        PlatButton {
          id: wsBtn
          label: (client.followActiveWindow ? "◎ " : "📁 ") + win.workspaceLabel(client.activeThread ? client.activeThread.workspace : client.defaultWorkspace) + " ▾"
          active: win.workspacePickerOpen
          onClicked: {
            var next = !win.workspacePickerOpen
            win.closeAllPopovers()
            win.workspacePickerOpen = next
            if (next) client.fetchWorkspaces()
          }
        }

        Item { Layout.fillWidth: true }

        // Connection indicator dot
        Rectangle {
          width: 8; height: 8; radius: 4
          color: client.connected ? "#46b850" : "#d94040"
        }

        PlatButton {
          label: "Terminal"
          onClicked: client.openInTerminal()
        }

        PlatButton {
          visible: theme.active
          label: "↙ Balloon"
          onClicked: win.collapseToBalloon()
        }
      }
    }

    // =========================================================================
    // Main Split Area: Sidebar + Conversation Column
    // =========================================================================
    RowLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: 0

      // Left Sidebar (Search, Grouping, Archive, Import, Thread Actions)
      Rectangle {
        id: sidebarPane
        visible: win.sidebarOpen
        Layout.preferredWidth: 232
        Layout.fillHeight: true
        color: theme.dark ? "#1f1f24" : "#d6d6d6"

        Rectangle {
          anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right
          width: 1; color: theme.line
        }

        ColumnLayout {
          anchors.fill: parent
          anchors.rightMargin: 1
          spacing: 0

          // Search box
          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            color: theme.dark ? "#26262e" : "#cdcdcf"
            Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: win.subtleBorder }

            Rectangle {
              anchors.fill: parent
              anchors.margins: 5
              color: theme.dark ? "#141418" : "#ffffff"
              border.width: 1
              border.color: win.borderCol

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 5
                anchors.rightMargin: 4
                spacing: 3
                Text {
                  text: "🔍"
                  textFormat: Text.PlainText
                  font.pixelSize: 10
                  color: win.mutedText
                }
                TextInput {
                  id: searchInput
                  Layout.fillWidth: true
                  verticalAlignment: TextInput.AlignVCenter
                  font.family: theme.font
                  font.pixelSize: 11
                  color: theme.text
                  selectionColor: theme.highlight
                  selectedTextColor: "#ffffff"
                  clip: true
                  onTextChanged: {
                    client.searchQuery = text
                    searchDebounce.restart()
                  }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: searchInput.text.length === 0
                    text: "Search chats…"
                    textFormat: Text.PlainText
                    font.family: theme.font
                    font.pixelSize: 10
                    color: theme.disabledText
                  }
                }
                Text {
                  visible: searchInput.text.length > 0
                  text: "×"
                  textFormat: Text.PlainText
                  font.pixelSize: 11
                  font.bold: true
                  color: win.mutedText
                  MouseArea {
                    anchors.fill: parent
                    anchors.margins: -3
                    cursorShape: Qt.PointingHandCursor
                    onClicked: searchInput.text = ""
                  }
                }
              }
            }
          }

          // Filter & Import strip
          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            color: theme.dark ? "#292930" : "#c8c8cc"
            Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: win.subtleBorder }

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 5
              anchors.rightMargin: 5
              spacing: 4

              PlatButton {
                implicitHeight: 20
                label: "📁 Group"
                active: win.groupByWorkspace
                onClicked: win.groupByWorkspace = !win.groupByWorkspace
              }
              PlatButton {
                implicitHeight: 20
                label: "Archive"
                active: client.showArchived
                onClicked: {
                  client.showArchived = !client.showArchived
                  client.refreshThreads()
                }
              }
              Item { Layout.fillWidth: true }
              PlatButton {
                implicitHeight: 20
                label: "⤵ Import"
                active: win.importSheetOpen
                onClicked: {
                  win.importSheetOpen = !win.importSheetOpen
                  if (win.importSheetOpen) {
                    client.fetchNativeSessions(win.importAgentFilter, win.importSearchQuery)
                  }
                }
              }
            }
          }

          // Inline Rename Bar (shown when renaming a thread)
          Rectangle {
            visible: win.renamingThreadId.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            color: theme.dark ? "#2c2b22" : "#ffffcc"
            Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: win.borderCol }

            RowLayout {
              anchors.fill: parent
              anchors.margins: 4
              spacing: 4
              Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: theme.dark ? "#141418" : "#ffffff"
                border.width: 1; border.color: theme.line
                TextInput {
                  id: renameInput
                  anchors.fill: parent
                  anchors.leftMargin: 4; anchors.rightMargin: 4
                  verticalAlignment: TextInput.AlignVCenter
                  font.family: theme.font
                  font.pixelSize: 11
                  color: theme.text
                  clip: true
                  Keys.onEscapePressed: win.renamingThreadId = ""
                  Keys.onReturnPressed: {
                    var nt = renameInput.text.trim()
                    if (nt.length > 0 && win.renamingThreadId) {
                      client.updateThread(win.renamingThreadId, { title: nt })
                    }
                    win.renamingThreadId = ""
                  }
                }
              }
              PlatButton {
                implicitHeight: 22
                label: "OK"
                onClicked: {
                  var nt = renameInput.text.trim()
                  if (nt.length > 0 && win.renamingThreadId) {
                    client.updateThread(win.renamingThreadId, { title: nt })
                  }
                  win.renamingThreadId = ""
                }
              }
            }
          }

          ListView {
            id: threadList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: win.sidebarRows
            spacing: 1
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Item {
              id: sideRow
              required property var modelData
              readonly property bool isHeader: modelData.kind === "header"
              readonly property var th: isHeader ? null : modelData.thread
              readonly property bool selected: !isHeader && th && th.id === client.activeThreadId
              width: threadList.width
              height: isHeader ? 20 : 44

              // Section Header
              Rectangle {
                visible: sideRow.isHeader
                anchors.fill: parent
                color: theme.dark ? "#25252d" : "#c4c4c9"
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.left: parent.left; anchors.leftMargin: 8
                  anchors.right: parent.right; anchors.rightMargin: 6
                  elide: Text.ElideMiddle
                  text: sideRow.isHeader ? sideRow.modelData.label : ""
                  textFormat: Text.PlainText
                  font.family: theme.font
                  font.pixelSize: 9
                  font.bold: true
                  color: win.mutedText
                }
              }

              // Thread Row
              Rectangle {
                visible: !sideRow.isHeader
                anchors.fill: parent
                color: sideRow.selected ? theme.highlight : (rowHover.containsMouse ? (theme.dark ? "#2a2a33" : "#e5e5e8") : "transparent")
                opacity: (sideRow.th && sideRow.th.archived) ? 0.65 : 1.0

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 7
                  anchors.rightMargin: 5
                  spacing: 5

                  // Live status dot (blinks at ~2Hz when running)
                  Rectangle {
                    id: statusDot
                    width: 8; height: 8; radius: 4
                    color: !sideRow.th ? "transparent"
                      : sideRow.th.status === "running" ? "#f5b827"
                      : sideRow.th.status === "error" ? "#e03a3e"
                      : sideRow.th.unread ? "#46b850"
                      : "transparent"
                    border.width: (!sideRow.th || (sideRow.th.status === "idle" && !sideRow.th.unread)) ? 0 : 1
                    border.color: sideRow.selected ? "#ffffff" : "#181818"
                    opacity: (sideRow.th && sideRow.th.status === "running" && win.runningPulse) ? 0.35 : 1.0
                  }

                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                      text: sideRow.th ? ((sideRow.th.pinned ? "★ " : "") + (sideRow.th.title || "New Chat")) : ""
                      textFormat: Text.PlainText
                      font.family: theme.font
                      font.pixelSize: 11
                      font.bold: sideRow.selected || (sideRow.th && sideRow.th.unread)
                      color: sideRow.selected ? "#ffffff" : theme.text
                    }
                    Text {
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                      text: sideRow.th ? (sideRow.th.agent + " · " + win.workspaceLabel(sideRow.th.workspace)) : ""
                      textFormat: Text.PlainText
                      font.family: "Monaco"
                      font.pixelSize: 9
                      color: sideRow.selected ? "#e0e0ff" : win.mutedText
                    }
                  }

                  // Action menu button (⋯)
                  Text {
                    visible: rowHover.containsMouse || sideRow.selected
                    text: "⋯"
                    textFormat: Text.PlainText
                    font.pixelSize: 13
                    font.bold: true
                    color: sideRow.selected ? "#ffffff" : win.mutedText
                    MouseArea {
                      anchors.fill: parent
                      anchors.margins: -5
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        if (!sideRow.th) return
                        theme.playSound("menu-click", "0.20")
                        var pt = sideRow.mapToItem(win.contentItem, 0, sideRow.height)
                        win.menuY = Math.min(win.height - 155, Math.max(42, pt.y - 10))
                        win.menuThread = sideRow.th
                      }
                    }
                  }
                }

                MouseArea {
                  id: rowHover
                  anchors.fill: parent
                  anchors.rightMargin: 22
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton | Qt.RightButton
                  cursorShape: Qt.PointingHandCursor
                  onClicked: function(mouse) {
                    if (!sideRow.th) return
                    win.menuThread = null
                    theme.playSound("menu-click", "0.20")
                    if (mouse.button === Qt.RightButton) {
                      var pt = sideRow.mapToItem(win.contentItem, 0, mouse.y)
                      win.menuY = Math.min(win.height - 155, Math.max(42, pt.y))
                      win.menuThread = sideRow.th
                    } else {
                      client.selectThread(sideRow.th.id)
                    }
                  }
                }
              }
            }
          }
        }
      }

      // Right Pane: Message Stream + Composer
      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 0

        // Non-destructive request warning banner (shown on timeout/limit without clearing last valid view)
        Rectangle {
          visible: client.lastRequestError.length > 0
          Layout.fillWidth: true
          Layout.preferredHeight: 26
          color: theme.dark ? "#3a2e14" : "#fff5cc"

          Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: win.subtleBorder }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 8
            Text {
              text: "⚠ " + client.lastRequestError
              textFormat: Text.PlainText
              font.family: theme.font
              font.pixelSize: 11
              color: theme.dark ? "#ffd770" : "#5c4300"
              elide: Text.ElideRight
              Layout.fillWidth: true
            }
            Text {
              text: "✕"
              textFormat: Text.PlainText
              font.pixelSize: 11
              font.bold: true
              color: theme.dark ? "#ffd770" : "#5c4300"
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: client.lastRequestError = ""
              }
            }
          }
        }

        // Scrollable Message Viewport
        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: win.surfaceBg

          // Empty state when no messages yet
          Column {
            visible: client.messages.length === 0 && client.liveMessage === null
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 420)
            spacing: 10

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: "Hi! I'm Max."
              textFormat: Text.PlainText
              font.family: theme.font
              font.pixelSize: 18
              font.bold: true
              color: theme.text
            }
            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
              text: "Connected via ACP to " + (client.activeThread ? client.activeThread.agent : client.defaultAgent) + " in " + win.workspaceLabel(client.activeThread ? client.activeThread.workspace : client.defaultWorkspace) + "."
              textFormat: Text.PlainText
              font.family: theme.font
              font.pixelSize: 12
              color: win.mutedText
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: 8
              PlatButton {
                label: "System health"
                onClicked: client.sendPrompt("Give me a quick summary of this machine's RAM, disk usage, and uptime.")
              }
              PlatButton {
                label: "Inspect workspace"
                onClicked: client.sendPrompt("Briefly summarize what is in this workspace directory.")
              }
            }
          }

          ListView {
            id: msgFlick
            visible: client.messages.length > 0 || client.liveMessage !== null
            anchors.fill: parent
            anchors.margins: 12
            spacing: 12
            bottomMargin: 16
            clip: true
            cacheBuffer: 1400
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            model: win.visible ? client.messages : []

            header: Item {
              width: msgFlick.width - 10
              height: client.hasMoreMessages ? 38 : 0
              visible: client.hasMoreMessages

              PlatButton {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 2
                label: client.loadingOlderMessages
                  ? "Loading older messages…"
                  : ("Load older messages (" + Math.max(1, client.totalMessages - client.messages.length) + " more)")
                enabled: !client.loadingOlderMessages
                onClicked: client.loadOlderMessages()
              }
            }

            delegate: Rectangle {
              id: msgCard
              required property var modelData
              required property int index
              readonly property bool isUser: modelData.role === "user"
              readonly property bool isError: modelData.role === "error"
              readonly property bool isLastStreaming: false

              width: msgFlick.width - 10
                  implicitHeight: cardInner.implicitHeight + 20
                  radius: 3
                  color: isError ? (theme.dark ? "#132219" : "#16261d")
                    : isUser ? win.userBg
                    : win.cardBg
                  border.width: 1
                  border.color: isError ? "#8ef5b4" : (isUser ? theme.highlight : win.subtleBorder)

                  Column {
                    id: cardInner
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    // Role Header
                    RowLayout {
                      width: parent.width
                      spacing: 6

                      Text {
                        text: isError ? "☠  MAX HAS DIED OF DYSENTERY"
                          : isUser ? "You"
                          : ("Max (" + (client.activeThread ? client.activeThread.agent : client.defaultAgent) + ")")
                        textFormat: Text.PlainText
                        font.family: isError ? "Monaco" : theme.font
                        font.pixelSize: 11
                        font.bold: true
                        color: isError ? "#8ef5b4" : (isUser ? theme.highlight : theme.text)
                      }

                      Text {
                        visible: isLastStreaming
                        text: client.liveToolStatus.length > 0 ? ("— " + client.liveToolStatus) : "— thinking…"
                        textFormat: Text.PlainText
                        font.family: "Monaco"
                        font.pixelSize: 10
                        color: win.mutedText
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                      }
                    }

                    // User Attachment Chips (if any)
                    Flow {
                      visible: (modelData.attachments || []).length > 0
                      width: parent.width
                      spacing: 5
                      Repeater {
                        model: modelData.attachments || []
                        delegate: Rectangle {
                          required property var modelData
                          width: attChipTxt.implicitWidth + 12
                          height: 18
                          color: theme.dark ? "#1e2030" : "#dde1f5"
                          border.width: 1
                          border.color: theme.highlight
                          Text {
                            id: attChipTxt
                            anchors.centerIn: parent
                            text: (modelData.is_image ? "🖼 " : "📎 ") + (modelData.name || "file")
                            textFormat: Text.PlainText
                            font.family: "Monaco"
                            font.pixelSize: 9
                            color: theme.text
                          }
                        }
                      }
                    }

                    // Collapsible Tool Calls (full window view)
                    Repeater {
                      model: modelData.tool_calls || []
                      delegate: Rectangle {
                        id: toolCard
                        required property var modelData
                        property bool expanded: false
                        width: cardInner.width
                        implicitHeight: toolCol.implicitHeight + 10
                        radius: 2
                        color: theme.dark ? "#171820" : "#ececf0"
                        border.width: 1
                        border.color: win.subtleBorder

                        Column {
                          id: toolCol
                          anchors.left: parent.left
                          anchors.right: parent.right
                          anchors.top: parent.top
                          anchors.margins: 5
                          spacing: 4

                          RowLayout {
                            width: parent.width
                            spacing: 6
                            Text {
                              text: (toolCard.expanded ? "▾ " : "▸ ") + win.toolIcon(modelData.kind)
                              textFormat: Text.PlainText
                              font.pixelSize: 11
                              color: theme.text
                            }
                            Text {
                              Layout.fillWidth: true
                              elide: Text.ElideRight
                              text: modelData.title || modelData.kind || "Tool"
                              textFormat: Text.PlainText
                              font.family: "Monaco"
                              font.pixelSize: 10
                              font.bold: true
                              color: theme.text
                            }
                            Text {
                              text: modelData.status === "completed" ? "✓"
                                : modelData.status === "failed" ? "✗"
                                : "…"
                              textFormat: Text.PlainText
                              font.family: "Monaco"
                              font.pixelSize: 10
                              font.bold: true
                              color: modelData.status === "completed" ? "#46b850"
                                : modelData.status === "failed" ? "#e03a3e"
                                : "#d99b1a"
                            }
                          }

                          Rectangle {
                            visible: toolCard.expanded && ((modelData.input_text || "").length > 0 || (modelData.output_text || "").length > 0)
                            width: parent.width
                            implicitHeight: toolDetailTxt.implicitHeight + 10
                            color: win.codeBg
                            border.width: 1
                            border.color: win.subtleBorder

                            Text {
                              id: toolDetailTxt
                              anchors.left: parent.left
                              anchors.right: parent.right
                              anchors.top: parent.top
                              anchors.margins: 5
                              wrapMode: Text.WrapAnywhere
                              textFormat: Text.PlainText
                              font.family: "Monaco"
                              font.pixelSize: 10
                              color: theme.text
                              text: {
                                var parts = []
                                if (modelData.input_text) parts.push("Input:\n" + modelData.input_text)
                                if (modelData.output_text) parts.push("Output:\n" + modelData.output_text)
                                return parts.join("\n\n")
                              }
                            }
                          }
                        }

                        MouseArea {
                          anchors.left: parent.left
                          anchors.right: parent.right
                          anchors.top: parent.top
                          height: 24
                          cursorShape: Qt.PointingHandCursor
                          onClicked: toolCard.expanded = !toolCard.expanded
                        }
                      }
                    }

                    // Structured Markdown Blocks
                    Repeater {
                      model: (modelData.blocks && modelData.blocks.length > 0) ? modelData.blocks : []
                      delegate: Item {
                        required property var modelData
                        required property int index
                        width: cardInner.width
                        implicitHeight: blockLoader.implicitHeight

                        Column {
                          id: blockLoader
                          width: parent.width
                          spacing: 4

                          // Heading
                          Text {
                            visible: modelData.type === "heading"
                            width: parent.width
                            wrapMode: Text.WordWrap
                            textFormat: Text.PlainText
                            text: modelData.text || ""
                            font.family: theme.font
                            font.bold: true
                            font.pixelSize: modelData.level === 1 ? 16 : (modelData.level === 2 ? 14 : 12)
                            color: msgCard.isError ? "#8ef5b4" : theme.text
                          }

                          // Paragraph
                          TextEdit {
                            visible: modelData.type === "paragraph"
                            width: parent.width
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WordWrap
                            textFormat: TextEdit.PlainText
                            text: modelData.text || ""
                            font.family: theme.font
                            font.pixelSize: 12
                            color: msgCard.isError ? "#d8ffe8" : theme.text
                            selectionColor: theme.highlight
                            selectedTextColor: "#ffffff"
                          }

                          // Bullet / Ordered List
                          Column {
                            visible: modelData.type === "list"
                            width: parent.width
                            spacing: 3
                            Repeater {
                              model: modelData.items || []
                              delegate: Row {
                                required property string modelData
                                required property int index
                                width: parent.width
                                spacing: 6
                                Text {
                                  text: blockLoader.parent.modelData.ordered ? ((index + 1) + ".") : "•"
                                  textFormat: Text.PlainText
                                  font.family: theme.font
                                  font.pixelSize: 12
                                  font.bold: true
                                  color: msgCard.isError ? "#8ef5b4" : theme.highlight
                                }
                                TextEdit {
                                  width: parent.width - 20
                                  readOnly: true
                                  selectByMouse: true
                                  wrapMode: TextEdit.WordWrap
                                  textFormat: TextEdit.PlainText
                                  text: modelData
                                  font.family: theme.font
                                  font.pixelSize: 12
                                  color: msgCard.isError ? "#d8ffe8" : theme.text
                                  selectionColor: theme.highlight
                                  selectedTextColor: "#ffffff"
                                }
                              }
                            }
                          }

                          // Blockquote
                          Rectangle {
                            visible: modelData.type === "quote"
                            width: parent.width
                            implicitHeight: qTxt.implicitHeight + 8
                            color: theme.dark ? "#1b1c24" : "#eceef4"
                            Rectangle {
                              anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                              width: 3; color: theme.highlight
                            }
                            Text {
                              id: qTxt
                              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                              anchors.leftMargin: 10; anchors.rightMargin: 6; anchors.topMargin: 4
                              wrapMode: Text.WordWrap
                              textFormat: Text.PlainText
                              text: modelData.text || ""
                              font.family: theme.font
                              font.pixelSize: 11
                              font.italic: true
                              color: win.mutedText
                            }
                          }

                          // Syntax-highlighted Code Block with Copy button
                          Rectangle {
                            visible: modelData.type === "code"
                            width: parent.width
                            implicitHeight: codeCol.implicitHeight
                            color: win.codeBg
                            border.width: 1
                            border.color: win.subtleBorder

                            Column {
                              id: codeCol
                              width: parent.width

                              Rectangle {
                                width: parent.width
                                height: 22
                                color: win.codeHeaderBg
                                RowLayout {
                                  anchors.fill: parent
                                  anchors.leftMargin: 8
                                  anchors.rightMargin: 6
                                  Text {
                                    text: modelData.lang || "text"
                                    textFormat: Text.PlainText
                                    font.family: "Monaco"
                                    font.pixelSize: 10
                                    color: win.mutedText
                                  }
                                  Item { Layout.fillWidth: true }
                                  Rectangle {
                                    readonly property string codeKey: msgCard.modelData.id + ":" + index
                                    width: copyLbl.implicitWidth + 10
                                    height: 16
                                    color: copyBtnMouse.pressed ? theme.highlight : theme.bar
                                    border.width: 1
                                    border.color: win.borderCol
                                    Text {
                                      id: copyLbl
                                      anchors.centerIn: parent
                                      text: win.copiedCodeKey === parent.codeKey ? "Copied!" : "Copy"
                                      textFormat: Text.PlainText
                                      font.family: theme.font
                                      font.pixelSize: 9
                                      color: copyBtnMouse.pressed ? "#ffffff" : theme.text
                                    }
                                    MouseArea {
                                      id: copyBtnMouse
                                      anchors.fill: parent
                                      cursorShape: Qt.PointingHandCursor
                                      onClicked: {
                                        client.copyText(modelData.code || "")
                                        win.copiedCodeKey = parent.codeKey
                                        copyFlashTimer.restart()
                                        theme.playSound("menu-click", "0.22")
                                      }
                                    }
                                  }
                                }
                                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: win.subtleBorder }
                              }

                              Flickable {
                                width: parent.width
                                height: Math.min(340, codeTxt.implicitHeight + 14)
                                contentWidth: Math.max(width, codeTxt.implicitWidth + 16)
                                contentHeight: codeTxt.implicitHeight + 14
                                clip: true
                                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

                                Text {
                                  id: codeTxt
                                  x: 8; y: 6
                                  textFormat: Text.StyledText
                                  text: (theme.dark || msgCard.isError) ? (modelData.dark_html || "") : (modelData.light_html || "")
                                  font.family: "Monaco"
                                  font.pixelSize: 11
                                  color: (theme.dark || msgCard.isError) ? "#e6edf3" : "#181a1f"
                                }
                              }
                            }
                          }

                          // Horizontal rule
                          Rectangle {
                            visible: modelData.type === "hr"
                            width: parent.width
                            height: 2
                            color: win.subtleBorder
                          }
                        }
                      }
                    }

                    // Streaming plain-text fallback before first block flush
                    Text {
                      visible: (!modelData.blocks || modelData.blocks.length === 0) && (modelData.content_md || "").length > 0
                      width: parent.width
                      wrapMode: Text.WordWrap
                      textFormat: Text.PlainText
                      text: modelData.content_md || ""
                      font.family: theme.font
                      font.pixelSize: 12
                      color: isError ? "#d8ffe8" : theme.text
                    }

                    // Plan Mode Approval Bar (shown when a plan turn finishes)
                    Rectangle {
                      visible: !isUser && !isError && !client.running && client.planReadyToApprove && (index === client.messages.length - 1)
                      width: parent.width
                      height: 36
                      color: theme.dark ? "#222b22" : "#eaf6ea"
                      border.width: 1
                      border.color: "#46b850"

                      RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8
                        Text {
                          Layout.fillWidth: true
                          text: "📐 Plan ready — approve to switch out of Plan mode and execute?"
                          textFormat: Text.PlainText
                          font.family: theme.font
                          font.pixelSize: 11
                          color: theme.text
                          elide: Text.ElideRight
                        }
                        PlatButton {
                          label: "✓ Approve & Execute"
                          primary: true
                          onClicked: client.approvePlan()
                        }
                      }
                    }

                    // Oregon Trail Error Action Bar
                    Row {
                      visible: isError
                      spacing: 8
                      PlatButton {
                        label: "Retry"
                        onClicked: client.retryLast()
                      }
                      PlatButton {
                        label: "Open in Terminal"
                        onClicked: client.openInTerminal()
                      }
                    }
                  }
                }

            footer: Item {
              width: msgFlick.width - 10
              height: client.liveMessage !== null ? (liveCard.implicitHeight + 12) : 0
              visible: client.liveMessage !== null

              Rectangle {
                id: liveCard
                y: 12
                width: parent.width
                implicitHeight: liveInner.implicitHeight + 20
                radius: 3
                color: win.cardBg
                border.width: 1
                border.color: win.subtleBorder

                Column {
                  id: liveInner
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: parent.top
                  anchors.margins: 10
                  spacing: 8

                  RowLayout {
                    width: parent.width
                    spacing: 6
                    Text {
                      text: "Max (" + (client.activeThread ? client.activeThread.agent : client.defaultAgent) + ")"
                      textFormat: Text.PlainText
                      font.family: theme.font
                      font.pixelSize: 11
                      font.bold: true
                      color: theme.text
                    }
                    Text {
                      text: client.liveToolStatus.length > 0 ? ("— " + client.liveToolStatus) : "— thinking…"
                      textFormat: Text.PlainText
                      font.family: "Monaco"
                      font.pixelSize: 10
                      color: win.mutedText
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                    }
                  }

                  Repeater {
                    model: (client.liveMessage && client.liveMessage.tool_calls) ? client.liveMessage.tool_calls : []
                    delegate: Rectangle {
                      required property var modelData
                      width: liveInner.width
                      implicitHeight: liveTcRow.implicitHeight + 10
                      radius: 2
                      color: theme.dark ? "#171820" : "#ececf0"
                      border.width: 1
                      border.color: win.subtleBorder

                      RowLayout {
                        id: liveTcRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 5
                        spacing: 6
                        Text {
                          text: win.toolIcon(modelData.kind)
                          textFormat: Text.PlainText
                          font.pixelSize: 11
                          color: theme.text
                        }
                        Text {
                          Layout.fillWidth: true
                          elide: Text.ElideRight
                          text: modelData.title || modelData.kind || "Tool"
                          textFormat: Text.PlainText
                          font.family: "Monaco"
                          font.pixelSize: 10
                          font.bold: true
                          color: theme.text
                        }
                        Text {
                          text: modelData.status === "completed" ? "✓"
                            : modelData.status === "failed" ? "✗"
                            : "…"
                          textFormat: Text.PlainText
                          font.family: "Monaco"
                          font.pixelSize: 10
                          font.bold: true
                          color: modelData.status === "completed" ? "#46b850"
                            : modelData.status === "failed" ? "#e03a3e"
                            : "#d99b1a"
                        }
                      }
                    }
                  }

                  TextEdit {
                    visible: !!(client.liveMessage && (client.liveMessage.content_md || "").length > 0)
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WordWrap
                    textFormat: TextEdit.PlainText
                    text: (client.liveMessage && client.liveMessage.content_md) ? client.liveMessage.content_md : ""
                    font.family: theme.font
                    font.pixelSize: 12
                    color: theme.text
                    selectionColor: theme.highlight
                    selectedTextColor: "#ffffff"
                  }

                  Text {
                    visible: !!(client.liveMessage && !(client.liveMessage.content_md || "").length && (client.liveMessage.thought_text || "").length > 0)
                    width: parent.width
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: (client.liveMessage && client.liveMessage.thought_text) ? client.liveMessage.thought_text : ""
                    font.family: theme.font
                    font.pixelSize: 11
                    font.italic: true
                    color: win.mutedText
                    maximumLineCount: 4
                    elide: Text.ElideRight
                  }
                }
              }
            }
          }
        }

        // =====================================================================
        // Bottom Platinum Multi-Line Composer (Attachments, Plan Mode, Mic, Slash)
        // =====================================================================
        Rectangle {
          id: composerArea
          Layout.fillWidth: true
          Layout.preferredHeight: Math.min(220, Math.max(88, composer.implicitHeight + 52 + (client.pendingAttachments.length > 0 ? 28 : 0)))
          color: theme.bar

          Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 1; color: theme.line }
          Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.topMargin: 1; height: 1; color: theme.bevelTop }

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 5

            // Pending attachment chips
            Flow {
              visible: client.pendingAttachments.length > 0
              Layout.fillWidth: true
              spacing: 5
              Repeater {
                model: client.pendingAttachments
                delegate: Rectangle {
                  required property var modelData
                  width: pChipRow.implicitWidth + 10
                  height: 20
                  color: theme.dark ? "#222436" : "#e2e6fa"
                  border.width: 1
                  border.color: theme.highlight
                  Row {
                    id: pChipRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                      text: (modelData.is_image ? "🖼 " : "📎 ") + (modelData.name || "file")
                      textFormat: Text.PlainText
                      font.family: "Monaco"
                      font.pixelSize: 9
                      color: theme.text
                    }
                    Text {
                      text: "×"
                      textFormat: Text.PlainText
                      font.pixelSize: 10
                      font.bold: true
                      color: win.mutedText
                      MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: client.removeAttachment(modelData.id)
                      }
                    }
                  }
                }
              }
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.fillHeight: true
              color: theme.dark ? "#141418" : "#ffffff"
              border.width: 1
              border.color: theme.line

              Flickable {
                anchors.fill: parent
                anchors.margins: 4
                contentWidth: width
                contentHeight: composer.implicitHeight
                clip: true

                TextArea {
                  id: composer
                  width: parent.width
                  text: client.draftText
                  onTextChanged: {
                    if (client.draftText !== text) client.draftText = text
                    win.slashIndex = 0
                  }
                  wrapMode: TextArea.Wrap
                  font.family: theme.font
                  font.pixelSize: 12
                  color: theme.dark ? "#f0f0f4" : "#000000"
                  selectionColor: theme.highlight
                  selectedTextColor: "#ffffff"
                  background: null
                  padding: 3

                  Text {
                    visible: composer.text.length === 0
                    x: 4; y: 4
                    text: "Ask Max…  Type / for skills, Ctrl+V or drop images, Enter to send"
                    textFormat: Text.PlainText
                    font.family: theme.font
                    font.pixelSize: 11
                    color: theme.disabledText
                  }

                  Keys.onPressed: function(ev) {
                    if (win.slashOpen) {
                      if (ev.key === Qt.Key_Down) {
                        win.slashIndex = (win.slashIndex + 1) % win.filteredCommands.length
                        ev.accepted = true
                        return
                      } else if (ev.key === Qt.Key_Up) {
                        win.slashIndex = (win.slashIndex - 1 + win.filteredCommands.length) % win.filteredCommands.length
                        ev.accepted = true
                        return
                      } else if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        win.pickSlashCommand(win.filteredCommands[win.slashIndex])
                        ev.accepted = true
                        return
                      } else if (ev.key === Qt.Key_Escape) {
                        composer.text = ""
                        ev.accepted = true
                        return
                      }
                    }
                    if (ev.key === Qt.Key_V && (ev.modifiers & Qt.ControlModifier)) {
                      // Check clipboard for image; if none, standard text paste runs
                      client.pasteClipboardImage()
                    }
                    if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && !(ev.modifiers & Qt.ShiftModifier)) {
                      ev.accepted = true
                      if (!client.running && (composer.text.trim().length > 0 || client.pendingAttachments.length > 0)) {
                        client.sendPrompt(composer.text)
                      }
                    } else if (ev.key === Qt.Key_Escape && client.running) {
                      ev.accepted = true
                      client.cancelActive()
                    }
                  }
                }
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: 6

              // Plan Mode Toggle
              PlatButton {
                implicitHeight: 22
                label: (client.activeThread && client.activeThread.plan_mode) ? "📐 Plan: ON" : "📐 Plan"
                active: !!(client.activeThread && client.activeThread.plan_mode)
                onClicked: client.togglePlanMode()
              }

              // Clipboard Image Attach button
              PlatButton {
                implicitHeight: 22
                label: "📋 Img"
                onClicked: client.pasteClipboardImage()
              }

              // Superwhisper Voice Dictation button (Shift+Click auto-sends on stop)
              Rectangle {
                id: micBtn
                implicitHeight: 22
                implicitWidth: micLbl.implicitWidth + 14
                color: client.voicePhase === "recording" ? "#d93025"
                  : (client.voicePhase === "processing" ? "#c88a14"
                  : (micMouse.pressed ? theme.highlight : theme.bar))
                border.width: 1
                border.color: win.borderCol
                Rectangle {
                  anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1
                  height: 1; color: theme.bevelTop; visible: client.voicePhase === "idle" && !micMouse.pressed
                }
                Text {
                  id: micLbl
                  anchors.centerIn: parent
                  text: client.voicePhase === "recording" ? "● Stop Mic"
                    : (client.voicePhase === "processing" ? "… Voice" : "🎤 Voice")
                  textFormat: Text.PlainText
                  font.family: theme.font
                  font.pixelSize: 11
                  color: (client.voicePhase !== "idle" || micMouse.pressed) ? "#ffffff" : theme.text
                }
                MouseArea {
                  id: micMouse
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: function(mouse) {
                    theme.playSound("menu-click", "0.24")
                    client.toggleVoice((mouse.modifiers & Qt.ShiftModifier) !== 0)
                  }
                }
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: client.running
                  ? (client.liveToolStatus.length > 0 ? client.liveToolStatus : "Max is thinking…")
                  : (client.voicePhase === "recording" ? "Listening (Shift+click Stop to auto-send)…"
                    : (client.connected ? "Ctrl+N new · Ctrl+K search · Ctrl+Shift+P plan · Ctrl+M voice" : "Connecting to mac-max-daemon…"))
                textFormat: Text.PlainText
                font.family: "Monaco"
                font.pixelSize: 10
                color: win.mutedText
              }

              PlatButton {
                label: client.running ? "Stop" : "Send"
                primary: true
                disabled: !client.running && composer.text.trim().length === 0 && client.pendingAttachments.length === 0
                onClicked: {
                  if (client.running) client.cancelActive()
                  else client.sendPrompt(composer.text)
                }
              }
            }
          }
        }
      }
    }
  }

  // Drag-and-Drop Overlay for Images & Files
  DropArea {
    anchors.fill: parent
    z: 70
    onEntered: function(drag) {
      if (drag.hasUrls) win.dragActive = true
    }
    onExited: win.dragActive = false
    onDropped: function(drop) {
      win.dragActive = false
      if (drop.hasUrls) {
        for (var i = 0; i < drop.urls.length; i++) {
          client.addAttachmentPath(String(drop.urls[i]))
        }
        theme.playSound("menu-click", "0.24")
      }
    }
  }

  Rectangle {
    visible: win.dragActive
    anchors.fill: parent
    anchors.margins: 10
    color: Qt.rgba(0.2, 0.2, 0.6, 0.22)
    border.width: 2
    border.color: theme.highlight
    z: 71
    Rectangle {
      anchors.centerIn: parent
      width: dropTxt.implicitWidth + 28
      height: 36
      color: theme.bar
      border.width: 2
      border.color: theme.line
      Text {
        id: dropTxt
        anchors.centerIn: parent
        text: "📎 Drop files or screenshots to attach to Max"
        textFormat: Text.PlainText
        font.family: theme.font
        font.pixelSize: 13
        font.bold: true
        color: theme.text
      }
    }
  }

  // '/' Slash Commands & Skills Autocomplete Popup above Composer
  Rectangle {
    visible: win.slashOpen
    x: (win.sidebarOpen ? 240 : 10)
    y: Math.max(44, win.height - composerArea.height - height - 4)
    width: Math.min(380, win.width - x - 16)
    height: Math.min(240, slashCol.implicitHeight + 8)
    color: theme.menuBackground
    border.width: 1
    border.color: theme.menuBorder
    z: 58

    Column {
      id: slashCol
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
      spacing: 2

      Repeater {
        model: win.filteredCommands
        delegate: Rectangle {
          required property var modelData
          required property int index
          readonly property bool hi: index === win.slashIndex || slashRowMouse.containsMouse
          width: slashCol.width
          height: 24
          color: hi ? theme.highlight : "transparent"

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6; anchors.rightMargin: 6
            spacing: 6
            Text {
              text: "/" + modelData.name
              textFormat: Text.PlainText
              font.family: "Monaco"
              font.pixelSize: 10
              font.bold: true
              color: hi ? "#ffffff" : theme.highlight
            }
            Text {
              Layout.fillWidth: true
              elide: Text.ElideRight
              text: modelData.description || ""
              textFormat: Text.PlainText
              font.family: theme.font
              font.pixelSize: 10
              color: hi ? "#e8e8ff" : win.mutedText
            }
          }
          MouseArea {
            id: slashRowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: win.pickSlashCommand(modelData)
          }
        }
      }
    }
  }

  // Backdrop click-catcher to dismiss popovers
  MouseArea {
    visible: win.agentPickerOpen || win.modelPickerOpen || win.effortPickerOpen || win.workspacePickerOpen || win.menuThread !== null
    anchors.fill: parent
    z: 40
    onClicked: win.closeAllPopovers()
  }

  // Model Selector Popover
  Rectangle {
    visible: win.modelPickerOpen
    x: Math.min(win.width - 250, Math.max(8, modelBtn.x + 8))
    y: 36
    width: 240
    height: Math.min(300, modelPopCol.implicitHeight + 8)
    color: theme.menuBackground
    border.width: 1
    border.color: theme.menuBorder
    z: 52

    Flickable {
      anchors.fill: parent
      anchors.margins: 4
      contentWidth: width
      contentHeight: modelPopCol.implicitHeight
      clip: true
      Column {
        id: modelPopCol
        width: parent.width
        spacing: 2
        Repeater {
          model: client.agentOptions.models || []
          delegate: Rectangle {
            required property var modelData
            readonly property string curM: (client.activeThread && client.activeThread.model) ? client.activeThread.model : (client.agentOptions.current_model || "")
            readonly property bool isCur: modelData.value === curM
            width: modelPopCol.width
            height: 22
            color: mMouse.containsMouse ? theme.highlight : "transparent"
            Text {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left; anchors.leftMargin: 6
              anchors.right: parent.right; anchors.rightMargin: 6
              elide: Text.ElideRight
              text: (isCur ? "✓ " : "   ") + (modelData.name || modelData.value)
              textFormat: Text.PlainText
              font.family: theme.font
              font.pixelSize: 11
              color: mMouse.containsMouse ? "#ffffff" : theme.text
            }
            MouseArea {
              id: mMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                win.modelPickerOpen = false
                theme.playSound("menu-click", "0.22")
                if (client.activeThreadId) {
                  client.updateThread(client.activeThreadId, { model: modelData.value })
                } else {
                  client.createThread(client.defaultAgent, client.defaultWorkspace, function(ok, t) {
                    if (ok && t) client.updateThread(t.id, { model: modelData.value })
                  })
                }
              }
            }
          }
        }
      }
    }
  }

  // Reasoning Effort Selector Popover
  Rectangle {
    visible: win.effortPickerOpen
    x: Math.min(win.width - 170, Math.max(8, effortBtn.x + 8))
    y: 36
    width: 160
    height: effortPopCol.implicitHeight + 8
    color: theme.menuBackground
    border.width: 1
    border.color: theme.menuBorder
    z: 52

    Column {
      id: effortPopCol
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
      spacing: 2
      Repeater {
        model: client.agentOptions.efforts || []
        delegate: Rectangle {
          required property var modelData
          readonly property string curE: (client.activeThread && client.activeThread.effort) ? client.activeThread.effort : (client.agentOptions.current_effort || "")
          readonly property bool isCur: modelData.value === curE
          width: effortPopCol.width
          height: 22
          color: eMouse.containsMouse ? theme.highlight : "transparent"
          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 6
            text: (isCur ? "✓ " : "   ") + (modelData.name || modelData.value)
            textFormat: Text.PlainText
            font.family: theme.font
            font.pixelSize: 11
            color: eMouse.containsMouse ? "#ffffff" : theme.text
          }
          MouseArea {
            id: eMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              win.effortPickerOpen = false
              theme.playSound("menu-click", "0.22")
              if (client.activeThreadId) {
                client.updateThread(client.activeThreadId, { effort: modelData.value })
              } else {
                client.createThread(client.defaultAgent, client.defaultWorkspace, function(ok, t) {
                  if (ok && t) client.updateThread(t.id, { effort: modelData.value })
                })
              }
            }
          }
        }
      }
    }
  }

  // Workspace Picker Popover (Follow Active Window + Quick Dirs + Browse Folder…)
  Rectangle {
    visible: win.workspacePickerOpen
    x: Math.min(win.width - 280, Math.max(8, wsBtn.x + 8))
    y: 36
    width: 270
    height: Math.min(340, wsPopCol.implicitHeight + 8)
    color: theme.menuBackground
    border.width: 1
    border.color: theme.menuBorder
    z: 52

    Flickable {
      anchors.fill: parent
      anchors.margins: 4
      contentWidth: width
      contentHeight: wsPopCol.implicitHeight
      clip: true

      Column {
        id: wsPopCol
        width: parent.width
        spacing: 2

        // Follow Active Window toggle
        Rectangle {
          width: wsPopCol.width
          height: 24
          color: followMouse.containsMouse ? theme.highlight : "transparent"
          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 6
            text: (client.followActiveWindow ? "✓ " : "   ") + "Follow Active Window CWD"
            textFormat: Text.PlainText
            font.family: theme.font
            font.pixelSize: 11
            font.bold: true
            color: followMouse.containsMouse ? "#ffffff" : theme.text
          }
          MouseArea {
            id: followMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              client.followActiveWindow = !client.followActiveWindow
              theme.playSound("menu-click", "0.22")
              if (client.followActiveWindow && client.activeWindowCwd) {
                if (client.activeThreadId) client.updateThread(client.activeThreadId, { workspace: client.activeWindowCwd })
                else client.defaultWorkspace = client.activeWindowCwd
              }
            }
          }
        }

        // Use focused window's detected CWD right now
        Rectangle {
          visible: client.activeWindowCwd.length > 0
          width: wsPopCol.width
          height: 22
          color: awMouse.containsMouse ? theme.highlight : "transparent"
          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 6
            anchors.right: parent.right; anchors.rightMargin: 6
            elide: Text.ElideMiddle
            text: "◎ Active: " + win.workspaceLabel(client.activeWindowCwd)
            textFormat: Text.PlainText
            font.family: "Monaco"
            font.pixelSize: 10
            color: awMouse.containsMouse ? "#ffffff" : theme.highlight
          }
          MouseArea {
            id: awMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              win.workspacePickerOpen = false
              theme.playSound("menu-click", "0.22")
              if (client.activeThreadId) client.updateThread(client.activeThreadId, { workspace: client.activeWindowCwd })
              else client.defaultWorkspace = client.activeWindowCwd
            }
          }
        }

        Rectangle { width: wsPopCol.width; height: 1; color: win.subtleBorder }

        // Browse Folder… (native zenity picker)
        Rectangle {
          width: wsPopCol.width
          height: 24
          color: browseMouse.containsMouse ? theme.highlight : "transparent"
          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 6
            text: "📂 Browse Folder…"
            textFormat: Text.PlainText
            font.family: theme.font
            font.pixelSize: 11
            color: browseMouse.containsMouse ? "#ffffff" : theme.text
          }
          MouseArea {
            id: browseMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              win.workspacePickerOpen = false
              theme.playSound("menu-click", "0.22")
              client.browseWorkspace()
            }
          }
        }

        Rectangle { width: wsPopCol.width; height: 1; color: win.subtleBorder }

        // Quick / recent workspaces
        Repeater {
          model: client.quickWorkspaces || []
          delegate: Rectangle {
            required property string modelData
            readonly property string curWs: (client.activeThread && client.activeThread.workspace) ? client.activeThread.workspace : client.defaultWorkspace
            readonly property bool isCur: modelData === curWs
            width: wsPopCol.width
            height: 22
            color: qwMouse.containsMouse ? theme.highlight : "transparent"
            Text {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left; anchors.leftMargin: 6
              anchors.right: parent.right; anchors.rightMargin: 6
              elide: Text.ElideMiddle
              text: (isCur ? "✓ " : "   ") + win.workspaceLabel(modelData)
              textFormat: Text.PlainText
              font.family: "Monaco"
              font.pixelSize: 10
              color: qwMouse.containsMouse ? "#ffffff" : theme.text
            }
            MouseArea {
              id: qwMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                win.workspacePickerOpen = false
                theme.playSound("menu-click", "0.22")
                if (client.activeThreadId) client.updateThread(client.activeThreadId, { workspace: modelData })
                else client.defaultWorkspace = modelData
              }
            }
          }
        }
      }
    }
  }

  // Thread Context Menu Popover (Rename, Pin, Archive, Open in Terminal, Delete)
  Rectangle {
    visible: win.menuThread !== null
    x: 110
    y: win.menuY
    width: 164
    height: threadMenuCol.implicitHeight + 8
    color: theme.menuBackground
    border.width: 1
    border.color: theme.menuBorder
    z: 55

    Column {
      id: threadMenuCol
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
      spacing: 2

      Repeater {
        model: win.menuThread ? [
          { action: "rename", label: "Rename…" },
          { action: "pin", label: win.menuThread.pinned ? "Unpin Thread" : "Pin to Top" },
          { action: "archive", label: win.menuThread.archived ? "Unarchive" : "Archive" },
          { action: "terminal", label: "Open in Terminal" },
          { action: "delete", label: "Delete Thread" }
        ] : []
        delegate: Rectangle {
          required property var modelData
          width: threadMenuCol.width
          height: 22
          color: tmMouse.containsMouse ? theme.highlight : "transparent"
          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 8
            text: modelData.label
            textFormat: Text.PlainText
            font.family: theme.font
            font.pixelSize: 11
            color: tmMouse.containsMouse ? "#ffffff" : (modelData.action === "delete" ? "#d04040" : theme.text)
          }
          MouseArea {
            id: tmMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              var t = win.menuThread
              win.menuThread = null
              if (!t) return
              theme.playSound("menu-click", "0.22")
              if (modelData.action === "rename") {
                win.renamingThreadId = t.id
                renameInput.text = t.title || ""
                Qt.callLater(function() { renameInput.forceActiveFocus(); renameInput.selectAll() })
              } else if (modelData.action === "pin") {
                client.updateThread(t.id, { pinned: !t.pinned })
              } else if (modelData.action === "archive") {
                client.updateThread(t.id, { archived: !t.archived })
              } else if (modelData.action === "terminal") {
                client.openInTerminal(t.id)
              } else if (modelData.action === "delete") {
                client.deleteThread(t.id)
              }
            }
          }
        }
      }
    }
  }

  // Native Session Browser & Importer Sheet
  Rectangle {
    visible: win.importSheetOpen
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.38)
    z: 60

    MouseArea {
      anchors.fill: parent
      onClicked: win.importSheetOpen = false
    }

    Rectangle {
      anchors.centerIn: parent
      width: Math.min(parent.width - 48, 560)
      height: Math.min(parent.height - 64, 460)
      color: theme.bar
      border.width: 2
      border.color: theme.line

      MouseArea { anchors.fill: parent }

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        RowLayout {
          Layout.fillWidth: true
          Text {
            text: "Import Native Agent Sessions"
            textFormat: Text.PlainText
            font.family: theme.font
            font.pixelSize: 13
            font.bold: true
            color: theme.text
          }
          Item { Layout.fillWidth: true }
          PlatButton {
            implicitHeight: 20
            label: "Refresh"
            onClicked: client.fetchNativeSessions(win.importAgentFilter, win.importSearchQuery)
          }
          PlatButton {
            implicitHeight: 20
            label: "×"
            onClicked: win.importSheetOpen = false
          }
        }

        // Agent filter pills + search
        RowLayout {
          Layout.fillWidth: true
          spacing: 4
          Repeater {
            model: ["all", "agy", "claude", "codex", "opencode", "kimi"]
            delegate: PlatButton {
              required property string modelData
              implicitHeight: 20
              label: modelData === "all" ? "All" : modelData
              active: win.importAgentFilter === modelData
              onClicked: {
                win.importAgentFilter = modelData
                client.fetchNativeSessions(win.importAgentFilter, win.importSearchQuery)
              }
            }
          }
          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            color: theme.dark ? "#141418" : "#ffffff"
            border.width: 1; border.color: win.borderCol
            TextInput {
              id: importSearch
              anchors.fill: parent
              anchors.leftMargin: 5; anchors.rightMargin: 5
              verticalAlignment: TextInput.AlignVCenter
              font.family: theme.font
              font.pixelSize: 11
              color: theme.text
              clip: true
              onTextChanged: {
                win.importSearchQuery = text
                importSearchDebounce.restart()
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: importSearch.text.length === 0
                text: "Filter…"
                textFormat: Text.PlainText
                font.family: theme.font
                font.pixelSize: 10
                color: theme.disabledText
              }
            }
          }
        }

        // Session list
        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: win.surfaceBg
          border.width: 1
          border.color: theme.line

          Text {
            visible: client.loadingNative || client.nativeSessions.length === 0
            anchors.centerIn: parent
            text: client.loadingNative ? "Scanning local agent sessions…" : "No native sessions found."
            textFormat: Text.PlainText
            font.family: theme.font
            font.pixelSize: 12
            color: win.mutedText
          }

          ListView {
            id: nativeList
            visible: !client.loadingNative && client.nativeSessions.length > 0
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            model: client.nativeSessions
            spacing: 4
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Rectangle {
              required property var modelData
              width: nativeList.width - 6
              height: 54
              color: nsMouse.containsMouse ? theme.highlight : win.cardBg
              border.width: 1
              border.color: win.subtleBorder

              ColumnLayout {
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2

                RowLayout {
                  Layout.fillWidth: true
                  spacing: 6
                  Rectangle {
                    width: agPill.implicitWidth + 8; height: 15
                    color: nsMouse.containsMouse ? "#ffffff" : theme.highlight
                    Text {
                      id: agPill
                      anchors.centerIn: parent
                      text: modelData.agent
                      textFormat: Text.PlainText
                      font.family: "Monaco"
                      font.pixelSize: 9
                      color: nsMouse.containsMouse ? theme.highlight : "#ffffff"
                    }
                  }
                  Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: modelData.title || "Untitled"
                    textFormat: Text.PlainText
                    font.family: theme.font
                    font.pixelSize: 11
                    font.bold: true
                    color: nsMouse.containsMouse ? "#ffffff" : theme.text
                  }
                  Text {
                    text: win.relTime(modelData.updated_at)
                    textFormat: Text.PlainText
                    font.family: "Monaco"
                    font.pixelSize: 9
                    color: nsMouse.containsMouse ? "#e0e0ff" : win.mutedText
                  }
                }

                Text {
                  Layout.fillWidth: true
                  elide: Text.ElideRight
                  text: (modelData.preview || win.workspaceLabel(modelData.workspace))
                  textFormat: Text.PlainText
                  font.family: "Monaco"
                  font.pixelSize: 9
                  color: nsMouse.containsMouse ? "#e8e8ff" : win.mutedText
                }
              }

              MouseArea {
                id: nsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  theme.playSound("menu-click", "0.26")
                  win.importSheetOpen = false
                  client.importNativeSession(modelData)
                }
              }
            }
          }
        }
      }
    }
  }

  // Inline Agent Switcher Popover
  Rectangle {
    visible: win.agentPickerOpen
    x: agentBtn.x + 8
    y: 36
    width: 190
    height: agentPopCol.implicitHeight + 8
    color: theme.menuBackground
    border.width: 1
    border.color: theme.menuBorder
    z: 50

    Column {
      id: agentPopCol
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
      spacing: 2

      Repeater {
        model: client.agents
        delegate: Rectangle {
          required property var modelData
          readonly property bool isCur: modelData.id === (client.activeThread ? client.activeThread.agent : client.defaultAgent)
          width: agentPopCol.width
          height: 22
          color: agMouse.containsMouse ? theme.highlight : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 6
            text: (isCur ? "✓ " : "   ") + modelData.label
            textFormat: Text.PlainText
            font.family: theme.font
            font.pixelSize: 11
            color: agMouse.containsMouse ? "#ffffff" : (modelData.available ? theme.text : theme.disabledText)
          }
          MouseArea {
            id: agMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: modelData.available
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              win.agentPickerOpen = false
              theme.playSound("menu-click", "0.24")
              if (client.activeThreadId) {
                client.updateThread(client.activeThreadId, { agent: modelData.id })
              } else {
                client.createThread(modelData.id, client.defaultWorkspace)
              }
            }
          }
        }
      }
    }
  }
}

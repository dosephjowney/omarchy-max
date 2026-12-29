// Theme adapter for standalone Max Assistant: works on ALL Omarchy themes
// while preserving Mac OS 8 Platinum colors, dark mode, and Appearance highlight
// when mac-os-8 / mac-os-8-dark is active.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root
  visible: false

  property string themeName: ""
  property string highlightName: "lavender"
  property bool soundsMuted: false
  property bool hasMacSound: false

  // Active on every Omarchy theme so standalone installs always show Max
  readonly property bool active: true
  readonly property bool isMacPlatinum: themeName === "mac-os-8" || themeName === "mac-os-8-dark"
  readonly property bool dark: themeName !== "mac-os-8" && themeName.indexOf("light") === -1 && themeName !== "latte" && themeName !== "rose-pine-dawn"
  readonly property bool soundsEnabled: hasMacSound && !soundsMuted

  readonly property var paletteMap: ({
    lavender:   { light: "#333399", dark: "#4c4cb8", soft: "#b4b4e6" },
    graphite:   { light: "#555c68", dark: "#687282", soft: "#b8bec8" },
    bondi:      { light: "#007799", dark: "#008cb3", soft: "#8ad0e2" },
    green:      { light: "#2e7d32", dark: "#3c9a42", soft: "#9cd69f" },
    tangerine:  { light: "#c85200", dark: "#df6410", soft: "#f2b682" },
    strawberry: { light: "#b82452", dark: "#d43c6c", soft: "#ee9bb4" }
  })
  readonly property var activeAccent: paletteMap[highlightName] || paletteMap.lavender

  readonly property string font: isMacPlatinum ? "Charcoal" : "Inter"
  readonly property int fontSize: 12
  readonly property color bar: dark ? "#242428" : "#dddddd"
  readonly property color text: dark ? "#f0f0f4" : "#000000"
  readonly property color disabledText: dark ? "#767682" : "#888888"
  readonly property color highlight: dark ? activeAccent.dark : activeAccent.light
  readonly property color highlightSoft: activeAccent.soft
  readonly property color highlightText: "#ffffff"
  readonly property color line: "#000000"
  readonly property color menuBorder: dark ? "#52525e" : "#000000"
  readonly property color menuBackground: dark ? "#242428" : "#dddddd"
  readonly property color separatorDark: dark ? "#121216" : "#999999"
  readonly property color separatorLight: dark ? "#3c3c46" : "#ffffff"
  readonly property color bevelTop: dark ? "#4a4a58" : "#ffffff"
  readonly property color bevelBottom: dark ? "#121216" : "#aaaaaa"
  readonly property color shadowColor: dark ? Qt.rgba(0, 0, 0, 0.65) : Qt.rgba(0, 0, 0, 0.45)

  function playSound(name, vol) {
    if (!soundsEnabled) return
    Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/mac-sound", name || "menu-click", String(vol || "0.30")])
  }

  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.name"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root.themeName = String(text()).trim()
  }

  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/mac-highlight"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      var v = String(text()).trim()
      root.highlightName = v || "lavender"
    }
    onLoadFailed: root.highlightName = "lavender"
  }

  Process {
    id: soundCheck
    command: ["test", "-x", Quickshell.env("HOME") + "/.local/bin/mac-sound"]
    onExited: function(code) { root.hasMacSound = (code === 0) }
  }

  Timer {
    interval: 2000
    running: root.hasMacSound
    repeat: true
    triggeredOnStart: true
    onTriggered: muteCheck.running = true
  }
  Process {
    id: muteCheck
    command: ["test", "-f", Quickshell.env("HOME") + "/.local/state/omarchy/mac-sounds-muted"]
    onExited: function(code) { root.soundsMuted = (code === 0) }
  }

  Component.onCompleted: soundCheck.running = true
}

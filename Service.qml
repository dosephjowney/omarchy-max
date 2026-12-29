// Standalone Omarchy shell service entry point for Max Assistant.
// Self-bootstraps the ACP daemon when installed via `omarchy plugin add`.
import QtQuick
import Quickshell.Io

Item {
  id: root
  visible: false

  readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")

  Process {
    id: bootstrapProc
    command: [root.pluginDir + "/bin/mac-max-ensure"]
  }

  Component.onCompleted: bootstrapProc.running = true

  MaxTheme { id: maxTheme }
  MaxAssistant { id: maxAssistant; theme: maxTheme; pluginDir: root.pluginDir }
}

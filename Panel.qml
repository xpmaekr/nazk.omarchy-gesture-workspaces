import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Bar widget and panel for touchpad workspace switching.
//
// The actual gesture lives in Hyprland, not in this process. The widget writes
// a generated Lua file into ~/.local/state/omarchy/toggles/hypr, which
// Omarchy's default/hypr/toggles.lua requires on every config reload, then asks
// Hyprland to reload. The file carries only literals this widget produced, so a
// reload never opens or executes anything it did not write itself.
Panel {
  id: root
  moduleName: "xpmaekr.gesture-workspaces"
  ipcTarget: "xpmaekr.gesture-workspaces"
  manageIpc: false

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // ---- Settings, persisted by the shell in shell.json ----
  property bool enabled: settingBool("enabled", true)
  property int fingers: Model.clampFingers(setting("fingers", 3))
  property bool invert: settingBool("invert", false)
  property string mode: Model.normalizeMode(setting("mode", "keys"))
  property int sensitivity: Model.clampSensitivity(setting("sensitivity", 3))

  // Pending slider position while dragging; committed on release so a drag
  // does not write the Lua file and reload Hyprland on every pixel.
  property int pendingSensitivity: sensitivity
  onSensitivityChanged: pendingSensitivity = sensitivity

  readonly property string icon: enabled ? "󰟸" : "󰤳"

  readonly property string modeLabel: mode === "follow"
    ? strings.t("panel.mode.follow")
    : strings.t("panel.mode.keys")

  readonly property string statusText: enabled
    ? strings.t("panel.status.on").arg(fingers).arg(modeLabel)
    : strings.t("panel.status.off")

  readonly property string sensitivityText: strings.t("panel.sensitivity." + sensitivity)

  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string luaPath: home + "/.local/state/omarchy/toggles/hypr/gesture-workspaces.lua"

  // Writes the generated file. The content arrives as an argument, never as
  // part of the script text, so no shell parsing touches it. mktemp creates the
  // temporary file exclusively in the destination directory and mv replaces the
  // destination atomically; rename(2) replaces a symlink instead of following
  // it.
  readonly property string writeScript:
    "dir=\"$HOME/.local/state/omarchy/toggles/hypr\"; " +
    "mkdir -p \"$dir\" || exit 1; " +
    "tmp=\"$(mktemp \"$dir/.gesture-workspaces.XXXXXX\")\" || exit 1; " +
    "printf '%s' \"$1\" > \"$tmp\" && chmod 600 \"$tmp\" && mv -f -- \"$tmp\" \"$dir/gesture-workspaces.lua\""

  // ---- Settings plumbing ----
  // Same optimistic-write pattern as the shipped widgets: a key flipped before
  // the shell has delivered its settings is kept in pendingWrites and replayed
  // over the delivered base, so a fast toggle cannot drop the user's config.
  property var pendingWrites: ({})
  property bool settingsReady: false
  property bool writingSettings: false
  property string lastWritten: ""

  function settingBool(key, fallback) {
    var v = root.setting(key, fallback)
    return v === true || v === "true"
  }

  function setSetting(key, value) {
    var pending = Object.assign({}, root.pendingWrites)
    pending[key] = value
    root.pendingWrites = pending
    var entry = { id: root.moduleName }
    var base = root.settings && typeof root.settings === "object" ? root.settings : {}
    for (var k in base)
      if (k !== "id")
        entry[k] = base[k]
    for (var p in pending)
      entry[p] = pending[p]
    root.writingSettings = true
    root.settings = entry
    root.writingSettings = false
    if (root.settingsReady && root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function") {
      root.pendingWrites = {}
      root.bar.shell.updateEntryInline(root.moduleName, entry)
    }
  }

  function flushSettings() {
    var pending = root.pendingWrites
    root.pendingWrites = {}
    for (var k in pending)
      root.setSetting(k, pending[k])
  }

  function setEnabled(value) {
    setSetting("enabled", value === true)
  }

  function setFingers(value) {
    setSetting("fingers", Model.clampFingers(value))
  }

  function setInvert(value) {
    setSetting("invert", value === true)
  }

  function setMode(value) {
    setSetting("mode", Model.normalizeMode(value))
  }

  function setSensitivity(value) {
    setSetting("sensitivity", Model.clampSensitivity(value))
  }

  // ---- Generated Lua ----
  function buildCurrentLua() {
    return Model.buildLua({
      enabled: root.enabled,
      fingers: root.fingers,
      invert: root.invert,
      mode: root.mode,
      sensitivity: root.sensitivity
    })
  }

  function syncLua() {
    if (!root.settingsReady)
      return
    var lua = root.buildCurrentLua()
    if (!Model.isSafeLuaChunk(lua))
      return
    if (lua === root.lastWritten || lua === currentLua.text())
      return
    root.lastWritten = lua
    Quickshell.execDetached(["bash", "-c", root.writeScript, "gesture-workspaces", lua])
    reloadTimer.restart()
  }

  onSettingsChanged: {
    if (!root.writingSettings) {
      root.settingsReady = true
      root.flushSettings()
    }
    Qt.callLater(root.syncLua)
  }

  Component.onCompleted: Qt.callLater(root.syncLua)

  FileView {
    id: currentLua
    path: root.luaPath
    blockLoading: true
    printErrors: false
    watchChanges: false
  }

  Timer {
    id: reloadTimer
    interval: 350
    onTriggered: Quickshell.execDetached(["hyprctl", "reload"])
  }

  // ---- IPC ----
  IpcHandler {
    target: "xpmaekr.gesture-workspaces"

    function open() { root.open() }
    function close() { root.close() }
    function toggle() { root.toggle() }
    function show() { root.open() }
    function hide() { root.close() }
  }

  // ---- Bar icon ----
  visible: root.bar !== null
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.icon
    onPressed: function(b) {
      if (b === Qt.RightButton)
        root.setEnabled(!root.enabled)
      else
        root.toggle()
    }
  }

  // ---- Popup panel ----
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: column
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.fill: parent
      focus: true
      spacing: Style.space(14)

      // Escape closes the panel; Tab walks the controls below, which handle
      // their own Left/Right (ButtonGroup) and Space/Return (Toggle) keys.
      Keys.onEscapePressed: root.close()

      // ---- Hero ----
      Item {
        width: parent.width
        implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, powerSwitch.implicitHeight)

        Text {
          id: heroIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.icon
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.display
          opacity: root.enabled ? 1.0 : 0.5
        }

        ToggleSwitch {
          id: powerSwitch
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          checked: root.enabled
          foreground: root.bar.foreground
          onToggled: root.setEnabled(!root.enabled)

          PanelToolTip {
            visible: powerSwitch.containsMouse
            text: root.enabled
              ? strings.t("panel.disable")
              : strings.t("panel.enable")
            fontFamily: root.bar.fontFamily
          }
        }

        Column {
          id: heroLabels
          anchors.left: heroIcon.right
          anchors.leftMargin: Style.space(14)
          anchors.right: powerSwitch.left
          anchors.rightMargin: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            width: parent.width
            text: strings.t("panel.title")
            textFormat: Text.PlainText
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.title
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            text: root.statusText
            textFormat: Text.PlainText
            color: Qt.darker(root.bar.foreground, 1.5)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }
      }

      PanelSeparator {
        foreground: root.bar.foreground
      }

      Toggle {
        width: parent.width
        label: strings.t("panel.enabled.label")
        description: strings.t("panel.enabled.description")
        checked: root.enabled
        foreground: root.bar.foreground
        onClicked: root.setEnabled(!root.enabled)
      }

      // ---- Fingers ----
      Column {
        width: parent.width
        spacing: Style.space(8)

        PanelSectionHeader {
          text: strings.t("panel.fingers.header")
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
        }

        ButtonGroup {
          options: ["3", "4"]
          value: String(root.fingers)
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          onChanged: function(value) {
            root.setFingers(Number(value))
          }
        }
      }

      // ---- Animation mode ----
      Column {
        width: parent.width
        spacing: Style.space(8)

        PanelSectionHeader {
          text: strings.t("panel.mode.header")
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
        }

        ButtonGroup {
          options: [
            { value: "keys", label: strings.t("panel.mode.keys") },
            { value: "follow", label: strings.t("panel.mode.follow") }
          ]
          value: root.mode
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          onChanged: function(value) {
            root.setMode(value)
          }
        }

        Text {
          width: parent.width
          text: strings.t("panel.mode.hint")
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          color: Qt.darker(root.bar.foreground, 1.5)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      Toggle {
        width: parent.width
        label: strings.t("panel.invert.label")
        description: strings.t("panel.invert.description")
        checked: root.invert
        foreground: root.bar.foreground
        onClicked: root.setInvert(!root.invert)
      }

      // ---- Sensitivity (follow-finger mode only) ----
      Column {
        width: parent.width
        spacing: Style.space(6)
        opacity: root.mode === "follow" ? 1.0 : 0.45

        Item {
          width: parent.width
          implicitHeight: sensitivityLabel.implicitHeight

          Text {
            id: sensitivityLabel
            anchors.left: parent.left
            text: strings.t("panel.sensitivity.label")
            textFormat: Text.PlainText
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: sensitivityLabel.verticalCenter
            text: root.sensitivityText
            textFormat: Text.PlainText
            color: Qt.darker(root.bar.foreground, 1.4)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        PanelSlider {
          id: sensitivitySlider
          width: parent.width
          bar: root.bar
          minimum: 1
          maximum: 5
          step: 1
          integer: true
          enabled: root.mode === "follow"
          value: root.sensitivity
          onMoved: function(value) {
            root.pendingSensitivity = Math.round(value)
          }
          onReleased: function(value) {
            root.pendingSensitivity = Math.round(value)
            root.setSensitivity(root.pendingSensitivity)
          }
        }

        Text {
          width: parent.width
          visible: root.mode !== "follow"
          text: strings.t("panel.sensitivity.hint")
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          color: Qt.darker(root.bar.foreground, 1.5)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
      }
  }
}

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray

// The Omarchy bar's icons, on the HUD (the bar itself is hidden): one cell
// per bar widget, with its state, and a click opens that widget's own panel
// through its IPC target; the system tray's icons follow.
HPanel {
  id: bar

  required property var sys
  pad: 10

  property date now: new Date()
  // Only while the HUD shows: behind windows it ticks for no one.
  Timer { interval: 1000; repeat: true; running: bar.visible && bar.sys.active; triggeredOnStart: true; onTriggered: bar.now = new Date() }

  property var weather: null
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/weather-current.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { try { bar.weather = JSON.parse(text()) } catch (e) { bar.weather = null } }
  }

  readonly property var sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: bar.sink ? [bar.sink] : [] }
  readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
  readonly property bool muted: !!(sink && sink.audio && sink.audio.muted)

  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property bool btOn: !!(adapter && adapter.enabled)

  property string layout: ""
  Process {
    id: kb
    command: ["hyprctl", "devices", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(this.text)
          var k = (d.keyboards || []).filter(function(x) { return x.main })[0] || (d.keyboards || [])[0]
          bar.layout = k ? String(k.active_keymap || "").slice(0, 2).toLowerCase() : ""
        } catch (e) {}
      }
    }
  }
  // Read once, then again on Hyprland's activelayout events, no polling.
  // The event names any keyboard; the read keeps to the main one.
  Component.onCompleted: kb.running = true
  Connections {
    target: Hyprland
    function onRawEvent(event) { if (event.name === "activelayout" && !kb.running) kb.running = true }
  }

  function g(cp) { return String.fromCodePoint(cp) }
  // The current weather, from its WMO code (and day or night).
  function weatherGlyph(w) {
    if (!w) return g(0xF0590)
    var h = new Date().getHours()
    var day = w.isDay === null || w.isDay === undefined ? (h >= 7 && h < 19) : w.isDay !== false
    // The weather plugin gives either a WMO code or a wttr.in one.
    if ((w.wmoCode === null || w.wmoCode === undefined) && w.wttrCode !== null && w.wttrCode !== undefined) {
      var t = w.wttrCode
      if (t === 113) return day ? g(0xF0599) : g(0xF0594)
      if (t === 116) return day ? g(0xF0595) : g(0xF0F31)
      if (t === 119 || t === 122) return g(0xF0590)
      if ([143, 248, 260].indexOf(t) >= 0) return g(0xF0591)
      if ([200, 386, 389, 392, 395].indexOf(t) >= 0) return g(0xF0593)
      if ([179, 182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377].indexOf(t) >= 0) return g(0xF067F)
      if ([227, 230, 323, 326, 329, 332, 335, 338, 368, 371].indexOf(t) >= 0) return g(0xF0598)
      if ([299, 302, 305, 308, 356, 359].indexOf(t) >= 0) return g(0xF0596)
      return g(0xF0597)
    }
    var c = w.wmoCode
    if (c === null || c === undefined) return g(0xF0590)
    if (c === 0) return day ? g(0xF0599) : g(0xF0594)            // clear
    if (c <= 2) return day ? g(0xF0595) : g(0xF0F31)             // partly cloudy
    if (c === 3) return g(0xF0590)                                // overcast
    if (c <= 48) return g(0xF0591)                                // fog
    if (c <= 57) return g(0xF0597)                                // drizzle
    if (c <= 65) return c >= 63 ? g(0xF0596) : g(0xF0597)         // rain
    if (c <= 67) return g(0xF067F)                                // freezing rain
    if (c <= 77) return g(0xF0598)                                // snow
    if (c <= 82) return c >= 81 ? g(0xF0596) : g(0xF0597)         // showers
    if (c <= 86) return g(0xF0598)                                // snow showers
    return g(0xF0593)                                             // storm
  }
  function batteryGlyph(p, charging) {
    if (charging) return g(0xF0084)
    var steps = [0xF008E, 0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079]
    return g(steps[Math.max(0, Math.min(10, Math.round((p || 0) / 10)))])
  }
  function open(target, fn, args) {
    Quickshell.execDetached(["omarchy-shell", target, fn || "toggle"].concat(args || []))
  }

  // One cell per widget of the bar, in its order.
  // For testing pages: `omarchy-shell austraz.hudwall barIconsTest N` adds N
  // dummy cells.
  property int testExtra: 0
  readonly property var cells: baseCells.concat(Array.from({ length: testExtra }, function(_, k) { return { glyph: "•", value: "test " + (k + 1) } }))
  readonly property var baseCells: [
    { glyph: Qt.formatTime(now, "HH"), value: Qt.formatTime(now, "mm"), target: "austraz.clock", bold: true },
    { glyph: weatherGlyph(weather), value: weather ? Math.round(weather.tempC) + "°" : "–", target: "omarchy.weather" },
    { glyph: g(0xF0EF2), value: "zones", target: "omarchy.elsewhen" },
    { glyph: muted ? g(0xF075F) : g(0xF057E), value: muted ? "mute" : Math.round(volume * 100) + "%", target: "omarchy.audio", on: !muted },
    { glyph: btOn ? g(0xF00AF) : g(0xF00B2), value: btOn ? "on" : "off", target: "omarchy.bluetooth", on: btOn },
    { glyph: "", logo: "tailscale", value: sys.tail.up ? "up" : "down", target: "omarchy.tailscale", on: !!sys.tail.up },
    // `open`: the plugin's `toggle` connects or disconnects the VPN.
    { glyph: g(0xF0582), value: "vpn", target: "io.github.guiestrela.nordvpn", fn: "open" },
    { glyph: g(0xF06A9), value: "agents", target: "omarchy.agents" },
    { glyph: g(0xF0238), value: "focus", target: "austraz.prometheus", fn: "openTab", args: ["session"] },
    { glyph: g(0xF0379), value: "screens", target: "im0001gt.screens" },
    { glyph: g(0xF0100), value: "camguard", target: "austraz.camguard" },
    { glyph: g(0xF011C), value: "flux", target: "shell", fn: "toggle", args: ["flux", "{}"] }
  ]

  // A regular grid over the whole body: the column count that gives the
  // biggest cells; icons scale with the cells, text with their width.
  readonly property int trayCount: SystemTray.items.values ? SystemTray.items.values.length : 0
  readonly property int count: cells.length + trayCount
  readonly property real bodyW: width - 2 * pad
  readonly property real bodyH: height - bodyTop - pad
  readonly property int autoCols: {
    var best = 1, bestK = 0
    for (var c = 1; c <= count; c++) {
      var r = Math.ceil(count / c)
      var k = Math.min(bodyW / c, bodyH / r) / 26
      if (k > bestK) { bestK = k; best = c }
    }
    return best
  }

  // Pages: icons never get smaller than `fMin`. When they do not all fit
  // at that size, the grid stays at its fullest (maxCols x maxRows) and
  // pages: the first gives up its right column to a › arrow, the last its
  // left column to a ‹ arrow, a middle page both; under the arrow, the page
  // (1/3). The wheel turns pages too.
  readonly property real fMin: 1.3
  readonly property int maxCols: Math.max(1, Math.floor(bodyW / (26 * fMin)))
  readonly property int maxRows: Math.max(1, Math.floor(bodyH / (26 * fMin)))
  readonly property bool paged: count > maxCols * maxRows && maxCols >= 3
  // Icons per page, page by page.
  readonly property var pageSizes: {
    if (!paged) return [count]
    var first = (maxCols - 1) * maxRows, middle = (maxCols - 2) * maxRows
    var out = [first], left = count - first
    while (left > first) { out.push(middle); left -= middle }
    out.push(left)
    return out
  }
  readonly property int pages: pageSizes.length
  property int page: 0
  onPagesChanged: page = Math.min(page, pages - 1)
  readonly property int pageStart: { var n = 0; for (var i = 0; i < page; i++) n += pageSizes[i]; return n }
  readonly property bool hasPrev: paged && page > 0
  readonly property bool hasNext: paged && page < pages - 1
  // The columns this page's icons use.
  readonly property int firstCol: hasPrev ? 1 : 0
  readonly property int usedCols: paged ? maxCols - (hasPrev ? 1 : 0) - (hasNext ? 1 : 0) : autoCols
  readonly property int perPage: paged ? pageSizes[page] : count

  readonly property int cols: paged ? maxCols : autoCols
  readonly property int rowsN: paged ? maxRows : Math.ceil(count / cols)
  readonly property real cellW: bodyW / cols
  readonly property real cellH: bodyH / rowsN
  readonly property real f: Math.min(cellW, cellH) / 26

  // Item i's place on its page: rows left to right, the last row centred
  // in the page's columns; off its page, hidden.
  function shown(i) { return i >= pageStart && i < pageStart + perPage }
  function cellX(i) {
    var j = i - pageStart
    var r = Math.floor(j / usedCols)
    var lastRow = Math.ceil(perPage / usedCols) - 1
    var inRow = r === lastRow ? perPage - r * usedCols : usedCols
    return (firstCol + (usedCols - inRow) / 2 + (j - r * usedCols)) * cellW
  }
  function cellY(i) { return Math.floor((i - pageStart) / usedCols) * cellH }
  function turn(d) { page = Math.max(0, Math.min(pages - 1, page + d)) }

  Item {
    anchors.fill: parent
    Repeater {
      model: bar.cells
      Item {
        id: cell
        required property var modelData
        required property int index
        visible: bar.shown(index)
        x: bar.cellX(index); y: bar.cellY(index)
        width: bar.cellW; height: bar.cellH
        Rectangle {
          anchors.fill: parent
          radius: 3
          color: area.containsMouse && area.armed && cell.modelData.target ? bar.pal.alpha(bar.pal.acc, 0.16) : "transparent"
        }
        HText {
          anchors.horizontalCenter: parent.horizontalCenter
          // Text cells (time, temperature) have no caption: centred on the
          // icons' glyph line instead of sitting at its top.
          readonly property real iconY: (bar.cellH - 26 * bar.f) / 2 + bar.f
          y: cell.modelData.text ? iconY + (14 * bar.f * 1.32 - implicitHeight) / 2 : iconY
          text: cell.modelData.glyph
          color: cell.modelData.on === false ? bar.pal.mut : bar.pal.fg
          font.pixelSize: Math.round(cell.modelData.text ? Math.min(12 * bar.f, bar.cellW / 3.4) : 14 * bar.f)
          font.weight: cell.modelData.bold || cell.modelData.text ? Font.DemiBold : Font.Normal
        }
        // Tailscale's mark: nine dots, the "T" lit.
        Grid {
          visible: cell.modelData.logo === "tailscale"
          anchors.horizontalCenter: parent.horizontalCenter
          readonly property real d: 3.6 * bar.f
          y: (bar.cellH - 26 * bar.f) / 2 + bar.f + (14 * bar.f * 1.32 - (3 * d + 2 * spacing)) / 2
          columns: 3; spacing: 1.4 * bar.f
          Repeater {
            model: [0, 0, 0, 1, 1, 1, 0, 1, 0]
            Rectangle {
              required property var modelData
              width: parent.d; height: parent.d; radius: parent.d / 2
              color: cell.modelData.on === false ? bar.pal.mut : bar.pal.fg
              opacity: modelData ? 1 : 0.35
            }
          }
        }
        HText {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          width: parent.width; horizontalAlignment: Text.AlignHCenter
          text: cell.modelData.value
          color: bar.pal.dim; font.pixelSize: Math.max(7, Math.round(7 * bar.f))
        }
        MouseArea {
          id: area
          // A panel opening over the HUD takes the pointer without a leave
          // event: the highlight goes on click, back on the next move in.
          property bool armed: true
          anchors.fill: parent
          hoverEnabled: true
          enabled: !!cell.modelData.target
          cursorShape: Qt.PointingHandCursor
          onEntered: armed = true
          onPositionChanged: armed = true
          onClicked: { armed = false; bar.open(cell.modelData.target, cell.modelData.fn, cell.modelData.args) }
        }
      }
    }
    // The page arrows, each a whole column, the page under the one that
    // leads on (under ‹ on the last page).
    Repeater {
      model: bar.paged ? [-1, 1] : []
      Item {
        id: arrow
        required property var modelData
        readonly property bool next: modelData > 0
        visible: next ? bar.hasNext : bar.hasPrev
        x: next ? (bar.cols - 1) * bar.cellW : 0
        width: bar.cellW; height: bar.bodyH
        Rectangle {
          anchors.fill: parent; radius: 3
          color: arrowArea.containsMouse ? bar.pal.alpha(bar.pal.acc, 0.16) : "transparent"
        }
        HText {
          anchors.centerIn: parent
          anchors.verticalCenterOffset: -6 * bar.f
          text: arrow.next ? bar.g(0xF0142) : bar.g(0xF0141)
          color: bar.pal.acc
          font.pixelSize: Math.round(16 * bar.f)
        }
        HText {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: 10 * bar.f
          visible: arrow.next || !bar.hasNext
          text: (bar.page + 1) + "/" + bar.pages
          color: bar.pal.dim; font.pixelSize: Math.max(7, Math.round(7 * bar.f))
        }
        MouseArea {
          id: arrowArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: bar.turn(arrow.next ? 1 : -1)
        }
      }
    }
    // The wheel turns pages.
    // A notch (120) a page, touchpad strokes adding up.
    WheelHandler {
      enabled: bar.paged
      property real acc: 0
      onWheel: function(event) {
        acc += event.angleDelta.y || event.angleDelta.x
        if (Math.abs(acc) >= 120) { bar.turn(acc < 0 ? 1 : -1); acc = 0 }
      }
    }

    // The system tray.
    Repeater {
      model: SystemTray.items
      Item {
        id: trayItem
        required property var modelData
        required property int index
        visible: bar.shown(bar.cells.length + index)
        x: bar.cellX(bar.cells.length + index); y: bar.cellY(bar.cells.length + index)
        width: bar.cellW; height: bar.cellH
        IconImage {
          id: trayIcon
          anchors.horizontalCenter: parent.horizontalCenter
          y: (bar.cellH - 26 * bar.f) / 2 + 2 * bar.f
          implicitSize: Math.round(14 * bar.f)
          source: trayItem.modelData.icon
          visible: false
          layer.enabled: true
        }
        // The icon's shape filled with the text colour, like the other cells.
        Rectangle {
          id: trayFill
          anchors.fill: trayIcon
          color: bar.pal.fg
          visible: false
          layer.enabled: true
        }
        MultiEffect {
          anchors.fill: trayIcon
          source: trayFill
          maskEnabled: true
          maskSource: trayIcon
          maskThresholdMin: 0.2
          maskSpreadAtMin: 0.2
        }
        HText {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          width: parent.width; horizontalAlignment: Text.AlignHCenter
          text: String(trayItem.modelData.title || trayItem.modelData.id || "").toLowerCase()
          color: bar.pal.dim; font.pixelSize: Math.max(7, Math.round(7 * bar.f))
        }
        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
          cursorShape: Qt.PointingHandCursor
          onClicked: function(mouse) {
            var it = trayItem.modelData
            if (mouse.button === Qt.RightButton || it.onlyMenu) {
              if (it.hasMenu) {
                var pt = trayItem.QsWindow.contentItem.mapFromItem(trayItem, mouse.x, mouse.y)
                it.display(trayItem.QsWindow.window, pt.x, pt.y)
              }
            } else if (mouse.button === Qt.MiddleButton) it.secondaryActivate()
            else it.activate()
          }
          onWheel: function(wheel) { trayItem.modelData.scroll(wheel.angleDelta.y, false) }
        }
      }
    }
  }
}

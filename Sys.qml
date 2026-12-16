import QtQuick
import Quickshell
import Quickshell.Io

// System readings from bin/hudwall-collector, which runs only while the HUD
// is seen. Each line is a JSON object with the sections that were read.
Item {
  id: sys

  property bool active: false
  // The HUD's 8 Hz clock (Hud.qml): readings are applied on its next beat,
  // so they redraw on the frames the HUD draws anyway. -1: at once.
  property int beat: -1
  property var pending: []
  // Applied after the change, not inside it: a reading that flips low power
  // re-evaluates `beat` (Hud.qml), and from within its own change handler
  // that re-evaluation is dropped, leaving beat stuck on its last value with
  // every later reading pending, the battery included, for good.
  onBeatChanged: if (pending.length) Qt.callLater(flush)
  function flush() {
    if (!pending.length) return
    var lines = pending
    pending = []
    for (var i = 0; i < lines.length; i++) ingest(lines[i])
  }
  function receive(line) {
    if (beat < 0) ingest(line)
    else pending.push(line)
  }

  property var cpu: ({})
  property var gpu: ({})
  property var host: ({})
  property var mem: ({})
  property var net: ({})
  property var bat: ({})
  property var procs: []
  property var npu: ({})
  property var peers: ({ geo: false, list: [] })
  property var tail: ({})
  property var batDay: ({})
  property var npuDay: null       // { t0, hours: [{ client: seconds }] x 24, requests }
  property var uptime: []         // [{ name, target, note, open, state, since, ms, code, cert, err, checked }]

  // Short histories for the sparklines (one sample a second).
  property var cpuHist: []
  property var gpuHist: []
  property var gpuWattHist: []
  property var memUsedHist: []
  property var memCacheHist: []
  property var memZramHist: []
  property var downHist: []
  property var upHist: []
  property var npuHist: []

  readonly property string collector: Qt.resolvedUrl("bin/hudwall-collector").toString().replace(/^[a-z]+:\/\//, "")

  function push(list, v, n) {
    var out = list.slice(list.length >= n ? 1 : 0)
    out.push(v)
    return out
  }

  function ingest(line) {
    var d
    try { d = JSON.parse(line) } catch (e) { return }
    if (d.cpu) {
      cpu = d.cpu
      if (d.cpu.total !== undefined) cpuHist = push(cpuHist, d.cpu.total, 60)
    }
    if (d.gpu) {
      gpu = d.gpu
      if (d.gpu.busy !== undefined) gpuHist = push(gpuHist, d.gpu.busy, 60)
      if (d.gpu.watts !== undefined) gpuWattHist = push(gpuWattHist, d.gpu.watts, 60)
    }
    if (d.host) host = d.host
    if (d.mem) {
      mem = d.mem
      memUsedHist = push(memUsedHist, d.mem.used || 0, 60)
      memCacheHist = push(memCacheHist, d.mem.cache || 0, 60)
      memZramHist = push(memZramHist, d.mem.zram || 0, 60)
    }
    if (d.net) {
      net = d.net
      if (d.net.down !== undefined) {
        downHist = push(downHist, d.net.down, 80)
        upHist = push(upHist, d.net.up, 80)
      }
    }
    if (d.bat) bat = d.bat
    if (d.procs) procs = d.procs
    if (d.npu) {
      npu = d.npu
      npuHist = push(npuHist, d.npu.busy ? (d.npu.tps || 0) : 0, 40)
    }
    if (d.peers) peers = d.peers
    if (d.tail) tail = d.tail
    if (d.batDay) batDay = d.batDay
    if (d.npuDay) npuDay = d.npuDay
    if (d.uptime) uptime = d.uptime
  }

  Process {
    id: proc
    command: [sys.collector]
    stdout: SplitParser { onRead: data => sys.receive(data) }
    stderr: SplitParser { onRead: data => console.warn("hudwall-collector:", data) }
    onExited: if (sys.active) restart.start()
  }
  Timer { id: restart; interval: 5000; onTriggered: if (sys.active && !proc.running) proc.running = true }
  onActiveChanged: proc.running = active
  Component.onCompleted: proc.running = active

  // Formatting shared by the panels.
  function bytes(n) {
    if (n === undefined || n === null) return "–"
    if (n >= 1e9) return (n / 1e9).toFixed(1) + " G"
    if (n >= 1e6) return (n / 1e6).toFixed(0) + " M"
    return (n / 1e3).toFixed(0) + " k"
  }
  // A byte rate as bits per second, short: "1.2 Mbps", "85 Kbps".
  function bits(n) {
    if (n === undefined || n === null) return "–"
    var b = n * 8
    function short(v) { return v >= 100 ? Math.round(v) : v >= 10 ? v.toFixed(0) : v.toFixed(1) }
    if (b >= 1e9) return short(b / 1e9) + " Gbps"
    if (b >= 1e6) return short(b / 1e6) + " Mbps"
    if (b >= 1e3) return short(b / 1e3) + " Kbps"
    return Math.round(b) + " bps"
  }
  function rate(n) {
    if (n === undefined || n === null) return "–"
    if (n >= 1e6) return (n / 1e6).toFixed(1) + " MB/s"
    if (n >= 1e3) return (n / 1e3).toFixed(0) + " kB/s"
    return Math.round(n) + " B/s"
  }
}

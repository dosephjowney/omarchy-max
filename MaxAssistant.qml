// Max — Office 98 Classic Macintosh Plus Desktop Assistant & UI for Omarchy's default agent.
// Full desktop-aware companion: walks the floor, jumps onto the dock & open window titlebars,
// sits with dangling feet, bounces on the dock like a trampoline, tracks your cursor & blushes
// when petted, wears headphones when music plays, reacts to Trash, runs CRT gags (Classic Bomb
// fakeout, Mini Pong, Tiny Flying Toaster, Floppy Eject, Coffee Mug, Nightcap), and opens his
// classic pale-yellow Office 98 speech balloon wired straight to Omarchy's default agent.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Item {
  id: root
  required property var theme
  property string pluginDir: ""

  property bool maxHidden: false
  property bool balloonOpen: false
  property bool focusPrimed: false
  readonly property bool thinking: maxClient.running
  property bool continueChat: true
  property bool wanderEnabled: true
  property bool draggingMax: false
  readonly property string agentName: maxClient.activeThread ? maxClient.activeThread.agent : maxClient.defaultAgent
  readonly property string lastQuestion: maxClient.lastQuestion
  readonly property string answerText: maxClient.lastAnswerText

  // Shared ACP daemon client + full resizable Mac OS 8 Platinum chat window
  MaxClient {
    id: maxClient
    onTurnFinished: function(threadId, isError, cancelled) {
      if (isError) {
        root.setActivity("dysentery", 6.5)
        root.theme.playSound("sosumi", "0.35")
      } else if (!cancelled) {
        root.setActivity("celebrate", 2.8)
        root.theme.playSound("sosumi", "0.32")
      }
    }
    onOpenWindowRequested: function(mode, threadId) {
      if (mode === "balloon" && root.shown) {
        maxClient.windowOpen = false
        root.balloonOpen = true
      } else {
        root.balloonOpen = false
        maxClient.windowOpen = true
      }
    }
  }

  MaxChatWindow {
    id: chatWin
    theme: root.theme
    client: maxClient
    onCollapseToBalloon: root.collapseWindowToBalloon()
  }

  function expandToWindow() {
    theme.playSound("windowshade-up", "0.26")
    balloonOpen = false
    maxClient.windowOpen = true
    maxClient.reportUiState(false, true)
  }

  function collapseWindowToBalloon() {
    theme.playSound("windowshade-down", "0.24")
    maxClient.windowOpen = false
    if (root.shown) balloonOpen = true
    maxClient.reportUiState(balloonOpen, false)
  }

  // Autonomous position, multi-platform jumping physics & rich activity state machine
  // Activities: "idle", "walk", "sit", "dance", "moonwalk", "disco", "breakdance", "robot",
  //             "sunglasses", "floppy", "knock", "nap", "curious", "hop", "petted", "bomb",
  //             "pong", "toaster", "dogcow", "fish", "arcade", "matrix", "sadmac", "watch",
  //             "macpaint", "coffee", "trampoline", "sniff_trash", "celebrate", "dizzy",
  //             "dysentery", "coyote", "clippy", "bsod", "dvd", "beachball", "dialup",
  //             "wagon", "fishing", "juggle", "sneeze", "airplane", "umbrella", "ufo",
  //             "jetpack", "helicopter", "rocket", "balloons"
  property real maxX: 400
  property real targetX: 660
  property real maxY: -8
  property real velX: 0
  property real velY: 0
  property bool airborne: false
  property bool tossed: false
  property bool wasHardToss: false
  property bool coyoteFalling: false
  property int coyoteSoundStep: 0
  property string descentMode: ""
  property string pendingDescentMode: ""
  property var descentDeck: []
  property int gagStepFlags: 0

  // 4-tier anti-repetition & pacing director state
  property var gagLastPlayed: ({})
  property real lastRareAt: 0
  property string lastGagTier: "calm"
  property int calmBeatsRemaining: 0
  property var gagDecks: ({ everyday: [], showstopper: [], rare: [] })
  property real spinAngle: 0
  property real spinVel: 0
  property real dragTilt: 0
  property real landingSquash: 0
  property real crashDust: 0
  property string flightMode: ""
  property real flightTilt: 0
  property int flightDir: 1
  property real flightCruiseY: 260
  property int balloonCount: 3
  property real balloonPopFlash: 0
  property real rotorAngle: 0
  property int flightStepFlags: 0
  property int facing: 1
  property string activity: "walk"
  property real activityTimeLeft: 10.0
  property real activityElapsed: 0
  property real walkPhase: 0
  property int trampolineBounces: 0
  property int jumpAttempts: 0

  // Live desktop environment sensed via mac-max-sense
  property bool dockValid: false
  property real dockLeft: 516
  property real dockRight: 924
  property real dockTopFromBottom: 53
  property var windowRoofs: []
  property string targetRoofId: ""
  property string currentRoofId: ""
  property real desiredSurfaceY: -8
  property int trashCount: 0
  property int prevTrashCount: -1
  property bool audioPlaying: false

  // Live pointer tracking & petting state
  property real cursorX: -1000
  property real cursorY: -1000
  property bool cursorNear: false

  readonly property real groundY: -8
  readonly property bool shown: theme.active && !maxHidden
  readonly property string homeDir: Quickshell.env("HOME")
  readonly property real screenW: (maxWin.screen && maxWin.screen.width > 0) ? maxWin.screen.width : 1440
  readonly property real screenH: (maxWin.screen && maxWin.screen.height > 0) ? maxWin.screen.height : 900
  readonly property real minX: 16
  readonly property real maxAllowedX: Math.max(120, screenW - 116)
  readonly property real maxAllowedY: Math.max(120, screenH - 112 - 26)

  function currentHour() {
    return (new Date()).getHours()
  }
  readonly property bool isLateNight: {
    var h = currentHour()
    return h >= 23 || h < 5
  }
  readonly property bool isMorning: {
    var h = currentHour()
    return h >= 5 && h < 11
  }

  // Return the highest standable surface at or below (currentY + tolerance) at xPos
  function surfaceInfoAt(xPos, currentY, allowHighStep) {
    var cx = xPos + 48
    var best = { y: groundY, kind: "floor", id: "" }
    var cap = allowHighStep ? (currentY + 9999) : (currentY + 14)

    if (dockValid && cx >= dockLeft + 10 && cx <= dockRight - 10) {
      if (dockTopFromBottom <= cap && dockTopFromBottom > best.y) {
        best = { y: dockTopFromBottom, kind: "dock", id: "dock" }
      }
    }
    for (var i = 0; i < windowRoofs.length; i++) {
      var w = windowRoofs[i]
      if (cx >= w.left && cx <= w.right) {
        if (w.topFromBottom <= cap && w.topFromBottom > best.y) {
          best = { y: w.topFromBottom, kind: "window", id: w.id }
        }
      }
    }
    return best
  }

  function surfaceYAt(xPos) {
    return surfaceInfoAt(xPos, maxY, false).y
  }

  // Return the highest standable surface crossed while falling from prevY to newY
  function crossedSurfaceAt(xPos, prevY, newY) {
    var cx = xPos + 48
    var best = null
    if (newY <= groundY) {
      best = { y: groundY, kind: "floor", id: "" }
    }
    if (dockValid && cx >= dockLeft + 10 && cx <= dockRight - 10) {
      if (prevY >= dockTopFromBottom - 6 && newY <= dockTopFromBottom) {
        if (!best || dockTopFromBottom > best.y) {
          best = { y: dockTopFromBottom, kind: "dock", id: "dock" }
        }
      }
    }
    for (var i = 0; i < windowRoofs.length; i++) {
      var w = windowRoofs[i]
      if (cx >= w.left && cx <= w.right) {
        if (prevY >= w.topFromBottom - 6 && newY <= w.topFromBottom) {
          if (!best || w.topFromBottom > best.y) {
            best = { y: w.topFromBottom, kind: "window", id: w.id }
          }
        }
      }
    }
    return best
  }

  readonly property bool onDock: dockValid && !airborne && Math.abs(maxY - dockTopFromBottom) < 6
  readonly property bool onWindowRoof: !airborne && currentRoofId !== "" && currentRoofId !== "dock"

  // Poll desktop awareness (faster while perched on a floating window so closing it triggers Wile E. Coyote promptly!)
  Timer {
    interval: root.onWindowRoof ? 1000 : 4000
    running: root.theme.active
    repeat: true
    triggeredOnStart: true
    onTriggered: senseProc.running = true
  }
  Process {
    id: senseProc
    command: [root.pluginDir ? (root.pluginDir + "/bin/mac-max-sense") : (root.homeDir + "/.local/bin/mac-max-sense")]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          root.maxHidden = !!d.hidden
          root.audioPlaying = !!d.audioPlaying

          var newTrash = d.trashCount || 0
          if (root.prevTrashCount > 0 && newTrash === 0 && root.shown && !root.balloonOpen) {
            // User just emptied the Trash — celebrate!!
            root.setActivity("celebrate", 3.2)
            root.velY = 300
            root.airborne = true
          }
          root.prevTrashCount = newTrash
          root.trashCount = newTrash

          if (d.dock) {
            root.dockValid = true
            root.dockLeft = d.dock.left
            root.dockRight = d.dock.right
            root.dockTopFromBottom = d.dock.topFromBottom
          } else {
            root.dockValid = false
          }

          var prevRoofs = root.windowRoofs
          var nextRoofs = d.windows || []
          var lostRoof = false
          // If Max is riding on a window that moved or closed, react!
          if (root.currentRoofId && root.currentRoofId !== "dock" && !root.airborne && !root.draggingMax && root.flightMode === "" && root.activity !== "coyote") {
            var oldR = null, newR = null
            for (var i = 0; i < prevRoofs.length; i++) if (prevRoofs[i].id === root.currentRoofId) oldR = prevRoofs[i]
            for (var j = 0; j < nextRoofs.length; j++) if (nextRoofs[j].id === root.currentRoofId) newR = nextRoofs[j]
            if (oldR && newR) {
              var shiftX = newR.left - oldR.left
              if (Math.abs(shiftX) > 1 && Math.abs(shiftX) < 400) {
                root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, root.maxX + shiftX))
                root.targetX = Math.max(root.minX, Math.min(root.maxAllowedX, root.targetX + shiftX))
              }
              root.maxY = newR.topFromBottom
            } else if (oldR && !newR && root.maxY > root.groundY + 30) {
              lostRoof = true
            }
          }
          root.windowRoofs = nextRoofs
          if (lostRoof) {
            root.triggerCoyoteFall()
          }

          // Reconcile active jump target if the target window/dock vanished or moved
          if (root.targetRoofId === "dock") {
            if (!root.dockValid) {
              root.targetRoofId = ""
              root.desiredSurfaceY = root.groundY
            } else {
              root.desiredSurfaceY = root.dockTopFromBottom
            }
          } else if (root.targetRoofId !== "") {
            var tgtR = null
            for (var k = 0; k < nextRoofs.length; k++) {
              if (nextRoofs[k].id === root.targetRoofId) { tgtR = nextRoofs[k]; break }
            }
            if (!tgtR) {
              root.targetRoofId = ""
              root.desiredSurfaceY = root.groundY
            } else {
              var lo = Math.max(root.minX + 48, tgtR.left)
              var hi = Math.min(root.maxAllowedX + 48, tgtR.right)
              if (hi < lo) {
                root.targetRoofId = ""
                root.desiredSurfaceY = root.groundY
              } else {
                root.desiredSurfaceY = tgtR.topFromBottom
                var tgtCx = root.targetX + 48
                if (tgtCx < lo || tgtCx > hi) {
                  root.targetX = Math.max(root.minX, Math.min(root.maxAllowedX, (lo + hi) * 0.5 - 48))
                }
              }
            }
          }
        } catch (err) {}
      }
    }
  }

  // Lightweight live cursor position check (adaptive interval: faster when pointer is near Max)
  Timer {
    interval: root.cursorNear ? 250 : 650
    running: maxWin.visible && !root.balloonOpen && !root.draggingMax && !maxClient.windowOpen && root.activity !== "nap"
    repeat: true
    onTriggered: cursorProc.running = true
  }
  Process {
    id: cursorProc
    command: ["hyprctl", "cursorpos"]
    stdout: StdioCollector {
      onStreamFinished: {
        var parts = text.trim().split(",")
        if (parts.length >= 2) {
          var cx = parseFloat(parts[0])
          var cy = parseFloat(parts[1])
          if (!isNaN(cx) && !isNaN(cy)) {
            root.cursorX = cx
            root.cursorY = cy
            var mx = root.maxX + 48
            var my = root.screenH - root.maxY - 56
            var dist = Math.hypot(cx - mx, cy - my)
            root.cursorNear = (dist < 280)
          }
        }
      }
    }
  }

  Timer {
    id: focusPrimeTimer
    interval: 80
    repeat: false
    onTriggered: root.focusPrimed = true
  }

  onBalloonOpenChanged: {
    maxClient.reportUiState(balloonOpen, maxClient.windowOpen)
    if (balloonOpen) {
      if (activity !== "dysentery") setActivity("idle", 6.0)
      focusPrimeTimer.restart()
      focusPrimed = false
      Qt.callLater(function() { promptInput.forceActiveFocus() })
    } else {
      focusPrimeTimer.stop()
      focusPrimed = false
    }
  }

  function setActivity(name, duration) {
    activity = name
    activityTimeLeft = duration
    activityElapsed = 0
    jumpAttempts = 0
    gagStepFlags = 0
    if (name !== "walk") {
      targetRoofId = ""
      desiredSurfaceY = groundY
    }
    if (name !== "jetpack" && name !== "helicopter" && name !== "rocket" && name !== "balloons") {
      flightMode = ""
      flightTilt = 0
    }
    if (name === "trampoline") trampolineBounces = 0
  }

  function pickNextDescentMode() {
    var modes = ["umbrella", "parachute", "glider", "cape"]
    var d = (descentDeck || []).slice()
    if (d.length === 0) {
      d = modes.slice()
      for (var i = d.length - 1; i > 0; i--) {
        var j = Math.floor(Math.random() * (i + 1))
        var tmp = d[i]; d[i] = d[j]; d[j] = tmp
      }
    }
    var picked = d.shift()
    descentDeck = d
    return picked
  }

  function startDescent(mode) {
    var m = mode || pickNextDescentMode()
    balloonOpen = false
    draggingMax = false
    tossed = false
    wasHardToss = false
    coyoteFalling = false
    flightMode = ""
    spinAngle = 0
    spinVel = 0
    currentRoofId = ""
    targetRoofId = ""
    descentMode = m
    pendingDescentMode = ""
    airborne = true
    velY = Math.max(-40.0, velY)
    velX = (m === "glider") ? (facing * 150.0) : (m === "cape" ? (facing * 120.0) : (facing * 32.0))
    theme.playSound("windowshade-up", "0.22")
  }

  function doFloatDown() {
    var modes = ["umbrella", "parachute", "glider", "cape"]
    var nextIdx = (modes.indexOf(descentMode || pendingDescentMode) + 1) % modes.length
    var nextMode = modes[nextIdx]
    if (maxY > groundY + 130) {
      startDescent(nextMode)
    } else {
      // Launch up high first, then pop the umbrella/parachute/glider/cape right at the apex!
      balloonOpen = false
      draggingMax = false
      tossed = false
      wasHardToss = false
      coyoteFalling = false
      flightMode = ""
      descentMode = ""
      pendingDescentMode = nextMode
      airborne = true
      velX = facing * 65.0
      velY = 690.0
      theme.playSound("menu-click", "0.26")
    }
  }

  function triggerCoyoteFall() {
    balloonOpen = false
    currentRoofId = ""
    targetRoofId = ""
    velX = 0
    velY = 0
    airborne = false
    tossed = false
    wasHardToss = false
    coyoteFalling = false
    descentMode = ""
    pendingDescentMode = ""
    coyoteSoundStep = 0
    setActivity("coyote", 2.4)
  }

  function startFlight(mode) {
    balloonOpen = false
    draggingMax = false
    airborne = false
    tossed = false
    wasHardToss = false
    coyoteFalling = false
    descentMode = ""
    pendingDescentMode = ""
    velX = 0
    velY = 0
    spinAngle = 0
    spinVel = 0
    flightTilt = 0
    flightStepFlags = 0
    balloonPopFlash = 0
    flightMode = mode
    flightDir = (maxX > screenW * 0.5) ? -1 : 1
    facing = flightDir
    flightCruiseY = Math.min(maxAllowedY - 45, Math.max(210, maxY + 210 + Math.random() * 140))
    balloonCount = 3
    if (mode === "jetpack") setActivity("jetpack", 4.6)
    else if (mode === "helicopter") setActivity("helicopter", 5.4)
    else if (mode === "rocket") setActivity("rocket", 3.8)
    else if (mode === "balloons") setActivity("balloons", 5.4)
    theme.playSound("windowshade-up", "0.22")
  }

  function launchJumpToHeight(targetSurfY) {
    var delta = Math.max(18, targetSurfY - maxY)
    // v = sqrt(2 * g * (delta + clearance)) so Max arcs gracefully onto ANY window roof!
    var maxVel = Math.max(1600.0, Math.sqrt(2.0 * 1280.0 * (screenH + 60.0)))
    velY = Math.min(maxVel, Math.sqrt(2.0 * 1280.0 * (delta + 42.0)))
    airborne = true
    theme.playSound("menu-click", "0.18")
  }

  function startWalkTo(destX, destRoofId, destSurfY) {
    var clamped = Math.max(minX, Math.min(maxAllowedX, destX))
    targetRoofId = destRoofId || ""
    desiredSurfaceY = (typeof destSurfY === "number") ? destSurfY : groundY
    if (Math.abs(clamped - maxX) < 30 && Math.abs(desiredSurfaceY - maxY) < 12) {
      clamped = (maxX < screenW * 0.5)
        ? Math.min(maxAllowedX, screenW * 0.65 + Math.random() * (screenW * 0.22))
        : Math.max(minX, 24 + Math.random() * (screenW * 0.22))
      targetRoofId = ""
      desiredSurfaceY = groundY
    }
    targetX = clamped
    facing = (targetX >= maxX) ? 1 : -1
    setActivity("walk", 16.0)
  }

  function jumpToWindowRoof() {
    var reachable = []
    var maxChatChoice = null
    for (var i = 0; i < windowRoofs.length; i++) {
      var rw = windowRoofs[i]
      var lo = Math.max(minX + 48, rw.left)
      var hi = Math.min(maxAllowedX + 48, rw.right)
      if (hi >= lo) {
        var entry = { w: rw, lo: lo, hi: hi }
        reachable.push(entry)
        if (rw.isMaxChat) maxChatChoice = entry
      }
    }
    if (reachable.length === 0) {
      jumpToDock()
      return
    }
    var pick = (maxChatChoice && Math.random() < 0.72)
      ? maxChatChoice
      : reachable[Math.floor(Math.random() * reachable.length)]
    var span = pick.hi - pick.lo
    var landCx = (span > 40)
      ? (pick.lo + 20 + Math.random() * (span - 40))
      : (pick.lo + span * 0.5)
    startWalkTo(landCx - 48, pick.w.id, pick.w.topFromBottom)
  }

  function jumpToDock() {
    var cx = dockValid ? (dockLeft + (dockRight - dockLeft) * (0.2 + Math.random() * 0.6) - 48) : (screenW * 0.5 - 48)
    startWalkTo(cx, "dock", dockValid ? dockTopFromBottom : groundY)
  }

  function durationForGag(name) {
    if (name === "nap") return 9.5 + Math.random() * 4.5
    if (name === "fishing" || name === "ufo" || name === "wagon") return 6.2
    if (name === "pong" || name === "fish" || name === "arcade" || name === "dvd" || name === "umbrella") return 5.8
    if (name === "juggle" || name === "clippy") return 5.2
    if (name === "bomb" || name === "sadmac" || name === "knock" || name === "sneeze") return 3.9
    if (name === "bsod" || name === "beachball" || name === "dialup" || name === "airplane") return 4.6
    if (name === "breakdance") return 4.4
    return 4.8
  }

  function _canPlayGag(name, cooldownSec) {
    var now = Date.now() / 1000.0
    var last = gagLastPlayed[name] || 0
    return (now - last) >= cooldownSec
  }

  function _markGagPlayed(name, tier) {
    var now = Date.now() / 1000.0
    var next = Object.assign({}, gagLastPlayed)
    next[name] = now
    gagLastPlayed = next
    lastGagTier = tier
    if (tier === "rare") {
      lastRareAt = now
      calmBeatsRemaining = 2
    } else if (tier === "showstopper") {
      calmBeatsRemaining = (Math.random() < 0.65) ? 2 : 1
    } else if (tier === "everyday") {
      calmBeatsRemaining = 1
    }
  }

  function _drawFromDeck(tier, pool, cooldownSec) {
    var deck = (gagDecks[tier] || []).slice()
    if (deck.length === 0) {
      deck = pool.slice()
      for (var i = deck.length - 1; i > 0; i--) {
        var j = Math.floor(Math.random() * (i + 1))
        var tmp = deck[i]; deck[i] = deck[j]; deck[j] = tmp
      }
    }
    var picked = ""
    var kept = []
    for (var k = 0; k < deck.length; k++) {
      var cand = deck[k]
      if (!picked && cand !== activity && _canPlayGag(cand, cooldownSec)) {
        picked = cand
      } else {
        kept.push(cand)
      }
    }
    var nextDecks = Object.assign({}, gagDecks)
    nextDecks[tier] = kept
    gagDecks = nextDecks
    return picked
  }

  function _doCalmBeat() {
    lastGagTier = "calm"
    if (calmBeatsRemaining > 0) calmBeatsRemaining -= 1

    if (!wanderEnabled) {
      setActivity("idle", 4.5 + Math.random() * 3.5)
      return
    }
    if (onWindowRoof && activity !== "sit" && Math.random() < 0.45) {
      setActivity("sit", 5.5 + Math.random() * 3.5)
      return
    }
    var r = Math.random()
    if (r < 0.52) {
      var roll = Math.random()
      if (roll < 0.34 && windowRoofs.length > 0) jumpToWindowRoof()
      else if (roll < 0.62 && dockValid) jumpToDock()
      else if (roll < 0.78) startWalkTo(Math.max(minX, screenW - 210), "", groundY)
      else startWalkTo(24 + Math.random() * (screenW * 0.45), "", groundY)
    } else {
      setActivity("idle", 3.8 + Math.random() * 3.0)
    }
  }

  function pickNextActivity() {
    var now = Date.now() / 1000.0
    var everydayPool = [
      "pong", "fish", "arcade", "matrix", "watch", "macpaint", "toaster",
      "dogcow", "floppy", "sunglasses", "coffee", "knock",
      "dvd", "beachball", "dialup", "umbrella", "airplane"
    ]
    var showstopperPool = [
      "dance", "moonwalk", "disco", "breakdance", "robot",
      "bomb", "sadmac", "clippy", "bsod", "juggle", "sneeze"
    ]
    var rarePool = [
      "ufo", "wagon", "jetpack", "helicopter", "rocket", "balloons"
    ]

    // Enforce calm breathing room after showstoppers / rare Easter eggs!
    if (calmBeatsRemaining > 0) {
      _doCalmBeat()
      return
    }

    // Contextual triggers (each gated by its own cooldown so they never loop!)
    if (onWindowRoof && _canPlayGag("fishing", 300) && Math.random() < 0.32) {
      _markGagPlayed("fishing", "showstopper")
      setActivity("fishing", durationForGag("fishing"))
      return
    }
    if (onDock && _canPlayGag("trampoline", 300) && Math.random() < 0.25) {
      _markGagPlayed("trampoline", "everyday")
      setActivity("trampoline", 3.6)
      return
    }
    if (isLateNight && _canPlayGag("nap", 600) && Math.random() < 0.26) {
      _markGagPlayed("nap", "everyday")
      setActivity("nap", durationForGag("nap"))
      return
    }
    if (isMorning && _canPlayGag("coffee", 600) && Math.random() < 0.20) {
      _markGagPlayed("coffee", "everyday")
      setActivity("coffee", durationForGag("coffee"))
      return
    }

    // 4-tier weighted pacing: ~55% calm, ~30% everyday, ~12% showstopper, ~3% ultra-rare
    var r = Math.random()
    if (r < 0.55) {
      _doCalmBeat()
      return
    }

    // Ultra-rare Easter eggs (20 min shared global cooldown, 40 min per-gag)
    if (r >= 0.97 && (now - lastRareAt) >= 1200) {
      var rarePick = _drawFromDeck("rare", rarePool, 2400)
      if (rarePick) {
        _markGagPlayed(rarePick, "rare")
        if (rarePick === "jetpack" || rarePick === "helicopter" || rarePick === "rocket" || rarePick === "balloons") {
          if (wanderEnabled) { startFlight(rarePick); return }
        } else {
          setActivity(rarePick, durationForGag(rarePick))
          return
        }
      }
    }

    // Showstoppers (10 min per-gag cooldown, never back-to-back!)
    if (r >= 0.85 && lastGagTier !== "showstopper") {
      var showPick = _drawFromDeck("showstopper", showstopperPool, 600)
      if (showPick) {
        _markGagPlayed(showPick, "showstopper")
        setActivity(showPick, durationForGag(showPick))
        return
      }
    }

    // Everyday CRT & light gags (4 min per-gag cooldown, never two everyday back-to-back!)
    if (lastGagTier !== "everyday") {
      var evPick = _drawFromDeck("everyday", everydayPool, 240)
      if (evPick) {
        _markGagPlayed(evPick, "everyday")
        setActivity(evPick, durationForGag(evPick))
        return
      }
    }

    // Graceful fallback to a calm beat if everything is cooling down
    _doCalmBeat()
  }

  function doDance() {
    var dances = ["disco", "moonwalk", "breakdance", "robot", "dance"]
    var idx = (dances.indexOf(activity) + 1) % dances.length
    var next = dances[idx]
    setActivity(next, durationForGag(next))
    theme.playSound("menu-click", "0.30")
  }

  function doScreenGag() {
    var gags = [
      "clippy", "bsod", "dvd", "beachball", "dialup", "wagon",
      "dogcow", "fish", "arcade", "matrix", "sadmac", "watch", "macpaint", "pong", "toaster", "bomb"
    ]
    var idx = (gags.indexOf(activity) + 1) % gags.length
    var next = gags[idx]
    setActivity(next, durationForGag(next))
    theme.playSound("menu-click", "0.30")
  }

  function doTrick() {
    var tricks = [
      "juggle", "sneeze", "fishing", "airplane", "umbrella", "ufo",
      "clippy", "bsod", "dvd", "beachball", "dialup", "wagon",
      "disco", "breakdance", "moonwalk", "robot", "dogcow", "fish", "arcade",
      "matrix", "sadmac", "macpaint", "watch", "pong", "toaster", "bomb",
      "coffee", "sunglasses", "floppy", "knock", "trampoline", "nap"
    ]
    var idx = (tricks.indexOf(activity) + 1) % tricks.length
    var next = tricks[idx]
    setActivity(next, durationForGag(next))
    theme.playSound("menu-click", "0.30")
  }

  function doEasterEgg() {
    var eggs = ["ufo", "wagon", "clippy", "bsod", "dvd", "juggle", "sneeze", "fishing", "umbrella", "airplane", "beachball", "dialup"]
    var idx = (eggs.indexOf(activity) + 1) % eggs.length
    var next = eggs[idx]
    setActivity(next, durationForGag(next))
    theme.playSound("menu-click", "0.30")
  }

  function submitPrompt(text, inTerminal) {
    var q = String(text || "").trim()
    if (!q) {
      if (inTerminal) {
        theme.playSound("menu-click", "0.30")
        balloonOpen = false
        maxClient.openInTerminal()
      }
      return
    }
    if (inTerminal) {
      theme.playSound("menu-click", "0.32")
      balloonOpen = false
      maxClient.draftText = ""
      Quickshell.execDetached(["omarchy-agent", "--prompt", q])
      return
    }
    setActivity("idle", 30.0)
    theme.playSound("menu-click", "0.30")
    if (!continueChat && maxClient.activeThreadId) {
      maxClient.createThread(maxClient.defaultAgent, maxClient.defaultWorkspace, function(ok, t) {
        if (ok && t) maxClient.sendPrompt(q)
      })
    } else {
      maxClient.sendPrompt(q)
    }
  }

  function cancelAsk() {
    maxClient.cancelActive()
  }

  // =========================================================================
  // 1. Max Character Desktop Window (full-screen pass-through, zero resize glitches!)
  // =========================================================================
  PanelWindow {
    id: maxWin
    visible: root.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "mac-max-assistant"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Idle: only Max's 96x112 box takes pointer input; while dragging: full-screen capture!
    mask: root.draggingMax ? null : maxHitRegion

    Region {
      id: maxHitRegion
      item: maxBox
    }

    Item {
      id: maxBox
      x: Math.round(root.maxX)
      y: Math.round((maxWin.height > 0 ? maxWin.height : root.screenH) - root.maxY - height)
      width: 96
      height: 112

      Canvas {
        id: maxCanvas
        x: -44
        y: -56
        width: 184
        height: 204
        renderTarget: Canvas.FramebufferObject

      property real tick: 0
      property real blinkTimer: 0
      property bool blinking: false
      property real lookX: 0
      property real lookY: 0
      property real targetLookX: 0
      property real targetLookY: 0
      property bool hovered: maxMouse.containsMouse
      property string _lastPaintKey: ""

      // Mini CRT Pong state
      property real pongBx: 45
      property real pongBy: 49
      property real pongVx: 1.35
      property real pongVy: 0.95

      // 3-tier adaptive frame rate: ~24fps for motion/gags/blinks, ~7fps while thinking, ~5fps poll when calm/idle (skips repaint when unchanged).
      readonly property int targetIntervalMs: (root.draggingMax
        || root.airborne
        || root.flightMode !== ""
        || root.landingSquash > 0
        || root.crashDust > 0
        || root.balloonPopFlash > 0
        || maxCanvas.blinking
        || (root.audioPlaying && root.activity !== "nap" && root.activity !== "dysentery")
        || (!root.thinking
            && root.activity !== "idle"
            && root.activity !== "sit"
            && root.activity !== "nap"
            && root.activity !== "sunglasses"
            && root.activity !== "coffee"
            && root.activity !== "curious"
            && root.activity !== "petted"
            && root.activity !== "sadmac"
            && root.activity !== "bsod"
            && root.activity !== "dysentery"
            && root.activity !== "sniff_trash"))
        ? 42
        : (root.thinking ? 140 : 200)

      Timer {
        id: animTimer
        property double lastTickMs: 0
        interval: maxCanvas.targetIntervalMs
        running: maxWin.visible
        repeat: true
        onRunningChanged: {
          if (running) lastTickMs = Date.now()
        }
        onTriggered: {
          var nowMs = Date.now()
          var dt = lastTickMs > 0
            ? Math.min(0.15, Math.max(0.016, (nowMs - lastTickMs) / 1000.0))
            : (interval / 1000.0)
          lastTickMs = nowMs
          var frameScale = dt / 0.033
          maxCanvas.tick += dt
          root.activityElapsed += dt

          if (root.landingSquash > 0) {
            root.landingSquash = Math.max(0, root.landingSquash - dt * 5.5)
          }
          if (root.crashDust > 0) {
            root.crashDust = Math.max(0, root.crashDust - dt * 1.9)
          }
          if (root.balloonPopFlash > 0) {
            root.balloonPopFlash = Math.max(0, root.balloonPopFlash - dt * 4.5)
          }

          // Update Mini Pong ball when playing CRT Pong
          if (root.activity === "pong") {
            maxCanvas.pongBx += maxCanvas.pongVx * frameScale
            maxCanvas.pongBy += maxCanvas.pongVy * frameScale
            if (maxCanvas.pongBx < 30 || maxCanvas.pongBx > 60) maxCanvas.pongVx = -maxCanvas.pongVx
            if (maxCanvas.pongBy < 37 || maxCanvas.pongBy > 60) maxCanvas.pongVy = -maxCanvas.pongVy
          }

          // 2D jump, throw, silly flights, Wile E. Coyote hang-time, wall/ceiling bounce & gravity physics
          if (root.draggingMax) {
            // Smooth pendulum tilt decay while held still
            root.dragTilt *= Math.pow(0.80, frameScale)
          } else if (root.activity === "coyote" && !root.airborne) {
            // Classic Wile E. Coyote delayed fall: oblivious -> looks down -> YIKES! -> PLUMMET!
            var cEl = root.activityElapsed
            if (cEl >= 0.42 && root.coyoteSoundStep === 0) {
              root.coyoteSoundStep = 1
              root.theme.playSound("menu-click", "0.22")
            } else if (cEl >= 0.85 && root.coyoteSoundStep === 1) {
              root.coyoteSoundStep = 2
              root.theme.playSound("sosumi", "0.26")
            } else if (cEl >= 1.42 && root.coyoteSoundStep === 2) {
              root.coyoteSoundStep = 3
              root.coyoteFalling = true
              root.airborne = true
              root.tossed = true
              root.wasHardToss = true
              root.velX = 0
              root.velY = -140.0
              root.spinVel = 0
              root.theme.playSound("windowshade-down", "0.32")
            }
          } else if (root.flightMode !== "") {
            var el = root.activityElapsed
            if (root.flightMode === "jetpack") {
              if (el < 0.45) {
                // Sputtering ignition shake!
                root.flightTilt = Math.sin(el * 38.0) * 0.07
              } else if (el < 2.55) {
                // Wild wobbly jetpack flight!
                if ((root.flightStepFlags & 1) === 0) {
                  root.flightStepFlags |= 1
                  root.theme.playSound("windowshade-up", "0.24")
                }
                var jvx = root.flightDir * (250.0 + Math.sin(el * 6.5) * 95.0)
                var jvy = (root.flightCruiseY - root.maxY) * 2.8 + Math.sin(el * 9.0) * 145.0
                root.maxX += jvx * dt
                root.maxY = Math.max(root.groundY + 18, Math.min(root.maxAllowedY - 12, root.maxY + jvy * dt))
                if (root.maxX <= root.minX + 10) {
                  root.maxX = root.minX + 10
                  root.flightDir = 1
                  root.facing = 1
                  root.theme.playSound("menu-click", "0.20")
                } else if (root.maxX >= root.maxAllowedX - 10) {
                  root.maxX = root.maxAllowedX - 10
                  root.flightDir = -1
                  root.facing = -1
                  root.theme.playSound("menu-click", "0.20")
                }
                root.flightTilt = Math.max(-0.42, Math.min(0.42, jvx * 0.0012))
              } else if (el < 3.10) {
                // Out of fuel sputter & cartoon Wile E. Coyote hang-time!
                if ((root.flightStepFlags & 2) === 0) {
                  root.flightStepFlags |= 2
                  root.theme.playSound("menu-click", "0.24")
                }
                root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, root.maxX + root.flightDir * 40.0 * dt))
                root.maxY = Math.max(root.groundY + 10, root.maxY + Math.sin(el * 30.0) * 1.1)
                root.flightTilt = Math.sin(el * 24.0) * 0.14
              } else {
                // CRASH LANDING!! Hand off to hard tumble & gravity!
                root.flightMode = ""
                root.flightTilt = 0
                root.airborne = true
                root.tossed = true
                root.wasHardToss = true
                root.velX = root.flightDir * 240.0
                root.velY = -160.0
                root.spinVel = root.flightDir * 10.0
                root.theme.playSound("windowshade-down", "0.24")
              }
            } else if (root.flightMode === "helicopter") {
              if (el < 0.65) {
                var ramp = 6.0 + (el / 0.65) * 32.0
                root.rotorAngle += ramp * dt
                root.flightTilt = Math.sin(el * 24.0) * 0.04
              } else if (el < 3.65) {
                root.rotorAngle += 38.0 * dt
                root.maxY = Math.min(root.maxAllowedY - 20, root.maxY + (root.flightCruiseY - root.maxY) * 2.2 * dt + Math.sin(el * 5.0) * 30.0 * dt)
                root.maxX += root.flightDir * 175.0 * dt
                if (root.maxX <= root.minX + 12) {
                  root.maxX = root.minX + 12; root.flightDir = 1; root.facing = 1
                } else if (root.maxX >= root.maxAllowedX - 12) {
                  root.maxX = root.maxAllowedX - 12; root.flightDir = -1; root.facing = -1
                }
                root.flightTilt = root.flightDir * 0.14 + Math.sin(el * 4.5) * 0.04
              } else if (el < 5.3) {
                root.rotorAngle += Math.max(8.0, (5.3 - el) * 19.0) * dt
                var hPrevY = root.maxY
                root.maxY -= 155.0 * dt
                root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, root.maxX + root.flightDir * 45.0 * dt))
                root.flightTilt *= 0.90
                var hHit = root.crossedSurfaceAt(root.maxX, hPrevY, root.maxY)
                if (hHit !== null) {
                  root.maxY = hHit.y
                  root.currentRoofId = hHit.id
                  root.landingSquash = 0.55
                  root.flightMode = ""
                  root.flightTilt = 0
                  root.targetX = root.maxX
                  root.theme.playSound("menu-click", "0.22")
                  root.setActivity(hHit.kind === "window" ? "sit" : "celebrate", 2.5)
                }
              } else {
                root.flightMode = ""
                root.flightTilt = 0
                root.airborne = true
                root.velY = -40.0
                root.setActivity("idle", 2.0)
              }
            } else if (root.flightMode === "rocket") {
              if (el < 0.75) {
                // Sizzling fuse panic!
                root.flightTilt = -root.flightDir * 0.08 + Math.sin(el * 42.0) * 0.04
              } else if (el < 2.45) {
                // SUPERSONIC RICOCHET ZOOM!!
                if ((root.flightStepFlags & 1) === 0) {
                  root.flightStepFlags |= 1
                  root.theme.playSound("windowshade-up", "0.28")
                }
                root.maxX += root.flightDir * 820.0 * dt
                root.maxY = Math.max(root.groundY + 40, Math.min(root.maxAllowedY - 20, root.maxY + (185.0 + Math.sin(el * 11.0) * 260.0) * dt))
                if (root.maxX <= root.minX + 6) {
                  root.maxX = root.minX + 6; root.flightDir = 1; root.facing = 1
                  root.theme.playSound("menu-click", "0.26")
                } else if (root.maxX >= root.maxAllowedX - 6) {
                  root.maxX = root.maxAllowedX - 6; root.flightDir = -1; root.facing = -1
                  root.theme.playSound("menu-click", "0.26")
                }
                root.flightTilt = root.flightDir * 0.36
              } else {
                // Flameout launch into a wild tumble arc!
                root.flightMode = ""
                root.flightTilt = 0
                root.airborne = true
                root.tossed = true
                root.wasHardToss = true
                root.velX = root.flightDir * 410.0
                root.velY = 320.0
                root.spinVel = root.flightDir * 11.5
                root.theme.playSound("windowshade-down", "0.24")
              }
            } else if (root.flightMode === "balloons") {
              if (el < 3.15) {
                root.balloonCount = 3
                var bTargetY = Math.min(root.maxAllowedY - 24, root.flightCruiseY + 35)
                if (root.maxY < bTargetY) root.maxY = Math.min(bTargetY, root.maxY + 95.0 * dt)
                root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, root.maxX + (root.flightDir * 44.0 + Math.sin(el * 2.4) * 26.0) * dt))
                root.flightTilt = Math.sin(el * 3.0) * 0.08
              } else if (el < 3.80) {
                if ((root.flightStepFlags & 1) === 0) {
                  root.flightStepFlags |= 1
                  root.balloonCount = 2
                  root.balloonPopFlash = 1.0
                  root.maxY = Math.max(root.groundY, root.maxY - 8)
                  root.theme.playSound("menu-click", "0.28")
                }
                root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, root.maxX + root.flightDir * 24.0 * dt))
                root.flightTilt = Math.sin(el * 8.0) * 0.10
              } else if (el < 4.40) {
                if ((root.flightStepFlags & 2) === 0) {
                  root.flightStepFlags |= 2
                  root.balloonCount = 1
                  root.balloonPopFlash = 1.0
                  root.theme.playSound("menu-click", "0.28")
                }
                root.maxY = Math.max(root.groundY, root.maxY - 45.0 * dt)
                root.flightTilt = Math.sin(el * 12.0) * 0.13
              } else {
                root.balloonCount = 0
                root.balloonPopFlash = 1.0
                root.flightMode = ""
                root.flightTilt = 0
                root.airborne = true
                root.tossed = false
                root.velX = root.flightDir * 45.0
                root.velY = -30.0
                root.theme.playSound("menu-click", "0.30")
                root.setActivity("idle", 2.4)
              }
            }
          } else {
            var surf = root.surfaceInfoAt(root.maxX, root.maxY, false)
            var floorHere = surf.y

            if (root.airborne) {
              var prevY = root.maxY

              // Deploy queued float-down contraption right at the apex of a jump!
              if (root.pendingDescentMode !== "" && root.velY <= 40) {
                root.startDescent(root.pendingDescentMode)
              }

              // Soft midair rescue: gently dropped from high up -> occasionally pop an umbrella/parachute!
              if (root.descentMode === "" && root.pendingDescentMode === "" && !root.tossed && !root.coyoteFalling && root.velY < -140) {
                if (root.maxY - root.surfaceYAt(root.maxX) > 145 && (root.gagStepFlags & 8) === 0) {
                  root.gagStepFlags |= 8
                  if (Math.random() < 0.55) {
                    root.startDescent(root.pickNextDescentMode())
                  }
                }
              }

              if (root.descentMode !== "") {
                var dm = root.descentMode
                var termV = (dm === "parachute") ? -72.0 : (dm === "umbrella" ? -86.0 : (dm === "glider" ? -96.0 : -118.0))
                root.velY = Math.max(termV, root.velY - 360.0 * dt)
                root.maxY += root.velY * dt
                if (dm === "umbrella" || dm === "parachute") {
                  var swayV = Math.sin(maxCanvas.tick * (dm === "parachute" ? 2.4 : 3.0)) * (dm === "parachute" ? 64.0 : 52.0)
                  root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, root.maxX + (root.velX * 0.35 + swayV) * dt))
                } else {
                  var glideSpeed = (dm === "glider" ? 155.0 : 128.0)
                  root.maxX += root.facing * glideSpeed * dt
                  if (root.maxX <= root.minX + 8) {
                    root.maxX = root.minX + 8; root.facing = 1
                  } else if (root.maxX >= root.maxAllowedX - 8) {
                    root.maxX = root.maxAllowedX - 8; root.facing = -1
                  }
                }
                root.targetX = root.maxX
              } else {
                root.velY -= 1280.0 * dt
                root.maxY += root.velY * dt
              }

              // Horizontal flight + screen-edge elastic bounce!
              if (root.descentMode === "" && Math.abs(root.velX) > 0.5) {
                root.maxX += root.velX * dt
                root.velX *= 0.994
                if (root.maxX < root.minX) {
                  root.maxX = root.minX
                  root.velX = Math.abs(root.velX) * 0.62
                  root.facing = 1
                  root.spinVel = -root.spinVel * 0.7 + (root.velY > 0 ? 2.5 : -2.5)
                  root.wasHardToss = true
                  root.theme.playSound("menu-click", "0.26")
                } else if (root.maxX > root.maxAllowedX) {
                  root.maxX = root.maxAllowedX
                  root.velX = -Math.abs(root.velX) * 0.62
                  root.facing = -1
                  root.spinVel = -root.spinVel * 0.7 + (root.velY > 0 ? -2.5 : 2.5)
                  root.wasHardToss = true
                  root.theme.playSound("menu-click", "0.26")
                }
              }

              // Ceiling bounce just beneath the top Mac menu bar
              if (root.maxY > root.maxAllowedY) {
                root.maxY = root.maxAllowedY
                root.velY = -Math.abs(root.velY) * 0.45
                root.velX *= 0.85
                root.wasHardToss = true
                root.theme.playSound("menu-click", "0.22")
              }

              // Tumble spin in mid-air
              if (Math.abs(root.spinVel) > 0.05) {
                root.spinAngle += root.spinVel * dt
                root.spinVel *= 0.99
              }

              // Catch any standable surface (floor, dock, or floating window roof) while falling!
              if (root.velY <= 0) {
                var hit = root.crossedSurfaceAt(root.maxX, prevY, root.maxY)
                if (hit !== null) {
                  var impact = -root.velY
                  if (root.tossed && impact > 340) {
                    // Elastic bounce! Decays strictly >50% per bounce so it settles cleanly.
                    root.maxY = hit.y
                    root.velY = impact * 0.46
                    root.velX *= 0.72
                    root.spinVel *= 0.55
                    root.landingSquash = Math.min(1.25, impact / 620.0)
                    root.theme.playSound("menu-click", "0.24")
                  } else {
                    var wasDescending = (root.descentMode !== "")
                    root.maxY = hit.y
                    root.velY = 0
                    root.airborne = false
                    root.currentRoofId = hit.id
                    root.descentMode = ""
                    root.pendingDescentMode = ""
                    root.gagStepFlags &= ~8
                    root.landingSquash = wasDescending ? 0.25 : Math.min(1.15, Math.max(0.55, impact / 550.0))
                    root.spinVel = 0
                    root.spinAngle = 0
                    if (wasDescending) {
                      root.velX = 0
                      root.targetX = root.maxX
                      root.theme.playSound("menu-click", "0.18")
                      root.setActivity(hit.kind === "window" ? "sit" : "idle", 3.0)
                    } else if (root.tossed) {
                      var hard = root.wasHardToss
                      root.tossed = false
                      root.wasHardToss = false
                      root.coyoteFalling = false
                      root.targetX = root.maxX
                      if (hard) {
                        root.crashDust = 1.0
                        root.setActivity("dizzy", 2.6)
                        root.theme.playSound("sosumi", "0.20")
                      } else if (hit.kind === "window") {
                        root.setActivity("sit", 5.5 + Math.random() * 4.0)
                      } else {
                        root.setActivity("idle", 2.2)
                      }
                    }
                  }
                }
              }
            } else {
              // Grounded horizontal skid friction after a throw
              if (Math.abs(root.velX) > 1.0) {
                root.maxX += root.velX * dt
                root.velX *= 0.84
                if (root.maxX < root.minX) {
                  root.maxX = root.minX
                  root.velX = Math.abs(root.velX) * 0.4
                } else if (root.maxX > root.maxAllowedX) {
                  root.maxX = root.maxAllowedX
                  root.velX = -Math.abs(root.velX) * 0.4
                }
                if (Math.abs(root.velX) < 18) {
                  root.velX = 0
                  root.targetX = root.maxX
                }
                surf = root.surfaceInfoAt(root.maxX, root.maxY, false)
                floorHere = surf.y
              }

              root.currentRoofId = surf.id
              if (Math.abs(root.maxY - floorHere) > 4) {
                if (floorHere > root.maxY) root.launchJumpToHeight(floorHere)
                else { root.velY = (Math.abs(root.velX) > 20) ? 40.0 : 120.0; root.airborne = true }
              }
            }
          }

          // Dock trampoline bounce trigger!
          if (root.activity === "trampoline" && !root.airborne && !root.draggingMax && !root.balloonOpen) {
            if (root.activityElapsed > 0.55 && root.trampolineBounces < 2) {
              root.trampolineBounces += 1
              root.velY = 340.0
              root.airborne = true
              root.theme.playSound("menu-click", "0.22")
            }
          }

          // Interactive one-shot gag sound & physics beats!
          if (!root.draggingMax && !root.balloonOpen) {
            var gEl = root.activityElapsed
            if (root.activity === "sneeze" && gEl >= 1.55 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              root.crashDust = 0.85
              root.velX = -root.facing * 240.0
              root.velY = 135.0
              root.airborne = true
              root.theme.playSound("sosumi", "0.28")
            } else if (root.activity === "dvd" && gEl >= 4.15 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              if (!root.airborne) { root.velY = 290.0; root.airborne = true }
              root.theme.playSound("sosumi", "0.26")
            } else if (root.activity === "clippy" && gEl >= 2.35 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              root.theme.playSound("menu-click", "0.30")
            } else if (root.activity === "bsod" && gEl >= 2.15 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              root.theme.playSound("menu-click", "0.26")
            } else if (root.activity === "beachball" && gEl >= 2.85 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              root.landingSquash = 0.45
              root.theme.playSound("menu-click", "0.28")
            } else if (root.activity === "fishing" && gEl >= 3.95 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              root.theme.playSound("menu-click", "0.26")
            } else if (root.activity === "juggle" && gEl >= 4.20 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              root.landingSquash = 0.42
              root.theme.playSound("menu-click", "0.26")
            } else if (root.activity === "airplane" && gEl >= 0.95 && (root.gagStepFlags & 1) === 0) {
              root.gagStepFlags |= 1
              root.theme.playSound("windowshade-up", "0.18")
            } else if (root.activity === "ufo") {
              if (gEl >= 1.15 && (root.gagStepFlags & 1) === 0) {
                root.gagStepFlags |= 1
                root.theme.playSound("windowshade-up", "0.20")
              } else if (gEl >= 4.25 && (root.gagStepFlags & 2) === 0) {
                root.gagStepFlags |= 2
                root.landingSquash = 0.65
                root.theme.playSound("menu-click", "0.26")
              }
            }
          }

          // Autonomous behavior & multi-platform walking loop
          if (!root.balloonOpen && !root.thinking && !root.draggingMax && !maxMenu.open && !root.tossed && root.flightMode === "" && root.activity !== "coyote" && Math.abs(root.velX) < 1.0) {
            if (maxCanvas.hovered && root.activity === "walk" && !root.airborne) {
              // Pause politely when cursor hovers over him on solid ground
            } else {
              root.activityTimeLeft -= dt
              if (root.activity === "walk") {
                if (!root.airborne && root.activityTimeLeft <= 0) {
                  root.targetRoofId = ""
                  root.desiredSurfaceY = root.groundY
                  root.pickNextActivity()
                } else {
                  var dx = root.targetX - root.maxX
                  var baseSpeed = root.airborne ? 105.0 : 68.0
                  var step = baseSpeed * dt

                  // If aiming for a higher window roof and horizontally close enough -> SUPER JUMP!!
                  if (!root.airborne && root.targetRoofId !== "" && root.desiredSurfaceY > root.maxY + 18) {
                    if (Math.abs(dx) < 110) {
                      if (root.jumpAttempts >= 2) {
                        root.targetRoofId = ""
                        root.desiredSurfaceY = root.groundY
                      } else {
                        root.jumpAttempts += 1
                        root.facing = dx >= 0 ? 1 : -1
                        root.launchJumpToHeight(root.desiredSurfaceY)
                      }
                    }
                  }

                  // Normal dock/step edge detection
                  if (!root.airborne && Math.abs(dx) > step) {
                    var dir = dx > 0 ? 1 : -1
                    var curSurf = root.surfaceYAt(root.maxX)
                    var aheadInfo = root.surfaceInfoAt(root.maxX + dir * 14, root.maxY + 70, false)
                    if (aheadInfo.y > curSurf + 6 && aheadInfo.y <= curSurf + 85) {
                      root.facing = dir
                      root.launchJumpToHeight(aheadInfo.y)
                    } else {
                      var dropInfo = root.surfaceInfoAt(root.maxX + dir * 14, root.maxY, false)
                      if (dropInfo.y < curSurf - 6 && root.targetRoofId !== root.currentRoofId) {
                        root.facing = dir
                        if (curSurf - dropInfo.y > 105 && Math.random() < 0.68) {
                          root.startDescent(root.pickNextDescentMode())
                        } else {
                          root.velY = 175.0
                          root.airborne = true
                        }
                      }
                    }
                  }

                  if (Math.abs(dx) <= step && !root.airborne) {
                    root.maxX = root.targetX
                    root.targetRoofId = ""
                    // Arrived! Pick a contextual reaction!
                    if (root.maxX > root.screenW - 245 && root.maxY < 25) {
                      if (root.trashCount > 0) root.setActivity("sniff_trash", 4.0)
                      else root.setActivity("curious", 3.2)
                    } else if (root.onWindowRoof) {
                      root.setActivity("sit", 5.5 + Math.random() * 4.0)
                    } else if (root.onDock && Math.random() < 0.45) {
                      root.setActivity("trampoline", 3.6)
                    } else {
                      root.pickNextActivity()
                    }
                  } else {
                    if (Math.abs(dx) > 2) {
                      root.facing = dx > 0 ? 1 : -1
                      var moveStep = Math.min(Math.abs(dx), step)
                      root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, root.maxX + root.facing * moveStep))
                    }
                    if (!root.airborne) root.walkPhase += dt * 11.5
                  }
                }
              } else {
                // Smooth backward moonwalk glide (stays strictly on the current surface!)
                if (root.activity === "moonwalk" && !root.airborne && root.wanderEnabled) {
                  var mwDir = -root.facing
                  var nextMwX = root.maxX + mwDir * 34.0 * dt
                  var probeX = root.maxX + mwDir * 14.0
                  var sameSurf = Math.abs(root.surfaceYAt(probeX) - root.maxY) < 4
                  if (sameSurf && nextMwX >= root.minX + 8 && nextMwX <= root.maxAllowedX - 8) {
                    root.maxX = nextMwX
                    root.targetX = nextMwX
                  } else {
                    root.facing = -root.facing
                  }
                }
                if (root.activityTimeLeft <= 0 && !root.airborne) {
                  root.pickNextActivity()
                }
              }
            }
          }

          // Natural blinking
          maxCanvas.blinkTimer += dt
          if (maxCanvas.blinkTimer > 3.4) {
            maxCanvas.blinking = true
            if (maxCanvas.blinkTimer > 3.54) {
              maxCanvas.blinking = false
              maxCanvas.blinkTimer = 0
              var dirs = [[-1.8, 0], [1.8, 0], [0, -1.2], [0, 0], [1.4, -0.8], [-1.4, 0.5]]
              var d = dirs[Math.floor(Math.random() * dirs.length)]
              maxCanvas.targetLookX = d[0]
              maxCanvas.targetLookY = d[1]
            }
          }

          // Smooth eye gaze interpolation (tracks live mouse pointer when nearby!)
          var gx = maxCanvas.targetLookX
          var gy = maxCanvas.targetLookY
          if (root.thinking) { gx = Math.sin(maxCanvas.tick * 7.5) * 2.6; gy = -0.8 }
          else if (root.balloonOpen) { gx = 0.4; gy = -1.5 }
          else if (root.activity === "toaster") {
            var tp = (root.activityElapsed % 2.1) / 2.1
            gx = 2.6 - tp * 5.2
            gy = -1.4 + tp * 2.8
          } else if (root.activity === "coyote") {
            if (root.activityElapsed >= 0.42) { gx = 0; gy = 3.2 }
            else { gx = 0; gy = 0 }
          } else if (root.activity === "juggle" || root.activity === "umbrella") {
            gx = Math.sin(maxCanvas.tick * 4.5) * 2.0; gy = -2.2
          } else if (root.activity === "clippy") {
            gx = 2.6; gy = -0.3
          } else if (root.activity === "fishing") {
            gx = 2.4; gy = 1.8
          } else if (root.activity === "airplane") {
            var ap = Math.max(0, Math.min(1, (root.activityElapsed - 0.95) / 2.8))
            gx = -1.5 + ap * 4.2; gy = -1.6 + Math.sin(ap * Math.PI) * -0.8
          } else if (root.activity === "sit" || root.activity === "trampoline") {
            gx = 0; gy = 2.2 // peeking straight down at window/dock!
          } else if (root.activity === "walk") {
            gx = root.facing * 2.2; gy = 0.2
          } else if (root.activity === "floppy") {
            gx = 1.4; gy = 2.0
          } else if (root.activity === "curious" || root.activity === "sniff_trash") {
            gx = 2.4; gy = 0.5
          } else if (root.cursorNear) {
            var mx = root.maxX + 48
            var my = root.screenH - root.maxY - 56
            gx = Math.max(-2.6, Math.min(2.6, (root.cursorX - mx) / 48.0))
            gy = Math.max(-1.8, Math.min(2.0, (root.cursorY - my) / 48.0))
          }
          var gazeLerp = Math.min(1.0, 0.24 * frameScale)
          maxCanvas.lookX += (gx - maxCanvas.lookX) * gazeLerp
          maxCanvas.lookY += (gy - maxCanvas.lookY) * gazeLerp

          var isStaticCalm = !root.thinking
            && !root.draggingMax
            && !root.airborne
            && root.flightMode === ""
            && root.landingSquash <= 0
            && root.crashDust <= 0
            && root.balloonPopFlash <= 0
            && !(root.audioPlaying && root.activity !== "nap" && root.activity !== "dysentery")
            && (root.activity === "idle" || root.activity === "sit" || root.activity === "sunglasses"
                || root.activity === "bsod" || root.activity === "dysentery" || root.activity === "sadmac")
          var paintKey = root.activity + "|" + root.facing + "|" + (maxCanvas.blinking ? 1 : 0)
            + "|" + (root.balloonOpen ? 1 : 0) + "|" + (maxCanvas.hovered ? 1 : 0)
            + "|" + (root.theme.dark ? 1 : 0) + "|" + maxClient.liveToolKind
            + "|" + Math.round(root.maxX) + "," + Math.round(root.maxY)
            + "|" + Math.round(maxCanvas.lookX * 16) + "," + Math.round(maxCanvas.lookY * 16)
          if (!isStaticCalm || paintKey !== maxCanvas._lastPaintKey) {
            maxCanvas._lastPaintKey = paintKey
            maxCanvas.requestPaint()
          }
        }
      }

      onPaint: {
        var c = getContext("2d")
        c.reset()
        c.translate(44, 56)

        function rr(x, y, w, h, r) {
          c.beginPath()
          c.moveTo(x + r, y)
          c.lineTo(x + w - r, y)
          c.quadraticCurveTo(x + w, y, x + w, y + r)
          c.lineTo(x + w, y + h - r)
          c.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
          c.lineTo(x + r, y + h)
          c.quadraticCurveTo(x, y + h, x, y + h - r)
          c.lineTo(x, y + r)
          c.quadraticCurveTo(x, y, x + r, y)
          c.closePath()
        }

        var t = tick
        var act = root.activity
        var walking   = (act === "walk") && !hovered && !root.balloonOpen && !root.thinking && !root.draggingMax && !root.airborne
        var sitting   = (act === "sit") && !root.thinking && !root.draggingMax && !root.airborne
        var jamming   = root.audioPlaying && !root.thinking && !root.draggingMax && (act !== "nap") && (act !== "dysentery")
        var dancing   = (act === "dance" || act === "celebrate") && !root.thinking && !root.draggingMax
        var moonwalking = (act === "moonwalk") && !root.thinking && !root.draggingMax && !root.airborne
        var discoing    = (act === "disco") && !root.thinking && !root.draggingMax && !root.airborne
        var breakdancing = (act === "breakdance") && !root.thinking && !root.draggingMax && !root.airborne
        var roboting    = (act === "robot") && !root.thinking && !root.draggingMax && !root.airborne
        var sleeping  = (act === "nap") && !root.thinking && !root.balloonOpen && !root.draggingMax
        var hopping   = (act === "hop" || act === "celebrate") && !root.draggingMax
        var dUmbrella  = (root.descentMode === "umbrella") && root.airborne && !root.draggingMax
        var dParachute = (root.descentMode === "parachute") && root.airborne && !root.draggingMax
        var dGlider    = (root.descentMode === "glider") && root.airborne && !root.draggingMax
        var dCape      = (root.descentMode === "cape") && root.airborne && !root.draggingMax
        var descending = dUmbrella || dParachute || dGlider || dCape
        var shades    = (act === "sunglasses" || moonwalking || dCape) && !root.thinking && !root.draggingMax
        var floppying = (act === "floppy") && !root.thinking && !root.draggingMax
        var knocking  = (act === "knock") && !root.thinking && !root.draggingMax
        var curious   = (act === "curious") && !root.thinking && !root.draggingMax
        var sniffing  = (act === "sniff_trash") && !root.thinking && !root.draggingMax
        var petted    = (act === "petted") && !root.thinking && !root.draggingMax
        var bombing   = (act === "bomb") && !root.thinking && !root.draggingMax
        var ponging   = (act === "pong") && !root.thinking && !root.draggingMax
        var toasting  = (act === "toaster") && !root.thinking && !root.draggingMax
        var dogcowing = (act === "dogcow") && !root.thinking && !root.draggingMax
        var fishing   = (act === "fish") && !root.thinking && !root.draggingMax
        var arcading  = (act === "arcade") && !root.thinking && !root.draggingMax
        var matrixing = (act === "matrix") && !root.thinking && !root.draggingMax
        var sadmacing = (act === "sadmac") && !root.thinking && !root.draggingMax
        var watching  = (act === "watch") && !root.thinking && !root.draggingMax
        var painting  = (act === "macpaint") && !root.thinking && !root.draggingMax
        var coffeeing = (act === "coffee") && !root.thinking && !root.draggingMax
        var dizzy     = (act === "dizzy") && !root.thinking && !root.draggingMax && !root.airborne
        var dysenterying = (act === "dysentery") && !root.thinking && !root.draggingMax
        var coyoting = (act === "coyote") && !root.draggingMax && !root.airborne
        var coyotePlummet = root.coyoteFalling && root.airborne && !root.draggingMax
        var clippying    = (act === "clippy") && !root.thinking && !root.draggingMax
        var bsoding      = (act === "bsod") && !root.thinking && !root.draggingMax
        var dvding       = (act === "dvd") && !root.thinking && !root.draggingMax
        var beachballing = (act === "beachball") && !root.thinking && !root.draggingMax
        var dialuping    = (act === "dialup") && !root.thinking && !root.draggingMax
        var wagoning     = (act === "wagon") && !root.thinking && !root.draggingMax
        var fishingPole  = (act === "fishing") && !root.thinking && !root.draggingMax
        var juggling     = (act === "juggle") && !root.thinking && !root.draggingMax
        var sneezing     = (act === "sneeze") && !root.thinking && !root.draggingMax
        var airplaning   = (act === "airplane") && !root.thinking && !root.draggingMax
        var umbrellaing  = (act === "umbrella") && !root.thinking && !root.draggingMax
        var ufoing       = (act === "ufo") && !root.thinking && !root.draggingMax
        var thinkingExec = root.thinking && !root.draggingMax && (maxClient.liveToolKind === "execute")
        var thinkingRead = root.thinking && !root.draggingMax && (maxClient.liveToolKind === "read" || maxClient.liveToolKind === "search")
        var thinkingEdit = root.thinking && !root.draggingMax && (maxClient.liveToolKind === "edit" || maxClient.liveToolKind === "delete" || maxClient.liveToolKind === "move")
        var thinkingPlan = root.thinking && !root.draggingMax && !thinkingExec && !thinkingRead && !thinkingEdit && !!(maxClient.activeThread && maxClient.activeThread.plan_mode)
        var jetpacking = (root.flightMode === "jetpack") && !root.draggingMax
        var coptering  = (root.flightMode === "helicopter") && !root.draggingMax
        var rocketing  = (root.flightMode === "rocket") && !root.draggingMax
        var ballooning = (root.flightMode === "balloons") && !root.draggingMax
        var dark      = root.theme.dark

        // Expressive body bob, squash-and-stretch, and tilt!
        var bob = 0
        var tilt = 0
        var scaleX = 1.0 + root.landingSquash * 0.09
        var scaleY = 1.0 - root.landingSquash * 0.09

        if (root.draggingMax) {
          bob = -2 + Math.sin(t * 14) * 1.0
          tilt = root.dragTilt + Math.sin(t * 10) * 0.04
        } else if (root.flightMode !== "") {
          bob = Math.sin(t * (rocketing ? 24 : 10)) * (rocketing ? 1.8 : 2.0)
          tilt = root.flightTilt
          if (rocketing && root.activityElapsed >= 0.75) { scaleX = 1.07; scaleY = 0.94 }
        } else if (coyoting) {
          var cyEl = root.activityElapsed
          if (cyEl < 0.42) {
            bob = Math.sin(t * 2.5) * 0.8
            tilt = 0
          } else if (cyEl < 0.85) {
            bob = 1.0
            tilt = root.facing * 0.11
          } else {
            bob = Math.sin(t * 52) * 1.6
            tilt = Math.sin(t * 44) * 0.09
          }
        } else if (coyotePlummet) {
          bob = -2
          tilt = Math.sin(t * 26) * 0.06
          scaleX = 0.82; scaleY = 1.24
        } else if (descending) {
          bob = Math.sin(t * 4.0) * 1.5
          if (dParachute) tilt = Math.sin(t * 2.4) * 0.19
          else if (dUmbrella) tilt = Math.sin(t * 3.0) * 0.14
          else if (dGlider) tilt = root.facing * 0.18 + Math.sin(t * 4.0) * 0.04
          else if (dCape) tilt = root.facing * 0.24
        } else if (root.airborne) {
          bob = -2
          tilt = root.tossed
            ? Math.max(-0.32, Math.min(0.32, root.velX * 0.00035))
            : (root.velY > 0 ? -0.09 : 0.07) * root.facing
          scaleX = 0.95; scaleY = 1.06
        } else if (dizzy) {
          bob = Math.sin(t * 10) * 1.2
          tilt = Math.sin(t * 8.5) * 0.12
        } else if (dysenterying) {
          bob = 2.0
          tilt = 0.14
        } else if (Math.abs(root.velX) > 25) {
          // Leaning back slightly while skidding to a halt!
          tilt = -Math.max(-0.22, Math.min(0.22, root.velX * 0.00045))
        } else if (ufoing) {
          var uEl = root.activityElapsed
          if (uEl >= 1.0 && uEl < 4.0) {
            var liftIn = Math.min(1.0, (uEl - 1.0) / 0.8)
            bob = -28.0 * liftIn + Math.sin(t * 5.0) * 2.5
            tilt = Math.sin(t * 4.0) * 0.12
          } else if (uEl >= 4.0 && uEl < 4.28) {
            var dropP = (uEl - 4.0) / 0.28
            bob = -28.0 * (1.0 - dropP * dropP)
            tilt = 0
          }
        } else if (sneezing) {
          var snEl = root.activityElapsed
          if (snEl < 1.55) {
            var wu = snEl / 1.55
            bob = -wu * 3.5 + Math.sin(t * 24) * (wu * 0.8)
            tilt = -root.facing * (0.06 + wu * 0.18)
          } else if (snEl < 2.2) {
            bob = -2.0
            tilt = root.facing * 0.14
          }
        } else if (bsoding) {
          var bsEl = root.activityElapsed
          if (bsEl < 2.1) {
            tilt = Math.sin(t * 20) * 0.04
          } else if (bsEl < 2.75) {
            tilt = Math.sin(t * 46) * 0.16
          }
        } else if (beachballing && root.activityElapsed >= 2.8 && root.activityElapsed < 3.2) {
          tilt = 0.15
          bob = 1.5
        } else if (dialuping) {
          bob = Math.sin(t * 58) * 1.1
          tilt = Math.sin(t * 48) * 0.05
        } else if (clippying && root.activityElapsed >= 2.2 && root.activityElapsed < 2.6) {
          tilt = 0.18
          bob = -2.5
        } else if (fishingPole) {
          bob = 2.0
          tilt = 0.07
        } else if (juggling) {
          bob = -Math.abs(Math.sin(t * 8.0)) * 2.5
          tilt = Math.sin(t * 4.0) * 0.05
        } else if (bombing && root.activityElapsed > 1.7 && root.activityElapsed < 2.3) {
          // Rapid head-shake clearing the Classic Mac Bomb fakeout!
          tilt = Math.sin(t * 42) * 0.14
        } else if (sadmacing && root.activityElapsed > 1.75 && root.activityElapsed < 2.2) {
          tilt = Math.sin(t * 34) * 0.11
        } else if (petted) {
          bob = -2.5 + Math.sin(t * 15) * 1.5
          tilt = Math.sin(t * 12) * 0.07
        } else if (breakdancing) {
          // Flip upside-down onto his lid and headspin!
          var bdEl = root.activityElapsed
          if (bdEl < 0.35) {
            bob = -Math.sin((bdEl / 0.35) * Math.PI) * 18.0
          } else if (bdEl < 3.65) {
            bob = -1.5 + Math.sin(t * 22) * 1.2
            var spinCos = Math.cos((bdEl - 0.35) * 12.5)
            scaleX = (spinCos >= 0 ? 1 : -1) * Math.max(0.24, Math.abs(spinCos))
          } else {
            var popP = Math.min(1.0, (bdEl - 3.65) / 0.35)
            bob = -Math.sin(popP * Math.PI) * 18.0
          }
        } else if (discoing) {
          // Groovy Saturday Night Fever sway & bounce!
          bob = -Math.abs(Math.sin(t * 9.5)) * 5.5
          tilt = Math.sin(t * 4.75) * 0.14
        } else if (moonwalking) {
          // Smooth forward lean while gliding backward!
          bob = -Math.abs(Math.sin(t * 8.5)) * 1.8
          tilt = root.facing * 0.09
        } else if (roboting) {
          // Quantized, snappy 8-bit robot poses!
          var rStep = Math.floor(t * 3.6) % 4
          var rTilts = [-0.13, 0.0, 0.13, 0.0]
          var rBobs  = [-3.5, 0.0, -3.5, -1.5]
          tilt = rTilts[rStep]
          bob = rBobs[rStep]
        } else if (hopping) {
          bob = -Math.abs(Math.sin(t * 14.0)) * 7.5
          tilt = Math.sin(t * 14.0) * 0.05
        } else if (dancing) {
          bob = -Math.abs(Math.sin(t * 11.0)) * 5.0
          tilt = Math.sin(t * 5.5) * 0.09
        } else if (jamming) {
          // Rhythmic music head-bob!
          bob = -Math.abs(Math.sin(t * 7.8)) * 3.0
          tilt = Math.sin(t * 3.9) * 0.05
        } else if (walking) {
          bob = -Math.abs(Math.sin(root.walkPhase)) * 3.5
          tilt = Math.sin(root.walkPhase) * 0.065 * root.facing
        } else if (sitting) {
          bob = 2.5 // settled comfortably onto the window titlebar!
        } else if (root.thinking) {
          bob = -Math.abs(Math.sin(t * 9.0)) * 2.5
          tilt = Math.sin(t * 6.0) * 0.045
        } else if (hovered && !sleeping) {
          bob = -2.0 + Math.sin(t * 5.0) * 1.0
          tilt = 0.025
        } else if (!sleeping) {
          bob = Math.sin(t * 2.2) * 0.8
        }

        // Ground shadow oval (fades smoothly with altitude above the surface below)
        var belowSurfY = root.surfaceYAt(root.maxX)
        var heightAbove = Math.max(0, root.maxY - belowSurfY)
        var shAlpha = Math.max(0, 0.42 * (1.0 - heightAbove / 110.0))
        if (shAlpha > 0.02) {
          var shScale = Math.max(0.45, 1.0 + bob * 0.03 - heightAbove * 0.003)
          c.fillStyle = "rgba(0, 0, 0, " + shAlpha.toFixed(2) + ")"
          c.beginPath()
          c.ellipse(47 - 27 * shScale, 99, 54 * shScale, 9 * shScale)
          c.fill()
        }

        // Cartoon impact dust puffs on a crash landing!
        if (root.crashDust > 0.02) {
          var cd = 1.0 - root.crashDust
          c.fillStyle = "rgba(235, 232, 222, " + (root.crashDust * 0.85).toFixed(2) + ")"
          c.strokeStyle = "rgba(80, 76, 68, " + (root.crashDust * 0.45).toFixed(2) + ")"
          c.lineWidth = 1.1
          for (var di2 = 0; di2 < 6; di2++) {
            var side = (di2 % 2 === 0) ? -1 : 1
            var rank = Math.floor(di2 / 2)
            var px = 48 + side * (16 + cd * (26 + rank * 12))
            var py = 97 - cd * (10 + rank * 8) - Math.sin(cd * Math.PI) * 6
            var pr = (6 + rank * 2.5) * (0.6 + cd * 0.7)
            c.beginPath(); c.arc(px, py, pr, 0, Math.PI * 2); c.fill(); c.stroke()
          }
        }

        c.save()
        if (root.airborne && Math.abs(root.spinAngle) > 0.01) {
          // Spin cleanly around Max's center of mass when tossed hard!
          c.translate(48, 58 + bob)
          c.rotate(root.spinAngle)
          c.scale(scaleX, scaleY)
          c.translate(-48, -58)
        } else if (root.draggingMax || ballooning || dUmbrella || dParachute) {
          // Swing from the classic Macintosh Plus top carry handle!
          c.translate(48, 24 + bob)
          c.rotate(tilt)
          c.scale(scaleX, scaleY)
          c.translate(-48, -24)
        } else if (root.flightMode !== "") {
          c.translate(48, 58 + bob)
          c.rotate(tilt)
          c.scale(scaleX, scaleY)
          c.translate(-48, -58)
        } else if (breakdancing && root.activityElapsed >= 0.35 && root.activityElapsed < 3.65) {
          // Upside-down headspin balanced on top of his Macintosh lid!
          c.translate(48, 60 + bob)
          c.scale(scaleX, -scaleY)
          c.translate(-48, -60)
        } else {
          c.translate(48, 96 + bob)
          c.scale(scaleX, scaleY)
          c.rotate(tilt)
          c.translate(-48, -96)
        }

        // -------------------------------------------------------------------
        // Back-mounted Flight Props (Jetpack cylinders, ACME Rocket, Super Cape!)
        // -------------------------------------------------------------------
        if (dCape) {
          // Fluttering crimson Super-Mac superhero cape billowing behind Max!
          var cdDir = root.facing
          var flap = Math.sin(t * 18) * 6.0
          var flap2 = Math.cos(t * 15) * 5.0
          c.fillStyle = "#e03a3e"; c.strokeStyle = "#181612"; c.lineWidth = 1.5
          c.beginPath()
          c.moveTo(48 - cdDir * 22, 30)
          c.quadraticCurveTo(48 - cdDir * 44, 18 + flap, 48 - cdDir * 56, 4 + flap2)
          c.lineTo(48 - cdDir * 48, 56 + flap)
          c.quadraticCurveTo(48 - cdDir * 32, 62, 48 - cdDir * 20, 74)
          c.closePath()
          c.fill(); c.stroke()
          // Gold collar clasp!
          c.fillStyle = "#ffdd33"
          c.beginPath(); c.arc(48 - cdDir * 22, 31, 3.2, 0, Math.PI * 2); c.fill(); c.stroke()
        }
        if (jetpacking) {
          var jEl = root.activityElapsed
          // Twin metallic silver jetpack canisters flanking Max's back
          var jxCoords = [7, 79]
          for (var ji = 0; ji < 2; ji++) {
            var jx = jxCoords[ji]
            c.fillStyle = "#b8bcc8"; c.strokeStyle = "#181612"; c.lineWidth = 1.4
            rr(jx, 38, 11, 36, 4); c.fill(); c.stroke()
            c.fillStyle = "#ffffff"; c.fillRect(jx + 2.5, 42, 2.2, 26)
            c.fillStyle = "#d93025"; c.fillRect(jx + 1, 50, 9, 5)
            // Thruster bell nozzle
            c.fillStyle = "#42444c"
            c.beginPath(); c.moveTo(jx + 2, 74); c.lineTo(jx + 9, 74); c.lineTo(jx + 11, 80); c.lineTo(jx, 80); c.closePath()
            c.fill(); c.stroke()

            if (jEl >= 0.45 && jEl < 2.55) {
              // Roaring flickering twin flames!
              var fLen = 18 + Math.sin(t * 48 + ji * 2) * 7
              c.fillStyle = "#ff4e14"
              c.beginPath(); c.moveTo(jx + 1, 80); c.lineTo(jx + 10, 80); c.lineTo(jx + 5.5, 80 + fLen); c.closePath(); c.fill()
              c.fillStyle = "#ffee33"
              c.beginPath(); c.moveTo(jx + 3, 80); c.lineTo(jx + 8, 80); c.lineTo(jx + 5.5, 80 + fLen * 0.62); c.closePath(); c.fill()
              // Drifting exhaust smoke puffs
              var sm = (t * 14 + ji * 0.5) % 1.0
              c.fillStyle = "rgba(210, 210, 216, " + ((1 - sm) * 0.65).toFixed(2) + ")"
              c.beginPath(); c.arc(jx + 5.5 - root.flightDir * sm * 14, 92 + sm * 24, 4 + sm * 6, 0, Math.PI * 2); c.fill()
            } else {
              // Sputtering ignition or out-of-fuel sad smoke coughs!
              var sp = (t * 8 + ji * 0.5) % 1.0
              c.fillStyle = (jEl < 0.45 && sp < 0.35) ? "#ff8822" : "rgba(120, 122, 130, " + ((1 - sp) * 0.75).toFixed(2) + ")"
              c.beginPath(); c.arc(jx + 5.5, 83 + sp * 18, 3.5 + sp * 5, 0, Math.PI * 2); c.fill()
            }
          }
        } else if (rocketing) {
          var rEl = root.activityElapsed
          var rd = root.flightDir
          // Oversized red-and-white striped ACME rocket strapped behind Max!
          c.save()
          if (rd < 0) {
            c.translate(96, 0)
            c.scale(-1, 1)
          }
          // Speed lines during supersonic zoom
          if (rEl >= 0.75) {
            c.strokeStyle = "rgba(255, 255, 255, 0.85)"; c.lineWidth = 1.6
            for (var sl = 0; sl < 3; sl++) {
              var syLine = 32 + sl * 24 + Math.sin(t * 20 + sl) * 3
              c.beginPath(); c.moveTo(-34 + ((t * 120 + sl * 15) % 18), syLine); c.lineTo(-10, syLine); c.stroke()
            }
          }
          // Rocket body poking out left & right behind Max
          c.fillStyle = "#e03a3e"; c.strokeStyle = "#181612"; c.lineWidth = 1.6
          rr(-6, 46, 98, 22, 4); c.fill(); c.stroke()
          // White racing stripes
          c.fillStyle = "#ffffff"
          c.fillRect(6, 47.5, 8, 19); c.fillRect(80, 47.5, 6, 19)
          // Pointed metallic nosecone sticking out front!
          c.fillStyle = "#d8dce6"
          c.beginPath(); c.moveTo(90, 46); c.lineTo(110, 57); c.lineTo(90, 68); c.closePath(); c.fill(); c.stroke()
          // Tail fins
          c.fillStyle = "#22242c"
          c.beginPath(); c.moveTo(-6, 46); c.lineTo(-14, 38); c.lineTo(6, 46); c.closePath(); c.fill(); c.stroke()
          c.beginPath(); c.moveTo(-6, 68); c.lineTo(-14, 76); c.lineTo(6, 68); c.closePath(); c.fill(); c.stroke()
          // Exhaust nozzle
          c.fillStyle = "#3a3c44"
          c.beginPath(); c.moveTo(-6, 50); c.lineTo(-13, 47); c.lineTo(-13, 67); c.lineTo(-6, 64); c.closePath(); c.fill(); c.stroke()

          if (rEl < 0.75) {
            // Sizzling sparkling rope fuse!
            var fuseLen = Math.max(2, (1.0 - rEl / 0.75) * 20)
            c.strokeStyle = "#5c4a32"; c.lineWidth = 1.8
            c.beginPath(); c.moveTo(-13, 57); c.quadraticCurveTo(-13 - fuseLen * 0.5, 62, -13 - fuseLen, 55); c.stroke()
            var sxF = -13 - fuseLen, syF = 55
            c.fillStyle = (Math.floor(t * 28) % 2 === 0) ? "#ff6600" : "#ffee22"
            c.beginPath(); c.arc(sxF, syF, 4.5, 0, Math.PI * 2); c.fill()
          } else {
            // Huge supersonic rocket plume!
            var rFlame = 28 + Math.sin(t * 55) * 9
            c.fillStyle = "#ff4400"
            c.beginPath(); c.moveTo(-13, 47); c.lineTo(-13 - rFlame, 57); c.lineTo(-13, 67); c.closePath(); c.fill()
            c.fillStyle = "#ffdd22"
            c.beginPath(); c.moveTo(-13, 51); c.lineTo(-13 - rFlame * 0.68, 57); c.lineTo(-13, 63); c.closePath(); c.fill()
            c.fillStyle = "#ffffff"
            c.beginPath(); c.moveTo(-13, 54); c.lineTo(-13 - rFlame * 0.35, 57); c.lineTo(-13, 60); c.closePath(); c.fill()
          }
          c.restore()
        }

        // Vertical cartoon speed lines while plummeting Wile E. Coyote style!
        if (coyotePlummet) {
          c.strokeStyle = "rgba(255, 255, 255, 0.80)"; c.lineWidth = 1.6
          var vOff = (t * 180) % 24
          for (var vl = 0; vl < 4; vl++) {
            var vxL = 10 + vl * 24
            var vyL = -16 + ((vOff + vl * 9) % 24)
            c.beginPath(); c.moveTo(vxL, vyL); c.lineTo(vxL, vyL + 22); c.stroke()
          }
        }

        // -------------------------------------------------------------------
        // Animated little Office 98 sneakers / feet underneath Max!
        // -------------------------------------------------------------------
        var lFootX = 0, lFootY = 0, rFootX = 0, rFootY = 0
        if ((coyoting && root.activityElapsed >= 0.85) || coyotePlummet) {
          // Frantic Looney Tunes midair sneaker pedaling!
          lFootX = Math.cos(t * 36) * 4.5; lFootY = Math.sin(t * 36) * 5.5
          rFootX = -Math.cos(t * 36) * 4.5; rFootY = Math.sin(t * 36 + Math.PI) * 5.5
        } else if (ufoing && root.activityElapsed >= 1.1 && root.activityElapsed < 4.1) {
          lFootY = Math.sin(t * 16) * 3.5; rFootY = Math.sin(t * 16 + Math.PI) * 3.5
        } else if (dUmbrella || dParachute) {
          lFootY = Math.sin(t * 6.5) * 2.8; rFootY = Math.sin(t * 6.5 + Math.PI) * 2.8
        } else if (dGlider || dCape) {
          lFootX = -4.5 * root.facing; rFootX = -1.5 * root.facing; lFootY = 4.0; rFootY = 2.5
        } else if (root.draggingMax || coptering || ballooning) {
          lFootY = Math.sin(t * (root.draggingMax ? 22 : 13)) * 3.0; rFootY = Math.sin(t * (root.draggingMax ? 22 : 13) + Math.PI) * 3.0
        } else if (jetpacking || rocketing) {
          lFootX = -4.5 * root.flightDir; rFootX = -1.5 * root.flightDir; lFootY = 4.5; rFootY = 2.5
        } else if (coyoting) {
          var cyEl = root.activityElapsed
          if (cyEl < 0.42) {
            bob = Math.sin(t * 2.5) * 0.8
            tilt = 0
          } else if (cyEl < 0.85) {
            bob = 1.0
            tilt = root.facing * 0.11
          } else {
            bob = Math.sin(t * 52) * 1.6
            tilt = Math.sin(t * 44) * 0.09
          }
        } else if (coyotePlummet) {
          bob = -2
          tilt = Math.sin(t * 26) * 0.06
          scaleX = 0.82; scaleY = 1.24
        } else if (descending) {
          bob = Math.sin(t * 4.0) * 1.5
          if (dParachute) tilt = Math.sin(t * 2.4) * 0.19
          else if (dUmbrella) tilt = Math.sin(t * 3.0) * 0.14
          else if (dGlider) tilt = root.facing * 0.18 + Math.sin(t * 4.0) * 0.04
          else if (dCape) tilt = root.facing * 0.24
        } else if (root.airborne) {
          lFootX = -2.5 * root.facing; rFootX = 2.5 * root.facing; lFootY = 4.5; rFootY = 3.0
        } else if (sitting) {
          // Cute swinging dangling sneakers over the window titlebar!
          lFootY = -2.5 + Math.sin(t * 4.5) * 2.2
          rFootY = -2.5 + Math.sin(t * 4.5 + Math.PI) * 2.2
        } else if (walking) {
          lFootX = Math.sin(root.walkPhase) * 5.5; lFootY = Math.max(0, -Math.cos(root.walkPhase) * 3.8)
          rFootX = -Math.sin(root.walkPhase) * 5.5; rFootY = Math.max(0, Math.cos(root.walkPhase) * 3.8)
        } else if (breakdancing) {
          // Kicking sneakers wildly in the air while headspinning!
          lFootX = Math.sin(t * 18) * 6.5; lFootY = 3.0 + Math.cos(t * 18) * 4.0
          rFootX = -Math.sin(t * 18) * 6.5; rFootY = 3.0 - Math.cos(t * 18) * 4.0
        } else if (moonwalking) {
          // Classic alternating heel-pop & backward slide!
          var mp = t * 7.5
          lFootX = Math.sin(mp) * 6.0; lFootY = Math.max(0, Math.cos(mp) * 4.2)
          rFootX = -Math.sin(mp) * 6.0; rFootY = Math.max(0, -Math.cos(mp) * 4.2)
        } else if (roboting) {
          // Snappy quantized robot stomps!
          var rbStep = Math.floor(t * 3.6) % 4
          lFootX = (rbStep === 0) ? -4.0 : 0; lFootY = (rbStep === 0) ? 4.5 : 0
          rFootX = (rbStep === 2) ? 4.0 : 0;  rFootY = (rbStep === 2) ? 4.5 : 0
        } else if (discoing || dancing || jamming) {
          lFootX = Math.sin(t * 9.5) * 4.0; lFootY = Math.max(0, Math.sin(t * 9.5) * 3.8)
          rFootX = -Math.sin(t * 9.5) * 4.0; rFootY = Math.max(0, -Math.sin(t * 9.5) * 3.8)
        } else if (watching) {
          // Impatient single-foot tap while waiting on the wristwatch!
          rFootY = Math.max(0, Math.sin(t * 14) * 3.5)
        } else if (root.thinking || ponging || arcading) {
          lFootY = Math.max(0, Math.sin(t * 12) * 2.5); rFootY = Math.max(0, Math.sin(t * 12 + Math.PI) * 2.5)
        }

        c.fillStyle = "#525264"
        c.strokeStyle = "#0e0e12"
        c.lineWidth = 1.6
        c.beginPath(); c.ellipse(24 + lFootX, 93 - lFootY, 17, 8); c.fill(); c.stroke()
        c.beginPath(); c.ellipse(49 + rFootX, 93 - rFootY, 17, 8); c.fill(); c.stroke()
        c.fillStyle = "rgba(255,255,255,0.65)"
        c.fillRect(27 + lFootX, 95 - lFootY, 9, 2)
        c.fillRect(52 + rFootX, 95 - rFootY, 9, 2)

        // -------------------------------------------------------------------
        // Classic Compact Macintosh Plus Beige 3D Case
        // -------------------------------------------------------------------
        var caseFront = dark ? "#cbc3ab" : "#e2dac2"
        var caseSide  = dark ? "#9f977f" : "#bfb69b"
        var caseTop   = dark ? "#ded7c2" : "#f4eedb"
        var caseBezel = dark ? "#b0a88f" : "#cec6ad"
        var outline   = "#181612"

        c.fillStyle = caseTop; c.strokeStyle = outline; c.lineWidth = 1.6
        c.beginPath(); c.moveTo(19, 26); c.lineTo(27, 20); c.lineTo(80, 20); c.lineTo(73, 26); c.closePath()
        c.fill(); c.stroke()

        c.fillStyle = caseSide; c.strokeStyle = outline; c.lineWidth = 1.6
        c.beginPath(); c.moveTo(73, 26); c.lineTo(80, 20); c.lineTo(80, 88); c.lineTo(73, 94); c.closePath()
        c.fill(); c.stroke()

        c.strokeStyle = "#7a735e"; c.lineWidth = 1.2
        for (var v = 0; v < 4; v++) {
          c.beginPath(); c.moveTo(75.0, 32 + v * 4.5); c.lineTo(78.8, 29.5 + v * 4.5); c.stroke()
        }

        c.fillStyle = caseFront; c.strokeStyle = outline; c.lineWidth = 1.7
        rr(17, 25, 57, 70, 4); c.fill(); c.stroke()

        c.strokeStyle = "rgba(255,255,255,0.65)"; c.lineWidth = 1.2
        c.beginPath(); c.moveTo(20, 92); c.lineTo(20, 27); c.lineTo(71, 27); c.stroke()

        c.fillStyle = caseBezel; c.fillRect(19, 86, 53, 7)
        c.strokeStyle = "#8f8872"; c.lineWidth = 1.0
        c.beginPath(); c.moveTo(19, 86); c.lineTo(72, 86); c.stroke()

        // 3.5" Floppy drive slot + ejecting blue floppy disk Easter egg!
        c.fillStyle = "#2b2824"; c.fillRect(46, 75, 21, 3)
        c.fillStyle = "#5c564a"; c.fillRect(52, 74, 8, 5)
        c.fillStyle = "#181612"; c.fillRect(54, 75.5, 4, 2); c.fillRect(68, 76, 1.5, 1.5)

        if (floppying) {
          var pop = Math.max(0, Math.sin(t * 2.8)) * 9.0
          if (pop > 1.0) {
            c.fillStyle = "#3355aa"; c.strokeStyle = "#101830"; c.lineWidth = 1.2
            c.fillRect(47, 76, 19, pop); c.strokeRect(47, 76, 19, pop)
            c.fillStyle = "#d8dce6"; c.fillRect(52, 76, 9, Math.min(pop, 4.5))
          }
        }

        // Tiny 6-color Rainbow Apple badge
        var stripes = ["#61bb46", "#fdb827", "#f5821f", "#e03a3e", "#963d97", "#009ddc"]
        for (var s = 0; s < stripes.length; s++) {
          c.fillStyle = stripes[s]; c.fillRect(23, 73 + s, 5, 1)
        }

        // -------------------------------------------------------------------
        // Classic Recessed CRT Screen + Face / Mini-Games / Gags!
        // -------------------------------------------------------------------
        c.fillStyle = caseBezel; c.strokeStyle = "#6e6856"; c.lineWidth = 1.2
        rr(22, 31, 47, 36, 4); c.fill(); c.stroke()

        var darkCrt = dark || ponging || matrixing || arcading || roboting || discoing || dysenterying || thinkingExec || dvding || dialuping || wagoning
        var crtGrad = c.createLinearGradient(25, 33, 66, 65)
        if (bsoding && root.activityElapsed < 2.35) {
          crtGrad.addColorStop(0.0, "#0000b8"); crtGrad.addColorStop(1.0, "#00007a")
        } else if (fishing) {
          crtGrad.addColorStop(0.0, "#1c6ca8"); crtGrad.addColorStop(1.0, "#0c355c")
        } else if (thinkingPlan) {
          crtGrad.addColorStop(0.0, "#1b4e96"); crtGrad.addColorStop(1.0, "#0d2a58")
        } else if (painting || thinkingEdit) {
          crtGrad.addColorStop(0.0, "#ffffff"); crtGrad.addColorStop(1.0, "#eef0f2")
        } else if (darkCrt) {
          crtGrad.addColorStop(0.0, "#16261d"); crtGrad.addColorStop(1.0, "#0a140f")
        } else {
          crtGrad.addColorStop(0.0, "#eef5ea"); crtGrad.addColorStop(1.0, "#cfdcd0")
        }
        c.fillStyle = crtGrad; c.strokeStyle = "#1d221f"; c.lineWidth = 1.5
        rr(25, 34, 41, 30, 4); c.fill(); c.stroke()

        c.fillStyle = darkCrt ? "rgba(0,0,0,0.22)" : "rgba(0,0,0,0.045)"
        for (var sy = 36; sy < 62; sy += 3) c.fillRect(26, sy, 39, 1)

        var faceFg = darkCrt ? "#8ef5b4" : "#141816"
        var lx = lookX
        var ly = lookY

        c.fillStyle = faceFg
        c.strokeStyle = faceFg
        c.lineWidth = 2.0
        c.lineCap = "round"

        if (thinkingExec) {
          // LIVE TERMINAL HACKER CRT (running bash/execute tool!)
          c.fillStyle = "#55ff99"
          c.font = "bold 7px Monaco"
          c.fillText("$", 28, 43)
          if (Math.floor(t * 7) % 2 === 0) c.fillRect(34, 38, 4, 6)
          // Rapidly scrolling phosphor command output lines
          var scrollTick = Math.floor(t * 9)
          for (var li = 0; li < 4; li++) {
            var lw = 10 + ((scrollTick * 7 + li * 13) % 24)
            c.fillStyle = li === 3 ? "#b8ffd4" : "rgba(94, 245, 148, 0.80)"
            c.fillRect(28, 46 + li * 4, lw, 2.2)
          }
        } else if (thinkingRead) {
          // LIVE DETECTIVE / READING CRT (scanning document lines with magnifying glass!)
          c.fillStyle = dark ? "rgba(142,245,180,0.45)" : "rgba(30,40,35,0.35)"
          for (var rl = 0; rl < 5; rl++) {
            var rw2 = 16 + ((rl * 11) % 18)
            c.fillRect(28, 38 + rl * 4.5, rw2, 2)
          }
          var mgX = 45 + Math.sin(t * 4.2) * 9.0
          var mgY = 47 + Math.cos(t * 3.1) * 4.5
          // Magnifying glass handle & lens
          c.strokeStyle = dark ? "#ffe066" : "#222430"; c.lineWidth = 2.0
          c.beginPath(); c.moveTo(mgX + 4.5, mgY + 4.5); c.lineTo(mgX + 9.5, mgY + 9.5); c.stroke()
          c.fillStyle = "rgba(130, 210, 255, 0.45)"
          c.beginPath(); c.arc(mgX, mgY, 6.2, 0, Math.PI * 2); c.fill(); c.stroke()
          c.fillStyle = "#ffffff"
          c.fillRect(mgX - 3, mgY - 3, 2, 2)
        } else if (thinkingEdit) {
          // LIVE BUILDER / CODE DRAFTING CRT (writing lines with animated pixel pencil!)
          var eCols = ["#333399", "#1b7a2e", "#c04000", "#7b1fa2"]
          var eStep = Math.floor((t * 6) % 16)
          var activeRow = Math.floor(eStep / 4)
          for (var er = 0; er <= activeRow; er++) {
            var ew = (er < activeRow) ? (18 + (er * 7) % 16) : (6 + (eStep % 4) * 7)
            c.fillStyle = eCols[er % eCols.length]
            c.fillRect(28, 39 + er * 5.2, ew, 2.4)
          }
          var penX = 28 + 6 + (eStep % 4) * 7
          var penY = 40 + activeRow * 5.2
          c.strokeStyle = "#f5a623"; c.lineWidth = 2.2
          c.beginPath(); c.moveTo(penX, penY); c.lineTo(penX + 7, penY - 7); c.stroke()
          c.fillStyle = "#181818"; c.fillRect(penX - 1, penY - 1, 2.2, 2.2)
        } else if (thinkingPlan) {
          // LIVE BLUEPRINT ARCHITECT CRT (Plan mode grid & geometric nodes!)
          c.strokeStyle = "rgba(180, 220, 255, 0.25)"; c.lineWidth = 0.8
          for (var gx = 29; gx < 65; gx += 6) { c.beginPath(); c.moveTo(gx, 35); c.lineTo(gx, 63); c.stroke() }
          for (var gy = 38; gy < 63; gy += 6) { c.beginPath(); c.moveTo(26, gy); c.lineTo(65, gy); c.stroke() }
          var pStep2 = Math.floor(t * 2.5) % 3
          c.strokeStyle = "#eef7ff"; c.lineWidth = 1.4
          c.strokeRect(29, 39, 10, 7)
          if (pStep2 >= 1) {
            c.beginPath(); c.moveTo(39, 42.5); c.lineTo(48, 42.5); c.stroke()
            c.strokeRect(48, 39, 12, 7)
          }
          if (pStep2 >= 2) {
            c.beginPath(); c.moveTo(54, 46); c.lineTo(54, 52); c.stroke()
            c.strokeRect(38, 52, 20, 7)
          }
        } else if (bsoding) {
          if (root.activityElapsed < 2.35) {
            // WINDOWS 98 BLUE SCREEN OF DEATH FAKEOUT!
            c.fillStyle = "#c8d0dc"
            c.fillRect(35, 37, 21, 3.5)
            c.fillStyle = "#ffffff"
            c.font = "bold 7px Monaco"
            c.fillText(":(", 28, 49)
            c.fillRect(38, 44, 24, 1.8)
            c.fillRect(38, 48, 19, 1.8)
            c.fillRect(28, 53, 32, 1.8)
            c.fillRect(28, 57, 22, 1.8)
          } else {
            // Shaken off! Gleaming 6-color classic Rainbow Apple!
            var apCols = ["#61bb46", "#fdb827", "#f5821f", "#e03a3e", "#963d97", "#009ddc"]
            c.fillStyle = "#61bb46"
            c.fillRect(45.5, 36.5, 3, 2.5)
            for (var ai = 0; ai < apCols.length; ai++) {
              c.fillStyle = apCols[ai]
              var aw = (ai === 0 || ai === 5) ? 10 : 14
              c.fillRect(45.5 - aw * 0.5, 40 + ai * 3.1, aw, 2.8)
            }
          }
        } else if (dvding) {
          // CLASSIC BOUNCING DVD / MAC LOGO (nails exact corner at 4.15s!)
          var dEl = root.activityElapsed
          var dCols2 = ["#ff4488", "#ffdd22", "#33ddff", "#66ff66", "#cc66ff", "#ff8833"]
          var dW = 14, dH = 7
          var bx0 = 26, bx1 = 65 - dW
          var by0 = 35, by1 = 63 - dH
          // Triangular wave synced so both X and Y hit (bx1, by1) simultaneously at t = 4.15s!
          var px = ((dEl / 4.15) * 3.0) % 2.0
          var py = ((dEl / 4.15) * 5.0) % 2.0
          var fx = px <= 1.0 ? px : (2.0 - px)
          var fy = py <= 1.0 ? py : (2.0 - py)
          var dxD = bx0 + fx * (bx1 - bx0)
          var dyD = by0 + fy * (by1 - by0)
          var bounceIdx = Math.floor((dEl / 4.15) * 8.0) % dCols2.length
          c.fillStyle = dCols2[bounceIdx]
          rr(dxD, dyD, dW, dH, 1.5); c.fill()
          c.fillStyle = "#101418"; c.font = "bold 5px Monaco"
          c.fillText("MAC", dxD + 2, dyD + 5.5)
          if (dEl >= 4.15) {
            c.fillStyle = (Math.floor(t * 16) % 2 === 0) ? "#ffee33" : "#ffffff"
            c.fillRect(bx1 + dW - 3, by1 + dH - 3, 4, 4)
          }
        } else if (beachballing && root.activityElapsed < 2.95) {
          // SPINNING MAC RAINBOW BEACHBALL OF DOOM!
          var bbCx = 45.5, bbCy = 49, bbR = 9.5
          var bbSpeed = 4.5 + root.activityElapsed * 4.5
          var bbBase = t * bbSpeed
          var bbCols = ["#ff3b30", "#ff9500", "#ffcc00", "#4cd964", "#007aff", "#af52de"]
          for (var wi2 = 0; wi2 < 6; wi2++) {
            c.fillStyle = bbCols[wi2]
            c.beginPath()
            c.moveTo(bbCx, bbCy)
            c.arc(bbCx, bbCy, bbR, bbBase + wi2 * (Math.PI / 3), bbBase + (wi2 + 1) * (Math.PI / 3))
            c.closePath()
            c.fill()
          }
          c.strokeStyle = "#222"; c.lineWidth = 1.1
          c.beginPath(); c.arc(bbCx, bbCy, bbR, 0, Math.PI * 2); c.stroke()
          c.fillStyle = "rgba(255,255,255,0.45)"
          c.beginPath(); c.arc(bbCx - 3, bbCy - 3, 2.8, 0, Math.PI * 2); c.fill()
          // Sweatdrop on bezel
          c.fillStyle = "#3399ff"
          c.beginPath(); c.ellipse(61, 35 + ((t * 9) % 6), 3.5, 5.5); c.fill()
        } else if (dialuping) {
          // 56K DIAL-UP MODEM HANDSHAKE WAVEFORM!
          c.fillStyle = "#55ff99"; c.font = "bold 6px Monaco"
          c.fillText("56K MODEM", 28, 41)
          c.strokeStyle = (Math.floor(t * 14) % 2 === 0) ? "#55ff99" : "#ffdd44"
          c.lineWidth = 1.5
          c.beginPath()
          for (var wxM = 27; wxM <= 64; wxM += 2) {
            var wyM = 52 + Math.sin(wxM * 0.7 + t * 42) * (3 + ((wxM * 7 + Math.floor(t * 20)) % 5))
            if (wxM === 27) c.moveTo(wxM, wyM); else c.lineTo(wxM, wyM)
          }
          c.stroke()
        } else if (wagoning) {
          // OREGON TRAIL COVERED WAGON rolling across retro green-phosphor CRT!
          c.fillStyle = "#55cc88"
          c.fillRect(26, 58, 39, 1.5)
          var wProg = (root.activityElapsed % 5.5) / 5.5
          var wxG = 24 + wProg * 34
          var wyG = 53 + Math.abs(Math.sin(t * 10)) * -1.2
          // White canvas wagon bonnet
          c.fillStyle = "#e8ffe8"; c.strokeStyle = "#8ef5b4"; c.lineWidth = 1.0
          c.beginPath()
          c.arc(wxG + 6, wyG - 1, 6, Math.PI, 0)
          c.lineTo(wxG + 12, wyG + 2)
          c.lineTo(wxG, wyG + 2)
          c.closePath()
          c.fill(); c.stroke()
          // Wagon wooden bed + spoked wheels
          c.fillStyle = "#8ef5b4"
          c.fillRect(wxG, wyG + 1, 12, 2.5)
          c.strokeStyle = "#8ef5b4"; c.lineWidth = 1.2
          c.beginPath(); c.arc(wxG + 2.5, wyG + 4.5, 2.2, 0, Math.PI * 2); c.stroke()
          c.beginPath(); c.arc(wxG + 9.5, wyG + 4.5, 2.2, 0, Math.PI * 2); c.stroke()
          // Little ox pulling ahead!
          c.fillStyle = "#c8ffd8"
          c.fillRect(wxG + 14, wyG + 1, 6, 3.5)
          c.fillRect(wxG + 19, wyG - 1, 3, 3)
          var oxLeg = Math.sin(t * 14) * 1.2
          c.fillRect(wxG + 14.5 + oxLeg, wyG + 4.5, 1.5, 2.5)
          c.fillRect(wxG + 18.5 - oxLeg, wyG + 4.5, 1.5, 2.5)
        } else if (bombing && root.activityElapsed < 1.85) {
          // CLASSIC MAC BOMB PANIC FAKEOUT!
          c.fillStyle = dark ? "#f0f0f4" : "#111111"
          c.beginPath(); c.ellipse(38, 44, 13, 13); c.fill()
          // Bomb neck & spark fuse
          c.fillRect(46, 41, 4, 4)
          c.strokeStyle = dark ? "#f0f0f4" : "#111111"; c.lineWidth = 1.6
          c.beginPath(); c.moveTo(49, 41); c.quadraticCurveTo(54, 36, 58, 39); c.stroke()
          // Animated orange/yellow fuse spark!
          c.fillStyle = (Math.floor(t * 18) % 2 === 0) ? "#ff6600" : "#ffee22"
          c.fillRect(57, 37, 4, 4)
          // Gloss glint on bomb
          c.fillStyle = dark ? "#1c3025" : "#eef5ea"
          c.fillRect(41, 46, 3, 3)
          // Blue panic sweatdrop on bezel!
          c.fillStyle = "#3399ff"
          c.beginPath(); c.ellipse(62, 34 + (t * 8 % 6), 4, 6); c.fill()
        } else if (ponging) {
          // MINI CRT PONG!
          c.fillStyle = "#8ef5b4"
          // Center dotted net
          for (var ny = 36; ny < 62; ny += 4) c.fillRect(45, ny, 1.5, 2)
          // Left & right AI paddles tracking the ball
          var lpY = Math.max(36, Math.min(54, maxCanvas.pongBy - 4))
          var rpY = Math.max(36, Math.min(54, maxCanvas.pongBy - 4))
          c.fillRect(28, lpY, 2.5, 8)
          c.fillRect(60, rpY, 2.5, 8)
          // Ball
          c.fillRect(maxCanvas.pongBx, maxCanvas.pongBy, 3, 3)
        } else if (dogcowing) {
          // CLARUS THE DOGCOW trotting across the CRT ("Moof!")
          var dcCycle = (root.activityElapsed % 2.4) / 2.4
          var dcx = 28 + dcCycle * 26
          var dcy = 48 + Math.abs(Math.sin(t * 14)) * -2.0
          c.fillStyle = dark ? "#eef5ea" : "#ffffff"
          c.strokeStyle = dark ? "#8ef5b4" : "#141816"; c.lineWidth = 1.3
          // Body + head + snout + floppy ear + tail
          c.fillRect(dcx, dcy, 12, 7); c.strokeRect(dcx, dcy, 12, 7)
          c.fillRect(dcx + 10, dcy - 4, 6, 6); c.strokeRect(dcx + 10, dcy - 4, 6, 6)
          c.fillStyle = dark ? "#8ef5b4" : "#141816"
          // Classic cow spots & eye & legs
          c.fillRect(dcx + 2, dcy + 1, 3, 3); c.fillRect(dcx + 7, dcy + 3, 3, 3)
          c.fillRect(dcx + 13, dcy - 2, 1.5, 1.5); c.fillRect(dcx + 9, dcy - 5, 2, 3)
          var legSwing = Math.sin(t * 18) * 1.5
          c.fillRect(dcx + 1 + legSwing, dcy + 7, 2, 4); c.fillRect(dcx + 9 - legSwing, dcy + 7, 2, 4)
          c.fillRect(dcx - 2, dcy - 1, 2, 2)
        } else if (fishing) {
          // TINY CRT AQUARIUM (swaying seaweed, rising bubbles & goldfish!)
          c.fillStyle = "#2ea852"
          for (var sw = 0; sw < 3; sw++) {
            var swx = 30 + sw * 13 + Math.sin(t * 3.5 + sw) * 2
            c.fillRect(swx, 54, 2, 8); c.fillRect(swx + 1, 50, 2, 5)
          }
          // Rising air bubbles
          c.fillStyle = "rgba(200, 240, 255, 0.85)"
          for (var bub = 0; bub < 3; bub++) {
            var bProg = ((t * 0.7 + bub * 0.33) % 1.0)
            c.beginPath(); c.arc(33 + bub * 11 + Math.sin(t * 5 + bub) * 1.5, 60 - bProg * 22, 1.4, 0, Math.PI * 2); c.fill()
          }
          // Swimming orange pixel goldfish
          var fDir = (Math.floor(root.activityElapsed / 2.2) % 2 === 0) ? 1 : -1
          var fProg = (root.activityElapsed % 2.2) / 2.2
          var fx = fDir > 0 ? (30 + fProg * 26) : (56 - fProg * 26)
          var fy = 45 + Math.sin(t * 5.0) * 4.0
          c.fillStyle = "#ff8822"
          c.beginPath(); c.ellipse(fx - 5, fy - 3, 10, 6); c.fill()
          c.beginPath()
          c.moveTo(fx - fDir * 4, fy); c.lineTo(fx - fDir * 9, fy - 4); c.lineTo(fx - fDir * 9, fy + 4); c.closePath(); c.fill()
          c.fillStyle = "#111116"; c.fillRect(fx + fDir * 2.5, fy - 1.5, 1.5, 1.5)
        } else if (arcading) {
          // MINI PAC-CHOMP ARCADE on dark CRT!
          var aProg = (root.activityElapsed % 2.6) / 2.6
          var pacX = 29 + aProg * 34
          // Remaining white pellets ahead
          c.fillStyle = "#fff4cc"
          for (var pel = 32; pel <= 61; pel += 6) {
            if (pel > pacX + 3) c.fillRect(pel, 48, 2, 2)
          }
          // Chomping yellow Pac-character
          var mouth = 0.08 + Math.abs(Math.sin(t * 18)) * 0.28
          c.fillStyle = "#ffdd22"
          c.beginPath()
          c.moveTo(pacX, 49)
          c.arc(pacX, 49, 5.5, mouth * Math.PI, (2.0 - mouth) * Math.PI)
          c.closePath(); c.fill()
          // Tiny chasing cyan pixel ghost behind!
          var gx2 = pacX - 13
          if (gx2 > 26) {
            c.fillStyle = "#33ddff"
            c.beginPath(); c.arc(gx2, 47, 4.2, Math.PI, 0); c.lineTo(gx2 + 4.2, 53); c.lineTo(gx2 - 4.2, 53); c.closePath(); c.fill()
            c.fillStyle = "#ffffff"; c.fillRect(gx2 - 2, 46, 2, 2); c.fillRect(gx2 + 1, 46, 2, 2)
            c.fillStyle = "#1122aa"; c.fillRect(gx2 - 1, 46.5, 1, 1); c.fillRect(gx2 + 2, 46.5, 1, 1)
          }
        } else if (matrixing) {
          // MATRIX GREEN PHOSPHOR RAIN!
          for (var col = 0; col < 7; col++) {
            var cxM = 28 + col * 5.4
            var dropY = ((t * (18 + (col % 3) * 9) + col * 11) % 30)
            for (var seg = 0; seg < 4; seg++) {
              var pyM = 35 + ((dropY - seg * 4 + 30) % 27)
              c.fillStyle = seg === 0 ? "#d8ffe8" : ("rgba(64, 245, 120, " + (0.9 - seg * 0.24).toFixed(2) + ")")
              c.fillRect(cxM, pyM, 2.8, 2.6)
            }
          }
        } else if (sadmacing) {
          if (root.activityElapsed < 1.85) {
            // CLASSIC SAD MAC FAKEOUT (X_X + hex code!)
            c.lineWidth = 1.8
            c.beginPath()
            c.moveTo(34, 41); c.lineTo(39, 46); c.moveTo(39, 41); c.lineTo(34, 46)
            c.moveTo(52, 41); c.lineTo(57, 46); c.moveTo(57, 41); c.lineTo(52, 46)
            c.stroke()
            c.beginPath(); c.arc(45.5, 55, 5.5, 1.15 * Math.PI, 1.85 * Math.PI); c.stroke()
            c.font = "bold 6px Monaco"
            c.fillText("0000000F", 29, 61.5)
          } else {
            // Cheeky wink recovery!
            c.fillRect(34, 45, 6, 2)
            c.beginPath(); c.ellipse(51.5, 42, 5.2, 6.8); c.fill()
            c.fillStyle = dark ? "#15241c" : "#ffffff"; c.fillRect(53, 43.2, 1.8, 1.8)
            c.strokeStyle = faceFg; c.lineWidth = 1.9
            c.beginPath(); c.arc(45.5, 51, 6.5, 0.14 * Math.PI, 0.86 * Math.PI); c.stroke()
          }
        } else if (dysenterying) {
          // OREGON TRAIL TOMBSTONE ("R.I.P MAX") on classic green-phosphor CRT!
          c.fillStyle = "#55cc88"
          c.fillRect(26, 58, 39, 1.5)
          c.fillRect(29, 56.5, 1.5, 2); c.fillRect(32, 57, 1.5, 1.5)
          c.fillRect(58, 56.5, 1.5, 2); c.fillRect(61, 57, 1.5, 1.5)
          // Rounded pixel tombstone
          c.fillStyle = "#c8dfd0"; c.strokeStyle = "#8ef5b4"; c.lineWidth = 1.2
          c.beginPath()
          c.moveTo(36, 58)
          c.lineTo(36, 46)
          c.arc(45.5, 46, 9.5, Math.PI, 0)
          c.lineTo(55, 58)
          c.closePath()
          c.fill(); c.stroke()
          // Tiny cross & R.I.P MAX epitaph
          c.fillStyle = "#16261d"
          c.fillRect(45, 39.5, 1.2, 4.5)
          c.fillRect(43.5, 41, 4.2, 1.2)
          c.font = "bold 6px Monaco"
          c.fillText("R.I.P", 37.5, 50.5)
          c.font = "bold 5px Monaco"
          c.fillText("MAX", 40.5, 56)
        } else if (watching) {
          // ICONIC CLASSIC MAC WRISTWATCH CURSOR!
          c.fillStyle = dark ? "#8ef5b4" : "#222228"
          c.fillRect(42, 36, 7, 4); c.fillRect(42, 58, 7, 4)
          c.fillStyle = dark ? "#16261d" : "#ffffff"
          c.strokeStyle = faceFg; c.lineWidth = 1.6
          c.beginPath(); c.arc(45.5, 49, 9.5, 0, Math.PI * 2); c.fill(); c.stroke()
          var wAng = t * 6.5
          c.lineWidth = 1.5
          c.beginPath()
          c.moveTo(45.5, 49); c.lineTo(45.5 + Math.cos(wAng) * 6.2, 49 + Math.sin(wAng) * 6.2)
          c.moveTo(45.5, 49); c.lineTo(45.5 + Math.cos(wAng * 0.25) * 4.2, 49 + Math.sin(wAng * 0.25) * 4.2)
          c.stroke()
        } else if (painting) {
          // CLASSIC MACPAINT RAINBOW DOODLE!
          var pCols = ["#e03a3e", "#f5821f", "#fdb827", "#61bb46", "#009ddc", "#963d97"]
          var pSteps = Math.min(24, Math.floor(root.activityElapsed * 8) + 2)
          c.lineWidth = 2.2
          for (var ps = 0; ps < pSteps; ps++) {
            var pAng = ps * 0.35
            var px1 = 31 + ps * 1.25
            var py1 = 49 + Math.sin(pAng) * 8.5
            c.fillStyle = pCols[ps % pCols.length]
            c.fillRect(px1, py1, 2.8, 2.8)
          }
          // Tiny pixel paintbrush at the tip!
          var tipX = 31 + (pSteps - 1) * 1.25
          var tipY = 49 + Math.sin((pSteps - 1) * 0.35) * 8.5
          c.strokeStyle = "#5c3a1e"; c.lineWidth = 1.8
          c.beginPath(); c.moveTo(tipX, tipY); c.lineTo(tipX + 6, tipY - 8); c.stroke()
          c.fillStyle = pCols[pSteps % pCols.length]; c.fillRect(tipX - 1, tipY - 1, 3, 3)
        } else if (roboting) {
          // ROBOT DANCE: Boxy glowing [■_■] robot eyes + equalizer mouth!
          c.fillStyle = "#55ff99"
          var rBlink = (Math.floor(t * 7.2) % 8 === 0)
          c.fillRect(31, 41, 10, rBlink ? 2 : 7)
          c.fillRect(50, 41, 10, rBlink ? 2 : 7)
          c.fillStyle = "#102016"
          if (!rBlink) { c.fillRect(34, 43, 4, 3); c.fillRect(53, 43, 4, 3) }
          // Equalizer bars mouth!
          for (var eq = 0; eq < 6; eq++) {
            var eqH = 2 + Math.floor((Math.sin(t * 15 + eq * 1.4) + 1) * 3.5)
            c.fillStyle = eqH > 6 ? "#ffaa22" : "#55ff99"
            c.fillRect(32 + eq * 4.5, 60 - eqH, 3.2, eqH)
          }
        } else if (discoing) {
          // DISCO FEVER: Pulsing colorful CRT floor tiles + happy grin!
          var dCols = ["#ff4488", "#ffdd22", "#33ddff", "#66ff66", "#cc66ff"]
          for (var dc = 0; dc < 5; dc++) {
            c.fillStyle = dCols[(dc + Math.floor(t * 7)) % dCols.length]
            c.globalAlpha = 0.35
            c.fillRect(27 + dc * 7.5, 36, 6.5, 26)
          }
          c.globalAlpha = 1.0
          c.strokeStyle = "#ffffff"; c.lineWidth = 2.0
          c.beginPath(); c.arc(37, 46, 4, 1.15 * Math.PI, 1.85 * Math.PI); c.stroke()
          c.beginPath(); c.arc(54, 46, 4, 1.15 * Math.PI, 1.85 * Math.PI); c.stroke()
          c.beginPath(); c.arc(45.5, 51, 6.5, 0.1 * Math.PI, 0.9 * Math.PI); c.stroke()
        } else if (root.draggingMax || (coyoting && root.activityElapsed >= 0.85) || coyotePlummet || (ufoing && root.activityElapsed >= 1.0 && root.activityElapsed < 4.2) || (root.airborne && root.tossed) || (jetpacking && (root.activityElapsed < 0.45 || root.activityElapsed >= 2.55)) || (rocketing && root.activityElapsed < 0.75) || (ballooning && root.balloonCount <= 1)) {
          // Wide surprised (O_O) eyes & little 'o' mouth while picked up, tossed, or mid-panic!
          var eyeOff = Math.max(-1.8, Math.min(1.8, root.draggingMax ? (-root.dragTilt * 5.0) : (rocketing ? (-root.flightDir * 2.0) : (root.velX * 0.002))))
          var eyeDrop = (coyoting || coyotePlummet) ? 1.8 : 0
          c.lineWidth = 1.8
          c.beginPath(); c.ellipse(33, 41, 7.5, 8.5); c.stroke()
          c.beginPath(); c.ellipse(50, 41, 7.5, 8.5); c.stroke()
          c.beginPath(); c.ellipse(35.5 + eyeOff, 44 + eyeDrop, 2.5, 2.5); c.fill()
          c.beginPath(); c.ellipse(52.5 + eyeOff, 44 + eyeDrop, 2.5, 2.5); c.fill()
          c.beginPath(); c.ellipse(42.5, 53, 6, 6); c.stroke()
          if (jetpacking || rocketing || ballooning || coyoting || coyotePlummet) {
            c.fillStyle = "#3399ff"
            c.beginPath(); c.ellipse(61, 35 + ((t * 10) % 6), 3.5, 5.5); c.fill()
          }
        } else if ((jetpacking && root.activityElapsed >= 0.45 && root.activityElapsed < 2.55) || (rocketing && root.activityElapsed >= 0.75) || dGlider) {
          // Thrilled windblown > < eyes & huge grin while blasting across the sky!
          c.lineWidth = 2.0
          c.beginPath()
          c.moveTo(33, 43); c.lineTo(39, 46); c.lineTo(33, 49)
          c.moveTo(57, 43); c.lineTo(51, 46); c.lineTo(57, 49)
          c.stroke()
          c.beginPath(); c.arc(45.5, 51, 7.0, 0.08 * Math.PI, 0.92 * Math.PI); c.stroke()
        } else if (dizzy) {
          // Spinning spiral eyes & wavy mouth after a big toss!
          c.lineWidth = 1.6
          var spin = t * 9.0
          for (var ei = 0; ei < 2; ei++) {
            var ecx = ei === 0 ? 37 : 54
            var ecy = 46
            c.beginPath()
            for (var a = 0; a <= 14; a++) {
              var ang = spin + a * 0.55
              var rad = a * 0.34
              var sx = ecx + Math.cos(ang) * rad
              var sy = ecy + Math.sin(ang) * rad
              if (a === 0) c.moveTo(sx, sy); else c.lineTo(sx, sy)
            }
            c.stroke()
          }
          c.beginPath()
          c.moveTo(39, 56); c.quadraticCurveTo(42.5, 53, 45.5, 56); c.quadraticCurveTo(48.5, 59, 52, 56)
          c.stroke()
        } else if (sleeping) {
          c.beginPath(); c.arc(37, 47, 4, 0.1 * Math.PI, 0.9 * Math.PI); c.stroke()
          c.beginPath(); c.arc(54, 47, 4, 0.1 * Math.PI, 0.9 * Math.PI); c.stroke()
          c.lineWidth = 1.6
          c.beginPath(); c.arc(45.5, 55, 2.2, 0, Math.PI * 2); c.stroke()
        } else if (sniffing || (sneezing && root.activityElapsed < 2.25)) {
          // Wrinkled >_< face reacting to full Trash can or cartoon sneeze wind-up!
          c.lineWidth = 2.0
          c.beginPath()
          c.moveTo(33, 43); c.lineTo(39, 46); c.lineTo(33, 49)
          c.moveTo(57, 43); c.lineTo(51, 46); c.lineTo(57, 49)
          c.stroke()
          if (sneezing && root.activityElapsed >= 1.55) {
            c.beginPath(); c.ellipse(41, 52, 9, 7); c.stroke()
          } else {
            // Wavy disgusted / wind-up mouth
            c.beginPath()
            c.moveTo(39, 55); c.quadraticCurveTo(42, 52, 45.5, 55); c.quadraticCurveTo(49, 58, 52, 55)
            c.stroke()
          }
        } else if (shades) {
          c.fillStyle = "#111116"
          c.fillRect(30, 42, 13, 8); c.fillRect(48, 42, 13, 8); c.fillRect(43, 44, 5, 2)
          c.fillStyle = "rgba(255,255,255,0.65)"
          c.fillRect(32, 44, 3, 2); c.fillRect(50, 44, 3, 2)
          c.strokeStyle = faceFg; c.lineWidth = 2.0
          c.beginPath(); c.arc(46, 53, 6, 0.15 * Math.PI, 0.78 * Math.PI); c.stroke()
        } else if (hopping || dancing || breakdancing || root.airborne || coptering || ballooning || petted || (bombing && root.activityElapsed >= 1.85) || (beachballing && root.activityElapsed >= 2.95) || (clippying && root.activityElapsed >= 2.4) || (fishingPole && root.activityElapsed >= 4.0)) {
          // Joyful ^ ^ happy eyes (+ rosy blush cheeks when petted!)
          c.beginPath(); c.arc(37, 48, 4, 1.15 * Math.PI, 1.85 * Math.PI); c.stroke()
          c.beginPath(); c.arc(54, 48, 4, 1.15 * Math.PI, 1.85 * Math.PI); c.stroke()
          c.beginPath(); c.arc(45.5, 52, 6.5, 0.12 * Math.PI, 0.88 * Math.PI); c.stroke()
          if (petted) {
            c.fillStyle = "rgba(255, 110, 145, 0.55)"
            c.beginPath(); c.ellipse(29, 50, 6, 4); c.fill()
            c.beginPath(); c.ellipse(56, 50, 6, 4); c.fill()
          }
        } else {
          if (blinking) {
            c.fillRect(34 + lx, 46 + ly, 6, 2)
            c.fillRect(51 + lx, 46 + ly, 6, 2)
          } else {
            c.beginPath(); c.ellipse(34.5 + lx, 42.0 + ly, 5.5, 7.2); c.fill()
            c.beginPath(); c.ellipse(51.0 + lx, 42.0 + ly, 5.5, 7.2); c.fill()
            c.fillStyle = dark ? "#15241c" : "#ffffff"
            c.fillRect(35.8 + lx, 43.3 + ly, 2.0, 2.0)
            c.fillRect(52.3 + lx, 43.3 + ly, 2.0, 2.0)
          }

          c.strokeStyle = faceFg; c.lineWidth = 1.6
          if (root.thinking) {
            c.beginPath(); c.moveTo(33, 39.5); c.lineTo(41, 41.0); c.moveTo(58, 39.5); c.lineTo(50, 41.0); c.stroke()
            c.fillStyle = faceFg
            var dotPhase = Math.floor(t * 5) % 4
            for (var di = 0; di < 3; di++) if (di < dotPhase) c.fillRect(39 + di * 5.5, 55.5, 3, 3)
          } else {
            if (root.balloonOpen || hovered || curious) {
              c.beginPath(); c.moveTo(33, 40.5); c.lineTo(41, 39.2); c.moveTo(50, 39.2); c.lineTo(58, 40.5); c.stroke()
            }
            c.lineWidth = 1.7
            c.beginPath()
            c.moveTo(45.5 + lx * 0.4, 46.5); c.lineTo(44.5 + lx * 0.4, 51); c.lineTo(46.5 + lx * 0.4, 51)
            c.stroke()
            c.beginPath()
            c.arc(45.5 + lx * 0.3, 52.5, 6.2, 0.18 * Math.PI, 0.82 * Math.PI)
            c.stroke()
          }

          if (knocking) {
            var kPhase = (t * 2.2) % 1.0
            if (kPhase < 0.7) {
              c.strokeStyle = dark ? "rgba(142, 245, 180, " + (1 - kPhase / 0.7) + ")" : "rgba(40, 40, 120, " + (1 - kPhase / 0.7) + ")"
              c.lineWidth = 1.3
              c.beginPath(); c.arc(57, 46, 2 + kPhase * 11, 0, Math.PI * 2); c.stroke()
            }
          }

          // Mini Flying Toaster zipping right across his CRT screen!
          if (toasting) {
            var tp = (root.activityElapsed % 2.1) / 2.1
            var tx = 62 - tp * 36
            var ty = 37 + tp * 20
            c.fillStyle = "#a0a4b0"; c.strokeStyle = "#111"; c.lineWidth = 1
            c.fillRect(tx, ty, 8, 6); c.strokeRect(tx, ty, 8, 6)
            // Tiny flapping white wing!
            var wy = Math.sin(t * 22) * 3
            c.fillStyle = "#ffffff"
            c.beginPath(); c.moveTo(tx + 4, ty + 2); c.lineTo(tx + 10, ty - 2 + wy); c.lineTo(tx + 9, ty + 3 + wy); c.closePath(); c.fill()
          }
        }

        // -------------------------------------------------------------------
        // Props & Hats: Descent Contraptions, Propeller Beanie, Balloons, Headphones!
        // -------------------------------------------------------------------
        if (dUmbrella) {
          // Mary Poppins 6-color Rainbow Umbrella floating smoothly down!
          c.strokeStyle = "#44444c"; c.lineWidth = 2.2
          c.beginPath(); c.moveTo(48, 23); c.lineTo(48, -14); c.stroke()
          var duCols = ["#e03a3e", "#f5821f", "#fdb827", "#61bb46", "#009ddc", "#963d97"]
          for (var dui = 0; dui < 6; dui++) {
            c.fillStyle = duCols[dui]
            c.beginPath()
            c.moveTo(48, -14)
            c.arc(48, 2, 32, Math.PI + dui * (Math.PI / 6), Math.PI + (dui + 1) * (Math.PI / 6))
            c.closePath()
            c.fill()
          }
          c.strokeStyle = "#181612"; c.lineWidth = 1.5
          c.beginPath(); c.arc(48, 2, 32, Math.PI, 0); c.stroke()
          // Little curved umbrella handle tip at top
          c.fillStyle = "#ffdd33"; c.beginPath(); c.arc(48, -30, 2.5, 0, Math.PI * 2); c.fill(); c.stroke()
        } else if (dParachute) {
          // Big billowing striped Classic Parachute canopy + 4 taut shroud lines!
          var canY = -14
          c.strokeStyle = dark ? "#e8e8f0" : "#3a3a42"; c.lineWidth = 1.1
          c.beginPath()
          c.moveTo(48, 22); c.lineTo(14, canY)
          c.moveTo(48, 22); c.lineTo(34, canY - 2)
          c.moveTo(48, 22); c.lineTo(62, canY - 2)
          c.moveTo(48, 22); c.lineTo(82, canY)
          c.stroke()
          var pBands = ["#e03a3e", "#fffaf0", "#e03a3e", "#fffaf0", "#e03a3e"]
          for (var pbi = 0; pbi < 5; pbi++) {
            c.fillStyle = pBands[pbi]
            c.beginPath()
            c.moveTo(48, canY - 2)
            c.arc(48, canY, 35, Math.PI + pbi * (Math.PI / 5), Math.PI + (pbi + 1) * (Math.PI / 5))
            c.closePath()
            c.fill()
          }
          c.strokeStyle = "#181612"; c.lineWidth = 1.5
          c.beginPath(); c.arc(48, canY, 35, Math.PI, 0); c.stroke()
        } else if (dGlider) {
          // Sleek Delta-Wing Hang Glider with Macintosh rainbow trim!
          var gdDir = root.facing
          // Support A-frame bars to Max's top handle
          c.strokeStyle = "#6e7280"; c.lineWidth = 1.6
          c.beginPath()
          c.moveTo(32, 24); c.lineTo(48, -6); c.lineTo(64, 24)
          c.stroke()
          // Swept delta wing sail
          c.fillStyle = "#f8f9fc"; c.strokeStyle = "#181612"; c.lineWidth = 1.6
          c.beginPath()
          c.moveTo(48 + gdDir * 44, -8)
          c.lineTo(48 - gdDir * 36, -18)
          c.lineTo(48 - gdDir * 24, -2)
          c.closePath()
          c.fill(); c.stroke()
          // Rainbow wing stripe
          c.strokeStyle = "#009ddc"; c.lineWidth = 2.4
          c.beginPath(); c.moveTo(48 + gdDir * 34, -8); c.lineTo(48 - gdDir * 28, -14); c.stroke()
          c.strokeStyle = "#fdb827"; c.lineWidth = 2.0
          c.beginPath(); c.moveTo(48 + gdDir * 28, -6); c.lineTo(48 - gdDir * 24, -10); c.stroke()
        } else if (coptering) {
          // Classic colorful propeller beanie + spinning helicopter rotor!
          c.strokeStyle = "#181612"; c.lineWidth = 1.4
          c.fillStyle = "#e03a3e"
          c.beginPath(); c.arc(48, 22, 16, Math.PI, 0); c.closePath(); c.fill(); c.stroke()
          c.fillStyle = "#fdb827"
          c.beginPath(); c.moveTo(48, 6); c.arc(48, 22, 16, 1.35 * Math.PI, 1.65 * Math.PI); c.closePath(); c.fill()
          c.fillStyle = "#009ddc"
          c.beginPath(); c.moveTo(48, 6); c.arc(48, 22, 16, 1.65 * Math.PI, 2.0 * Math.PI); c.closePath(); c.fill()
          c.beginPath(); c.arc(48, 22, 16, Math.PI, 0); c.stroke()
          // Rotor mast
          c.fillStyle = "#d8dce6"; c.fillRect(46.5, -2, 3, 9); c.strokeRect(46.5, -2, 3, 9)
          // Motion-blur rotor disc at high RPM
          if (root.activityElapsed > 0.45) {
            c.fillStyle = "rgba(255, 255, 255, 0.35)"
            c.beginPath(); c.ellipse(10, -5, 76, 7); c.fill()
            // Cute downward breeze lines
            c.strokeStyle = "rgba(255, 255, 255, 0.55)"; c.lineWidth = 1.1
            var brOff = (t * 28) % 10
            c.beginPath()
            c.moveTo(16, 6 + brOff); c.lineTo(14, 14 + brOff)
            c.moveTo(80, 6 + ((brOff + 5) % 10)); c.lineTo(82, 14 + ((brOff + 5) % 10))
            c.stroke()
          }
          // Spinning twin blades
          var bladeW = Math.max(4, Math.abs(Math.cos(root.rotorAngle)) * 38)
          c.fillStyle = "#ff4433"; c.strokeStyle = "#181612"; c.lineWidth = 1.3
          rr(48 - bladeW, -5, bladeW * 2, 5, 2.5); c.fill(); c.stroke()
          c.fillStyle = "#ffee44"
          c.beginPath(); c.arc(48, -2.5, 3.2, 0, Math.PI * 2); c.fill(); c.stroke()
        } else if (ballooning) {
          // Three glossy classic-Mac helium balloons tied to Max's top handle!
          var bSpecs = [
            { bx: 24, by: -30, col: "#e03a3e" },
            { bx: 48, by: -38, col: "#fdb827" },
            { bx: 72, by: -28, col: "#009ddc" }
          ]
          for (var bi = 0; bi < root.balloonCount && bi < bSpecs.length; bi++) {
            var bs = bSpecs[bi]
            var swayX = Math.sin(t * 4.0 + bi * 1.7) * 3.5
            var bx = bs.bx + swayX
            var by = bs.by + Math.cos(t * 3.5 + bi) * 2.0
            // Wiggly string to Max's top handle
            c.strokeStyle = dark ? "#e8e8f0" : "#333338"; c.lineWidth = 1.1
            c.beginPath(); c.moveTo(48, 22); c.quadraticCurveTo((48 + bx) * 0.5 - swayX, (22 + by) * 0.5, bx, by + 13); c.stroke()
            // Balloon body
            c.fillStyle = bs.col; c.strokeStyle = "#181612"; c.lineWidth = 1.4
            c.beginPath(); c.ellipse(bx - 10, by - 12, 20, 24); c.fill(); c.stroke()
            // Balloon knot
            c.beginPath(); c.moveTo(bx - 2, by + 12); c.lineTo(bx + 2, by + 12); c.lineTo(bx, by + 15); c.closePath(); c.fill()
            // Gloss shine
            c.fillStyle = "rgba(255,255,255,0.65)"
            c.beginPath(); c.ellipse(bx - 6, by - 7, 4, 7); c.fill()
          }
          if (root.balloonPopFlash > 0.05) {
            c.strokeStyle = "rgba(255, 240, 90, " + root.balloonPopFlash.toFixed(2) + ")"
            c.lineWidth = 2.0
            for (var pi = 0; pi < 6; pi++) {
              var pa = pi * (Math.PI / 3)
              c.beginPath()
              c.moveTo(48 + Math.cos(pa) * 6, -26 + Math.sin(pa) * 6)
              c.lineTo(48 + Math.cos(pa) * 18, -26 + Math.sin(pa) * 18)
              c.stroke()
            }
          }
        } else if (jamming) {
          // Classic pixel over-ear headphones arched over Max's top lid!
          c.strokeStyle = "#22222c"; c.lineWidth = 3.2
          c.beginPath(); c.arc(46, 38, 32, 1.08 * Math.PI, 1.92 * Math.PI); c.stroke()
          c.fillStyle = root.theme.highlight; c.strokeStyle = "#111118"; c.lineWidth = 1.4
          rr(11, 36, 7, 16, 3); c.fill(); c.stroke()
          rr(74, 36, 7, 16, 3); c.fill(); c.stroke()
        } else if (root.isLateNight || sleeping) {
          // Cute classic pixel nightcap with dangling white pom-pom!
          c.fillStyle = root.theme.highlight; c.strokeStyle = "#111124"; c.lineWidth = 1.4
          c.beginPath()
          c.moveTo(19, 25); c.quadraticCurveTo(32, 7, 56, 15); c.lineTo(54, 24); c.closePath()
          c.fill(); c.stroke()
          c.fillStyle = "#ffffff"
          c.beginPath(); c.ellipse(54, 12, 6, 6); c.fill(); c.stroke()
        }

        if (coffeeing) {
          // Tiny steaming pixel coffee mug held beside Max!
          c.fillStyle = "#ffffff"; c.strokeStyle = "#222222"; c.lineWidth = 1.3
          c.fillRect(6, 72, 11, 12); c.strokeRect(6, 72, 11, 12)
          // Mug handle
          c.beginPath(); c.arc(6, 78, 3.5, 0.5 * Math.PI, 1.5 * Math.PI); c.stroke()
          // Hot coffee + curling steam wisps!
          c.fillStyle = "#5c3414"; c.fillRect(7.5, 73.5, 8, 2.5)
          c.strokeStyle = "rgba(255,255,255,0.75)"; c.lineWidth = 1.1
          var stOff = (t * 8) % 6
          c.beginPath()
          c.moveTo(9, 70 - stOff * 0.5); c.quadraticCurveTo(11, 66 - stOff * 0.5, 9, 63 - stOff * 0.5)
          c.moveTo(14, 71 - stOff * 0.4); c.quadraticCurveTo(16, 67 - stOff * 0.4, 14, 64 - stOff * 0.4)
          c.stroke()
        }

        // -------------------------------------------------------------------
        // Slapstick Side & Overhead Props: Umbrella, Fishing, Clippy, Juggle, Airplane, UFO!
        // -------------------------------------------------------------------
        if (umbrellaing) {
          // Rainbow Classic Mac Umbrella + grumpy little raincloud above!
          c.strokeStyle = "#44444c"; c.lineWidth = 2.0
          c.beginPath(); c.moveTo(48, 22); c.lineTo(48, -6); c.stroke()
          var uCols = ["#e03a3e", "#f5821f", "#fdb827", "#61bb46", "#009ddc", "#963d97"]
          for (var ui = 0; ui < 6; ui++) {
            c.fillStyle = uCols[ui]
            c.beginPath()
            c.moveTo(48, -6)
            c.arc(48, 8, 28, Math.PI + ui * (Math.PI / 6), Math.PI + (ui + 1) * (Math.PI / 6))
            c.closePath()
            c.fill()
          }
          c.strokeStyle = "#181612"; c.lineWidth = 1.4
          c.beginPath(); c.arc(48, 8, 28, Math.PI, 0); c.stroke()
          // Drifting grumpy raincloud + pixel raindrops!
          var clX = 48 + Math.sin(t * 1.4) * 14
          c.fillStyle = "#5c6472"; c.strokeStyle = "#242830"; c.lineWidth = 1.2
          c.beginPath(); c.arc(clX - 10, -28, 8, 0, Math.PI * 2); c.arc(clX, -32, 10, 0, Math.PI * 2); c.arc(clX + 10, -28, 8, 0, Math.PI * 2); c.fill(); c.stroke()
          c.strokeStyle = "#55b8ff"; c.lineWidth = 1.3
          var rDrop = (t * 36) % 16
          for (var rd2 = -1; rd2 <= 1; rd2++) {
            var rxD = clX + rd2 * 9
            var ryD = -20 + ((rDrop + (rd2 + 1) * 5) % 16)
            c.beginPath(); c.moveTo(rxD, ryD); c.lineTo(rxD - 1.5, ryD + 4.5); c.stroke()
          }
        } else if (fishingPole) {
          // Pixel Fishing Rod dangling over the window edge + reeled-up floppy disk!
          var fEl2 = root.activityElapsed
          var reeled = (fEl2 >= 4.0)
          c.strokeStyle = "#7a5230"; c.lineWidth = 2.0
          c.beginPath(); c.moveTo(74, 56); c.lineTo(108, reeled ? 28 : 42); c.stroke()
          var tipFx = 108, tipFy = reeled ? 28 : 42
          var bobY = reeled ? (tipFy + 20) : (tipFy + 46 + Math.sin(t * 5.0) * 3.5)
          c.strokeStyle = dark ? "#d8dce8" : "#22242c"; c.lineWidth = 1.0
          c.beginPath(); c.moveTo(tipFx, tipFy); c.lineTo(tipFx, bobY); c.stroke()
          if (reeled) {
            // Reeled up a tiny classic blue 3.5" floppy disk!!
            c.fillStyle = "#3355cc"; c.strokeStyle = "#101830"; c.lineWidth = 1.2
            c.fillRect(tipFx - 7, bobY, 14, 14); c.strokeRect(tipFx - 7, bobY, 14, 14)
            c.fillStyle = "#d8dce6"; c.fillRect(tipFx - 4, bobY, 8, 5)
          } else {
            // Red-and-white bobber!
            c.fillStyle = "#e03a3e"; c.strokeStyle = "#181612"; c.lineWidth = 1.1
            c.beginPath(); c.arc(tipFx, bobY, 4, Math.PI, 0); c.fill(); c.stroke()
            c.fillStyle = "#ffffff"
            c.beginPath(); c.arc(tipFx, bobY, 4, 0, Math.PI); c.fill(); c.stroke()
          }
        } else if (clippying) {
          // Tiny annoying Clippy cameo beside Max -> gets bonked flying away!
          var clEl = root.activityElapsed
          var cxC = 88, cyC = 48 + Math.sin(t * 6) * 2.5, cRot = 0
          if (clEl >= 2.35) {
            var fly = clEl - 2.35
            cxC = 88 + fly * 115
            cyC = 48 - fly * 40 + fly * fly * 95
            cRot = fly * 14.0
          }
          if (cxC < 136) {
            c.save()
            c.translate(cxC, cyC)
            c.rotate(cRot)
            c.strokeStyle = "#b8bec8"; c.lineWidth = 2.6; c.lineCap = "round"
            c.beginPath()
            c.moveTo(-4, 10); c.lineTo(-4, -8); c.arc(0, -8, 4, Math.PI, 0)
            c.lineTo(4, 11); c.arc(0, 11, 4, 0, Math.PI)
            c.lineTo(-2, -4); c.stroke()
            // Googly Clippy eyes
            c.fillStyle = "#ffffff"; c.strokeStyle = "#181612"; c.lineWidth = 1.0
            c.beginPath(); c.arc(-2, -4, 3, 0, Math.PI * 2); c.arc(3.5, -4, 3, 0, Math.PI * 2); c.fill(); c.stroke()
            c.fillStyle = "#111"; c.fillRect(-3, -4.5, 1.8, 1.8); c.fillRect(2.5, -4.5, 1.8, 1.8)
            c.restore()
          }
        } else if (juggling) {
          // Three colorful 3.5" floppy disks juggled in a lively arc above Max!
          var jCols = ["#3366cc", "#e03a3e", "#fdb827"]
          var jEl2 = root.activityElapsed
          for (var ji2 = 0; ji2 < 3; ji2++) {
            var ph = (t * 2.8 + ji2 * (Math.PI * 2 / 3))
            var jx2 = 48 + Math.sin(ph) * 26
            var jy2 = -4 - Math.abs(Math.cos(ph)) * 22
            if (jEl2 >= 4.2 && ji2 === 0) { jx2 = 48; jy2 = 10 }
            c.save()
            c.translate(jx2, jy2)
            c.rotate(ph * 1.4)
            c.fillStyle = jCols[ji2]; c.strokeStyle = "#181612"; c.lineWidth = 1.1
            c.fillRect(-6, -6, 12, 12); c.strokeRect(-6, -6, 12, 12)
            c.fillStyle = "#e4e6ee"; c.fillRect(-3.5, -6, 7, 4.5)
            c.restore()
          }
        } else if (airplaning) {
          // Crisp pixel paper airplane gliding outward across the canvas!
          var aEl2 = root.activityElapsed
          var pax = 78, pay = 44, pAng2 = -0.25
          if (aEl2 >= 0.95) {
            var fl2 = (aEl2 - 0.95) / 3.4
            pax = 78 + fl2 * 70 - Math.sin(fl2 * Math.PI * 1.5) * 18
            pay = 44 - Math.sin(fl2 * Math.PI) * 54
            pAng2 = -0.45 + fl2 * 0.7
            // Dotted flight trail
            c.strokeStyle = "rgba(255,255,255,0.6)"; c.lineWidth = 1.1
            c.beginPath(); c.moveTo(76, 44); c.quadraticCurveTo(95, 10, pax, pay); c.stroke()
          }
          c.save()
          c.translate(pax, pay)
          c.rotate(pAng2)
          c.fillStyle = "#ffffff"; c.strokeStyle = "#181612"; c.lineWidth = 1.2
          c.beginPath(); c.moveTo(10, 0); c.lineTo(-8, -5); c.lineTo(-5, 0); c.lineTo(-8, 5); c.closePath()
          c.fill(); c.stroke()
          c.restore()
        } else if (ufoing) {
          // Ultra-rare Pixel UFO & glowing green tractor beam!
          var uEl2 = root.activityElapsed
          var uX = 48, uY = -34
          if (uEl2 < 0.8) {
            var inP = uEl2 / 0.8
            uX = -20 + inP * 68
            uY = -44 + inP * 10
          } else if (uEl2 >= 4.2) {
            var outP = (uEl2 - 4.2) / 0.9
            uX = 48 + outP * 110
            uY = -34 - outP * 26
          }
          if (uEl2 >= 1.0 && uEl2 < 4.0) {
            // Glowing green tractor beam trapezoid
            c.fillStyle = "rgba(85, 255, 153, " + (0.24 + Math.sin(t * 14) * 0.06).toFixed(2) + ")"
            c.beginPath()
            c.moveTo(uX - 10, uY + 5); c.lineTo(uX + 10, uY + 5)
            c.lineTo(84, 96); c.lineTo(12, 96); c.closePath()
            c.fill()
          }
          if (uEl2 < 5.1) {
            // Glass dome + metallic saucer body + blinking lights
            c.fillStyle = "#88eeff"; c.strokeStyle = "#181612"; c.lineWidth = 1.2
            c.beginPath(); c.arc(uX, uY - 2, 9, Math.PI, 0); c.fill(); c.stroke()
            c.fillStyle = "#b8c0cc"
            c.beginPath(); c.ellipse(uX - 18, uY - 4, 36, 9); c.fill(); c.stroke()
            var uLCols = ["#ff4466", "#ffee33", "#44ff88", "#33ccff"]
            for (var ul = 0; ul < 4; ul++) {
              c.fillStyle = uLCols[(ul + Math.floor(t * 10)) % uLCols.length]
              c.fillRect(uX - 11 + ul * 7, uY - 0.5, 2.5, 2.5)
            }
          }
        }

        // -------------------------------------------------------------------
        // Floating Accessories above Max's head!
        // -------------------------------------------------------------------
        if (root.thinking) {
          if (thinkingExec) {
            c.fillStyle = "#16261d"; c.strokeStyle = "#55ff99"; c.lineWidth = 1.2
            rr(35, 3, 24, 13, 2); c.fill(); c.stroke()
            c.fillStyle = "#55ff99"; c.font = "bold 9px Monaco"
            c.fillText(">_", 40, 12.5 + Math.sin(t * 10) * 0.8)
          } else if (thinkingEdit) {
            c.fillStyle = "#ffdd33"; c.font = "bold 12px Charcoal"
            c.fillText("✎", 42, 15 + Math.sin(t * 9) * 2)
          } else if (thinkingRead) {
            c.fillStyle = root.theme.highlight; c.font = "bold 12px Charcoal"
            c.fillText("⌕", 43, 15 + Math.sin(t * 7) * 2)
          } else {
            var pulse = 0.7 + 0.3 * Math.sin(t * 10)
            c.fillStyle = "rgba(255, 232, 70, " + (0.38 * pulse) + ")"
            c.beginPath(); c.arc(48, 10, 10, 0, Math.PI * 2); c.fill()
            c.fillStyle = "#ffe846"; c.strokeStyle = "#332a00"; c.lineWidth = 1.3
            c.beginPath(); c.arc(48, 9, 6, 0, Math.PI * 2); c.fill(); c.stroke()
            c.fillStyle = "#888894"; c.fillRect(45.5, 15, 5, 3.5); c.strokeRect(45.5, 15, 5, 3.5)
          }
        } else if (sleeping) {
          var zOff = (t * 14) % 18
          c.fillStyle = dark ? "#d8d8ff" : "#333399"
          c.font = "bold 10px Charcoal"
          c.fillText("Z", 62 + Math.sin(t * 2) * 2, 20 - zOff * 0.7)
          c.font = "bold 8px Charcoal"
          c.fillText("z", 71, 14 - ((zOff + 9) % 18) * 0.6)
        } else if (petted) {
          var hOff = (t * 16) % 14
          c.fillStyle = "#ff4477"
          c.font = "bold 12px Charcoal"
          c.fillText("♥", 30 + Math.sin(t * 6) * 3, 18 - hOff * 0.6)
          c.fillText("♥", 56 + Math.cos(t * 6) * 3, 15 - ((hOff + 7) % 14) * 0.6)
        } else if (act === "celebrate") {
          c.fillStyle = "#ffdd33"
          c.font = "bold 13px Charcoal"
          c.fillText("★", 22, 16 + Math.sin(t * 10) * 3)
          c.fillText("★", 64, 15 + Math.cos(t * 10) * 3)
        } else if (discoing) {
          // Shiny spinning pixel disco ball dangling above Max!
          c.strokeStyle = "#888899"; c.lineWidth = 1.2
          c.beginPath(); c.moveTo(48, -16); c.lineTo(48, -4); c.stroke()
          c.fillStyle = "#d8dce8"; c.strokeStyle = "#22222a"; c.lineWidth = 1.2
          c.beginPath(); c.arc(48, 3, 8.5, 0, Math.PI * 2); c.fill(); c.stroke()
          var spCols = ["#ff4488", "#ffee33", "#33ddff", "#ffffff"]
          for (var spI = 0; spI < 5; spI++) {
            var spX = 42 + ((spI * 3 + Math.floor(t * 14)) % 12)
            var spY = -1 + (spI % 3) * 3.5
            c.fillStyle = spCols[(spI + Math.floor(t * 10)) % spCols.length]
            c.fillRect(spX, spY, 2.5, 2.5)
          }
          // Sparkle rays shooting out!
          c.fillStyle = "#ffee44"; c.font = "bold 10px Charcoal"
          c.fillText("✦", 24 + Math.sin(t * 7) * 4, 10)
          c.fillText("✦", 66 + Math.cos(t * 7) * 4, 12)
        } else if (dogcowing) {
          c.fillStyle = root.theme.highlight
          c.font = "bold 10px Charcoal"
          c.fillText("Moof!", 32 + Math.sin(t * 6) * 2, 13)
        } else if (sadmacing && root.activityElapsed >= 1.85) {
          c.fillStyle = "#61bb46"
          c.font = "bold 10px Charcoal"
          c.fillText("JK!", 60, 14 + Math.sin(t * 10) * 2)
        } else if (dancing || moonwalking || breakdancing || roboting || jamming) {
          var nOff = (t * 18) % 14
          c.fillStyle = root.theme.highlight
          c.font = "bold 12px Charcoal"
          c.fillText("♪", 22 + Math.sin(t * 5) * 3, 18 - nOff * 0.6)
          c.fillText("♫", 64 + Math.cos(t * 5) * 3, 16 - ((nOff + 7) % 14) * 0.6)
        } else if (sniffing) {
          // Green stink squiggles drifting from full Trash!
          c.strokeStyle = "#66cc44"; c.lineWidth = 1.5
          var sOff = (t * 12) % 8
          for (var wi = 0; wi < 2; wi++) {
            var wx = 78 + wi * 7
            c.beginPath()
            c.moveTo(wx, 44 - sOff); c.quadraticCurveTo(wx + 3, 38 - sOff, wx, 32 - sOff)
            c.stroke()
          }
        } else if (dizzy) {
          // Orbiting dizzy stars above Max's head!
          c.fillStyle = "#ffdd33"
          c.font = "bold 11px Charcoal"
          for (var si = 0; si < 3; si++) {
            var sa = t * 5.2 + si * (Math.PI * 2 / 3)
            var stx = 44 + Math.cos(sa) * 20
            var sty = 14 + Math.sin(sa) * 4.5
            c.fillText("★", stx, sty)
          }
        } else if (dysenterying) {
          // Cute tiny pixel ghost floating upward with a golden halo!
          var gFloat = (t * 10) % 14
          var gy = 14 - gFloat * 0.85
          var gx = 48 + Math.sin(t * 4.5) * 3.5
          var gAlpha = Math.max(0.2, 1.0 - (gFloat / 14.0) * 0.75)
          c.save()
          c.globalAlpha = gAlpha
          c.strokeStyle = "#ffdd33"; c.lineWidth = 1.3
          c.beginPath(); c.ellipse(gx - 4.5, gy - 9.5, 9, 3); c.stroke()
          c.fillStyle = "#f4f6ff"; c.strokeStyle = "#22242c"; c.lineWidth = 1.1
          c.beginPath()
          c.arc(gx, gy - 2, 5.5, Math.PI, 0)
          c.lineTo(gx + 5.5, gy + 5)
          c.lineTo(gx + 2.5, gy + 3)
          c.lineTo(gx, gy + 5)
          c.lineTo(gx - 2.5, gy + 3)
          c.lineTo(gx - 5.5, gy + 5)
          c.closePath()
          c.fill(); c.stroke()
          c.fillStyle = "#181820"
          c.fillRect(gx - 2.8, gy - 3, 1.6, 1.6)
          c.fillRect(gx + 1.2, gy - 3, 1.6, 1.6)
          c.restore()
        } else if (bsoding && root.activityElapsed >= 2.4) {
          c.fillStyle = "#61bb46"; c.font = "bold 10px Charcoal"
          c.fillText("Nope!", 52, 14 + Math.sin(t * 10) * 2)
        } else if (beachballing && root.activityElapsed >= 2.95) {
          c.fillStyle = root.theme.highlight; c.font = "bold 10px Charcoal"
          c.fillText("Whew!", 50, 14 + Math.sin(t * 8) * 1.5)
        } else if (dvding && root.activityElapsed >= 4.15) {
          c.fillStyle = "#ffdd33"; c.font = "bold 10px Charcoal"
          c.fillText("CORNER!!", 22, 13 + Math.sin(t * 14) * 2)
        } else if (dialuping) {
          c.fillStyle = "#55ff99"; c.font = "bold 9px Monaco"
          c.fillText("BZZT )))", 26, 14 + Math.sin(t * 20) * 1.5)
        } else if (wagoning) {
          c.fillStyle = "#8ef5b4"; c.font = "bold 9px Monaco"
          c.fillText("Ford it?", 26, 14)
        } else if (sneezing) {
          c.fillStyle = root.activityElapsed >= 1.55 ? "#e03a3e" : root.theme.highlight
          c.font = "bold 10px Charcoal"
          c.fillText(root.activityElapsed >= 1.55 ? "ACHOO!" : "Ah…", 52, 14)
        } else if (ufoing && root.activityElapsed >= 4.35) {
          c.fillStyle = root.theme.highlight; c.font = "bold 14px Charcoal"
          c.fillText("?", 64, 15 + Math.sin(t * 8) * 1.5)
        } else if (coyoting && root.activityElapsed >= 0.42) {
          if (root.activityElapsed < 0.85) {
            // Looking down: curious '?'
            c.fillStyle = root.theme.highlight
            c.font = "bold 14px Charcoal"
            c.fillText("?", 64, 15 + Math.sin(t * 10) * 1.5)
          } else {
            // Classic Looney Tunes cardboard 'YIKES!' sign on a stick!
            c.fillStyle = "#7a5230"; c.fillRect(46.5, 11, 3, 12)
            c.fillStyle = "#fff8dc"; c.strokeStyle = "#181612"; c.lineWidth = 1.4
            rr(22, -4, 52, 16, 2); c.fill(); c.stroke()
            c.fillStyle = "#d93025"; c.font = "bold 10px Charcoal"
            c.fillText("YIKES!", 29, 8)
          }
        } else if (curious) {
          c.fillStyle = root.theme.highlight
          c.font = "bold 13px Charcoal"
          c.fillText("?", 66, 16 + Math.sin(t * 6) * 1.5)
        }

        c.restore()
      }
    }

      MouseArea {
        id: maxMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.draggingMax ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        property real pressScreenX: 0
        property real pressScreenY: 0
        property real grabOffsetX: 48
        property real grabOffsetY: 36
        property bool movedEnough: false
        property var dragSamples: []

        // Petting / tickling gesture detector (rapid horizontal wiggles over Max!)
        property real lastHoverX: -1
        property int lastHoverDir: 0
        property int petWiggles: 0
        property double lastPetMs: 0

        function screenPt(mouse) {
          return maxMouse.mapToItem(maxWin.contentItem, mouse.x, mouse.y)
        }

        function releaseDrag(doThrow) {
          var now = Date.now()
          var vx = 0, vy = 0
          if (doThrow && dragSamples.length >= 2) {
            var last = dragSamples[dragSamples.length - 1]
            // Only apply toss momentum if pointer was moving right up to release
            if (now - last.t < 85) {
              var first = dragSamples[0]
              for (var i = dragSamples.length - 2; i >= 0; i--) {
                first = dragSamples[i]
                if (last.t - first.t >= 45) break
              }
              var dtSec = Math.max(0.016, (last.t - first.t) / 1000.0)
              vx = Math.max(-1700, Math.min(1700, (last.x - first.x) / dtSec))
              vy = Math.max(-1200, Math.min(1500, -(last.y - first.y) / dtSec))
            }
          }
          dragSamples = []
          movedEnough = false
          root.draggingMax = false
          root.dragTilt = 0
          root.velX = vx
          root.velY = vy
          root.airborne = true
          var speed = Math.hypot(vx, vy)
          if (speed > 240) {
            root.tossed = true
            root.wasHardToss = (speed > 480)
            root.spinVel = (Math.abs(vx) > 360) ? Math.max(-14.0, Math.min(14.0, vx * 0.014)) : 0
            if (Math.abs(vx) > 35) root.facing = vx >= 0 ? 1 : -1
            root.setActivity("idle", 2.5)
            root.theme.playSound("menu-click", "0.26")
          } else {
            root.tossed = false
            root.wasHardToss = false
            root.spinVel = 0
            root.spinAngle = 0
            root.setActivity("idle", 2.5)
            root.theme.playSound("menu-click", "0.20")
          }
        }

        onPressed: function(mouse) {
          if (mouse.button !== Qt.LeftButton) return
          var pt = screenPt(mouse)
          pressScreenX = pt.x
          pressScreenY = pt.y
          grabOffsetX = mouse.x
          grabOffsetY = mouse.y
          movedEnough = false
          dragSamples = [{ x: pt.x, y: pt.y, t: Date.now() }]
        }
        onPositionChanged: function(mouse) {
          if (mouse.buttons & Qt.LeftButton) {
            var pt = screenPt(mouse)
            var now = Date.now()
            if (!movedEnough && Math.hypot(pt.x - pressScreenX, pt.y - pressScreenY) > 6) {
              movedEnough = true
              root.draggingMax = true
              root.balloonOpen = false
              root.airborne = false
              root.tossed = false
              root.wasHardToss = false
              root.coyoteFalling = false
              root.descentMode = ""
              root.pendingDescentMode = ""
              root.velX = 0
              root.velY = 0
              root.spinAngle = 0
              root.spinVel = 0
              root.flightMode = ""
              root.flightTilt = 0
              root.targetRoofId = ""
              root.theme.playSound("windowshade-up", "0.18")
            }
            if (movedEnough) {
              var winH = maxWin.height > 0 ? maxWin.height : root.screenH
              var prevX = root.maxX
              root.maxX = Math.max(root.minX, Math.min(root.maxAllowedX, pt.x - grabOffsetX))
              root.maxY = Math.max(root.groundY, Math.min(root.maxAllowedY, winH - (pt.y - grabOffsetY) - maxBox.height))
              root.targetX = root.maxX

              // Pendulum swing tilt responsive to horizontal hand motion
              var stepDx = root.maxX - prevX
              if (Math.abs(stepDx) > 0.5) {
                root.dragTilt = Math.max(-0.42, Math.min(0.42, root.dragTilt * 0.65 - stepDx * 0.018))
              }

              dragSamples.push({ x: pt.x, y: pt.y, t: now })
              while (dragSamples.length > 2 && now - dragSamples[0].t > 110) {
                dragSamples.shift()
              }
            }
            return
          }

          // Hover petting detection (wiggle pointer back & forth across Max's head!)
          if (!root.balloonOpen && !root.thinking && mouse.y < 68) {
            var nowH = Date.now()
            if (nowH - lastPetMs > 1100) petWiggles = 0
            if (lastHoverX >= 0) {
              var hdx = mouse.x - lastHoverX
              if (Math.abs(hdx) > 6) {
                var dir = hdx > 0 ? 1 : -1
                if (lastHoverDir !== 0 && dir !== lastHoverDir) {
                  petWiggles += 1
                  lastPetMs = nowH
                  if (petWiggles >= 4 && root.activity !== "petted") {
                    petWiggles = 0
                    root.setActivity("petted", 3.0)
                    root.theme.playSound("menu-click", "0.24")
                  }
                }
                lastHoverDir = dir
                lastHoverX = mouse.x
              }
            } else {
              lastHoverX = mouse.x
            }
          }
        }
        onReleased: function(mouse) {
          if (mouse.button === Qt.RightButton) {
            root.theme.playSound("menu-click", "0.28")
            maxMenu.open = true
            return
          }
          if (movedEnough) {
            releaseDrag(true)
            return
          }
          dragSamples = []
          if (mouse.button === Qt.LeftButton) {
            root.theme.playSound("menu-click", "0.32")
            root.balloonOpen = !root.balloonOpen
          }
        }
        onCanceled: {
          if (movedEnough || root.draggingMax) releaseDrag(false)
          else dragSamples = []
        }
      }
    }

    MenuCard {
      id: maxMenu
      anchorItem: maxBox
      theme: root.theme
      items: [
        { label: root.balloonOpen ? "Close Speech Balloon" : "Ask Max…", action: "toggle" },
        { label: "Open Full Chat Window", action: "window" },
        { label: "Open Agent Terminal (" + root.agentName + ")", action: "terminal" },
        { sep: true },
        { label: "Jump onto a Window!", action: "roof", disabled: root.windowRoofs.length === 0 },
        { label: "Jump onto the Dock!", action: "dock" },
        { label: "Dance!", action: "dance" },
        { label: "CRT Screen Gag!", action: "screengag" },
        { label: "Do a Trick!", action: "trick" },
        { label: "Easter Egg!", action: "easteregg" },
        { label: "Float Down! (Parachute / Umbrella)", action: "floatdown" },
        { sep: true },
        { label: "Fly: Jetpack Crash!", action: "fly_jetpack" },
        { label: "Fly: Helicopter Props", action: "fly_helicopter" },
        { label: "Fly: Rocket Booster!", action: "fly_rocket" },
        { label: "Fly: Helium Balloons", action: "fly_balloons" },
        { sep: true },
        { label: "Wander Freely", action: "wander", checked: root.wanderEnabled },
        { sep: true },
        { label: "Hide Max", action: "hide" }
      ]
      onPicked: function(item) {
        maxMenu.open = false
        if (item.action === "toggle") root.balloonOpen = !root.balloonOpen
        else if (item.action === "window") root.expandToWindow()
        else if (item.action === "terminal") maxClient.openInTerminal()
        else if (item.action === "roof") {
          root.theme.playSound("menu-click", "0.28")
          root.jumpToWindowRoof()
        }
        else if (item.action === "dock") {
          root.theme.playSound("menu-click", "0.28")
          root.jumpToDock()
        }
        else if (item.action === "dance") root.doDance()
        else if (item.action === "screengag") root.doScreenGag()
        else if (item.action === "trick") root.doTrick()
        else if (item.action === "easteregg") root.doEasterEgg()
        else if (item.action === "floatdown") root.doFloatDown()
        else if (item.action === "fly_jetpack") root.startFlight("jetpack")
        else if (item.action === "fly_helicopter") root.startFlight("helicopter")
        else if (item.action === "fly_rocket") root.startFlight("rocket")
        else if (item.action === "fly_balloons") root.startFlight("balloons")
        else if (item.action === "wander") {
          root.wanderEnabled = !root.wanderEnabled
          if (!root.wanderEnabled && root.activity === "walk") root.setActivity("idle", 5.0)
        }
        else if (item.action === "hide") {
          root.balloonOpen = false
          Quickshell.execDetached([root.pluginDir ? (root.pluginDir + "/bin/mac-max-toggle") : (root.homeDir + "/.local/bin/mac-max-toggle")])
        }
      }
      onDismissed: maxMenu.open = false
    }

    HyprlandFocusGrab {
      active: maxMenu.open
      windows: [maxMenu, maxWin]
      onCleared: maxMenu.open = false
    }
  }

  // =========================================================================
  // 2. Modernized Classic Speech Balloon UI (tracks Max everywhere!)
  // =========================================================================
  PanelWindow {
    id: balloonWin
    visible: root.balloonOpen && root.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "mac-max-balloon"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.balloonOpen
      ? (root.focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
      : WlrKeyboardFocus.None

    property string copiedCodeKey: ""
    readonly property string bodyFont: "Inter"
    readonly property string codeFont: "JetBrainsMono NF"

    readonly property real balloonW: Math.min(488, root.screenW - 28)
    readonly property real balloonH: Math.min(560, balloonCol.implicitHeight + 42)
    readonly property real clampedLeft: Math.max(12, Math.min(root.screenW - balloonW - 12, root.maxX - 36))
    // Clamp vertically so balloon never clips under the top menu bar even if Max is on a high window roof!
    readonly property real clampedBottom: Math.max(24, Math.min(root.screenH - balloonH - 32, root.maxY + 106))
    readonly property real tailX: Math.max(20, Math.min(balloonW - 48, (root.maxX + 38) - clampedLeft))

    anchors {
      bottom: true
      left: true
    }
    margins {
      bottom: Math.round(clampedBottom)
      left: Math.round(clampedLeft)
    }

    // Authentic Mac OS 8 Office 98 warm paper palette (always light classic Mac OS 8 aesthetic!)
    readonly property color paperBg: "#fdf9d6"
    readonly property color surfaceBg: "#fffef8"
    readonly property color userBubbleBg: "#eef0fb"
    readonly property color asstCardBg: "#faf7e6"
    readonly property color codeBg: "#f3f4f7"
    readonly property color codeHdrBg: "#e2e4ea"
    readonly property color paperFg: "#181814"
    readonly property color paperMuted: "#5e5a46"
    readonly property color paperBorder: "#181612"
    readonly property color softBorder: "#cfc79e"
    readonly property color platBtnBg: "#dddddd"
    readonly property color platBevelTop: "#ffffff"
    readonly property color platBevelBot: "#9a9a9a"

    implicitWidth: balloonW
    implicitHeight: balloonH

    Timer {
      id: balloonCopyTimer
      interval: 1400
      repeat: false
      onTriggered: balloonWin.copiedCodeKey = ""
    }

    Connections {
      target: maxClient
      function onScrollNeeded() {
        if (root.balloonOpen) balloonScrollDelay.restart()
      }
    }

    Timer {
      id: balloonScrollDelay
      interval: 25
      repeat: false
      onTriggered: {
        if (answerFlick.contentHeight > answerFlick.height) {
          answerFlick.contentY = answerFlick.contentHeight - answerFlick.height
        }
      }
    }

    Item {
      anchors.fill: parent

      // Classic Mac OS 8 crisp drop shadow
      Rectangle {
        x: 3; y: 3
        width: parent.width - 4
        height: parent.height - 15
        radius: 7
        color: Qt.rgba(0, 0, 0, 0.30)
      }

      Rectangle {
        id: card
        x: 0; y: 0
        width: parent.width - 4
        height: parent.height - 15
        radius: 7
        color: balloonWin.paperBg
        border.width: 1.5
        border.color: balloonWin.paperBorder

        DropArea {
          anchors.fill: parent
          onDropped: function(drop) {
            if (drop.hasUrls) {
              for (var i = 0; i < drop.urls.length; i++) {
                maxClient.addAttachmentPath(String(drop.urls[i]))
              }
              root.theme.playSound("menu-click", "0.24")
            }
          }
        }

        Column {
          id: balloonCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: 14
          spacing: 10

          // Header Bar
          Row {
            width: parent.width
            spacing: 7

            Text {
              id: titleText
              text: root.thinking
                ? "Max is working…"
                : (root.activity === "dysentery" ? "Max has died of dysentery." : "Max")
              textFormat: Text.PlainText
              font.family: root.theme.font
              font.pixelSize: 14
              font.bold: true
              color: balloonWin.paperFg
              anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
              id: agentBadge
              anchors.verticalCenter: parent.verticalCenter
              width: agentTag.implicitWidth + 12
              height: 19
              radius: 4
              color: root.theme.highlight

              Text {
                id: agentTag
                anchors.centerIn: parent
                text: root.agentName
                textFormat: Text.PlainText
                font.family: balloonWin.codeFont
                font.pixelSize: 10
                font.bold: true
                color: "#ffffff"
              }
            }

            Item { width: Math.max(2, parent.width - titleText.implicitWidth - agentBadge.width - 24 - 24 - 21); height: 1 }

            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: 22; height: 22; radius: 2
              color: expMouse.pressed ? root.theme.highlight : balloonWin.platBtnBg
              border.width: 1
              border.color: balloonWin.paperBorder
              Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1; height: 1; color: balloonWin.platBevelTop; visible: !expMouse.pressed }
              Text {
                anchors.centerIn: parent
                text: "⤢"
                textFormat: Text.PlainText
                font.pixelSize: 11
                font.bold: true
                color: expMouse.pressed ? "#ffffff" : balloonWin.paperFg
              }
              MouseArea {
                id: expMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expandToWindow()
              }
            }

            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: 22; height: 22; radius: 2
              color: closeMouse.pressed ? root.theme.highlight : balloonWin.platBtnBg
              border.width: 1
              border.color: balloonWin.paperBorder
              Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1; height: 1; color: balloonWin.platBevelTop; visible: !closeMouse.pressed }
              Text {
                anchors.centerIn: parent
                text: "×"
                textFormat: Text.PlainText
                font.pixelSize: 13
                font.bold: true
                color: closeMouse.pressed ? "#ffffff" : balloonWin.paperFg
              }
              MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.theme.playSound("menu-click", "0.28")
                  root.balloonOpen = false
                }
              }
            }
          }

          Rectangle {
            width: parent.width
            height: 1
            color: balloonWin.softBorder
          }

          // Quick Prompts Empty State
          Column {
            visible: maxClient.messages.length === 0 && maxClient.liveMessage === null && !root.thinking
            width: parent.width
            spacing: 6

            Text {
              text: "What can I help you with?"
              textFormat: Text.PlainText
              font.family: balloonWin.bodyFont
              font.pixelSize: 13
              color: balloonWin.paperMuted
              wrapMode: Text.WordWrap
              width: parent.width
            }

            Repeater {
              model: [
                { label: "Open full Max chat window", kind: "window", icon: "⤢" },
                { label: "Check system health (RAM, disk, uptime)", kind: "ask", icon: "⚡", prompt: "Give me a quick 4-line summary of this machine's RAM, disk usage, and uptime." },
                { label: "What shortcuts & Mac features do I have?", kind: "ask", icon: "⌘", prompt: "List my key Mac OS 8 desktop features and shortcuts briefly in 5 bullets." }
              ]
              delegate: Rectangle {
                required property var modelData
                width: balloonCol.width
                height: 30
                radius: 6
                color: optMouse.containsMouse ? root.theme.highlight : balloonWin.surfaceBg
                border.width: 1
                border.color: optMouse.containsMouse ? root.theme.highlight : balloonWin.softBorder

                Row {
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.left: parent.left
                  anchors.leftMargin: 10
                  spacing: 8

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.icon
                    textFormat: Text.PlainText
                    font.pixelSize: 11
                    color: optMouse.containsMouse ? "#ffffff" : root.theme.highlight
                  }

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    textFormat: Text.PlainText
                    font.family: balloonWin.bodyFont
                    font.pixelSize: 13
                    color: optMouse.containsMouse ? "#ffffff" : balloonWin.paperFg
                  }
                }

                MouseArea {
                  id: optMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (modelData.kind === "window") root.expandToWindow()
                    else if (modelData.kind === "terminal") root.submitPrompt("", true)
                    else root.submitPrompt(modelData.prompt, false)
                  }
                }
              }
            }
          }

          // Modern Readable Chat Message Viewport
          Rectangle {
            visible: maxClient.messages.length > 0 || maxClient.liveMessage !== null || root.thinking
            width: parent.width
            height: Math.min(320, Math.max(82, msgFeedCol.implicitHeight + 22))
            radius: 8
            color: balloonWin.surfaceBg
            border.width: 1
            border.color: balloonWin.softBorder

            Flickable {
              id: answerFlick
              anchors.fill: parent
              anchors.margins: 10
              contentWidth: width
              contentHeight: msgFeedCol.implicitHeight
              clip: true
              boundsBehavior: Flickable.StopAtBounds
              ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

              Column {
                id: msgFeedCol
                width: answerFlick.width - 6
                spacing: 10

                Repeater {
                  model: root.balloonOpen ? maxClient.messages.slice(-8) : []
                  delegate: Rectangle {
                    id: bMsg
                    required property var modelData
                    required property int index
                    readonly property bool isUser: modelData.role === "user"
                    readonly property bool isError: modelData.role === "error"
                    readonly property bool isStreaming: false

                    width: msgFeedCol.width
                    implicitHeight: bMsgCol.implicitHeight + 16
                    radius: 7
                    color: isError ? "#16261d"
                      : isUser ? balloonWin.userBubbleBg
                      : balloonWin.asstCardBg
                    border.width: 1
                    border.color: isError ? "#8ef5b4"
                      : isUser ? Qt.rgba(root.theme.highlight.r, root.theme.highlight.g, root.theme.highlight.b, 0.35)
                      : balloonWin.softBorder

                    Column {
                      id: bMsgCol
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.top: parent.top
                      anchors.margins: 9
                      spacing: 6

                      // Subtle Role label
                      Row {
                        width: parent.width
                        spacing: 6
                        Text {
                          text: isError ? "☠  Max has died of dysentery"
                            : isUser ? "You"
                            : "Max"
                          textFormat: Text.PlainText
                          font.family: isError ? balloonWin.codeFont : balloonWin.bodyFont
                          font.pixelSize: 11
                          font.bold: true
                          color: isError ? "#8ef5b4" : (isUser ? root.theme.highlight : balloonWin.paperMuted)
                        }
                        Text {
                          visible: isStreaming
                          text: "· thinking…"
                          textFormat: Text.PlainText
                          font.family: balloonWin.bodyFont
                          font.pixelSize: 11
                          color: balloonWin.paperMuted
                        }
                      }

                      // Structured Markdown Blocks (readable Inter prose + Copyable code cards)
                      Repeater {
                        model: (modelData.blocks && modelData.blocks.length > 0) ? modelData.blocks : []
                        delegate: Column {
                          id: bBlk
                          required property var modelData
                          required property int index
                          width: bMsgCol.width
                          spacing: 4

                          Text {
                            visible: modelData.type === "heading"
                            width: parent.width
                            wrapMode: Text.WordWrap
                            textFormat: Text.PlainText
                            text: modelData.text || ""
                            font.family: balloonWin.bodyFont
                            font.bold: true
                            font.pixelSize: modelData.level === 1 ? 15 : 14
                            lineHeight: 1.3
                            color: bMsg.isError ? "#8ef5b4" : balloonWin.paperFg
                          }

                          TextEdit {
                            visible: modelData.type === "paragraph"
                            width: parent.width
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WordWrap
                            textFormat: TextEdit.PlainText
                            text: modelData.text || ""
                            font.family: balloonWin.bodyFont
                            font.pixelSize: 13
                            color: bMsg.isError ? "#d8ffe8" : balloonWin.paperFg
                            selectionColor: root.theme.highlight
                            selectedTextColor: "#ffffff"
                          }

                          Column {
                            visible: modelData.type === "list"
                            width: parent.width
                            spacing: 4
                            Repeater {
                              model: modelData.items || []
                              delegate: Row {
                                required property string modelData
                                required property int index
                                width: parent.width
                                spacing: 7
                                Text {
                                  text: bBlk.modelData.ordered ? ((index + 1) + ".") : "•"
                                  textFormat: Text.PlainText
                                  font.family: balloonWin.bodyFont
                                  font.pixelSize: 13
                                  font.bold: true
                                  color: bMsg.isError ? "#8ef5b4" : root.theme.highlight
                                }
                                TextEdit {
                                  width: parent.width - 20
                                  readOnly: true
                                  selectByMouse: true
                                  wrapMode: TextEdit.WordWrap
                                  textFormat: TextEdit.PlainText
                                  text: modelData
                                  font.family: balloonWin.bodyFont
                                  font.pixelSize: 13
                                  color: bMsg.isError ? "#d8ffe8" : balloonWin.paperFg
                                  selectionColor: root.theme.highlight
                                  selectedTextColor: "#ffffff"
                                }
                              }
                            }
                          }

                          Rectangle {
                            visible: modelData.type === "quote"
                            width: parent.width
                            implicitHeight: bqTxt.implicitHeight + 8
                            radius: 3
                            color: "#f2f0e4"
                            Rectangle {
                              anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                              width: 3; radius: 1.5; color: root.theme.highlight
                            }
                            Text {
                              id: bqTxt
                              anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                              anchors.leftMargin: 10; anchors.rightMargin: 6; anchors.topMargin: 4
                              wrapMode: Text.WordWrap
                              textFormat: Text.PlainText
                              text: modelData.text || ""
                              font.family: balloonWin.bodyFont
                              font.pixelSize: 12
                              font.italic: true
                              lineHeight: 1.35
                              color: balloonWin.paperMuted
                            }
                          }

                          // Clean Code Block with Copy Button
                          Rectangle {
                            visible: modelData.type === "code"
                            width: parent.width
                            implicitHeight: bCodeCol.implicitHeight
                            radius: 5
                            color: balloonWin.codeBg
                            border.width: 1
                            border.color: balloonWin.softBorder

                            Column {
                              id: bCodeCol
                              width: parent.width

                              Rectangle {
                                width: parent.width
                                height: 22
                                color: balloonWin.codeHdrBg
                                radius: 5
                                Text {
                                  anchors.verticalCenter: parent.verticalCenter
                                  anchors.left: parent.left; anchors.leftMargin: 8
                                  text: modelData.lang || "code"
                                  textFormat: Text.PlainText
                                  font.family: balloonWin.codeFont
                                  font.pixelSize: 10
                                  color: balloonWin.paperMuted
                                }
                                Rectangle {
                                  readonly property string cKey: bMsg.modelData.id + ":" + bBlk.index
                                  anchors.verticalCenter: parent.verticalCenter
                                  anchors.right: parent.right; anchors.rightMargin: 6
                                  width: bCopyLbl.implicitWidth + 10
                                  height: 16; radius: 3
                                  color: bCopyMouse.pressed ? root.theme.highlight : balloonWin.surfaceBg
                                  border.width: 1; border.color: balloonWin.softBorder
                                  Text {
                                    id: bCopyLbl
                                    anchors.centerIn: parent
                                    text: balloonWin.copiedCodeKey === parent.cKey ? "Copied!" : "Copy"
                                    textFormat: Text.PlainText
                                    font.family: balloonWin.bodyFont
                                    font.pixelSize: 10
                                    color: bCopyMouse.pressed ? "#ffffff" : balloonWin.paperFg
                                  }
                                  MouseArea {
                                    id: bCopyMouse
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                      maxClient.copyText(modelData.code || "")
                                      balloonWin.copiedCodeKey = parent.cKey
                                      balloonCopyTimer.restart()
                                      root.theme.playSound("menu-click", "0.22")
                                    }
                                  }
                                }
                              }

                              Flickable {
                                width: parent.width
                                height: Math.min(180, bCodeTxt.implicitHeight + 14)
                                contentWidth: Math.max(width, bCodeTxt.implicitWidth + 16)
                                contentHeight: bCodeTxt.implicitHeight + 14
                                clip: true
                                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

                                Text {
                                  id: bCodeTxt
                                  x: 8; y: 6
                                  textFormat: Text.StyledText
                                  text: bMsg.isError ? (modelData.dark_html || "") : (modelData.light_html || "")
                                  font.family: balloonWin.codeFont
                                  font.pixelSize: 12
                                  color: bMsg.isError ? "#e6edf3" : "#181a1f"
                                }
                              }
                            }
                          }

                          Rectangle {
                            visible: modelData.type === "hr"
                            width: parent.width; height: 1
                            color: balloonWin.softBorder
                          }
                        }
                      }

                      // Streaming plain-text fallback before first block flush
                      TextEdit {
                        visible: (!modelData.blocks || modelData.blocks.length === 0) && (modelData.content_md || "").length > 0
                        width: parent.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.WordWrap
                        textFormat: TextEdit.PlainText
                        text: modelData.content_md || ""
                        font.family: balloonWin.bodyFont
                        font.pixelSize: 13
                        color: isError ? "#d8ffe8" : balloonWin.paperFg
                      }

                      // Quick Retry + Terminal buttons on error
                      Row {
                        visible: isError
                        spacing: 6
                        Rectangle {
                          width: 54; height: 22; radius: 4
                          color: rtyMouse.pressed ? root.theme.highlight : "#253b2e"
                          border.width: 1; border.color: "#8ef5b4"
                          Text {
                            anchors.centerIn: parent
                            text: "Retry"
                            textFormat: Text.PlainText
                            font.family: balloonWin.bodyFont
                            font.pixelSize: 11
                            color: "#d8ffe8"
                          }
                          MouseArea {
                            id: rtyMouse
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: maxClient.retryLast()
                          }
                        }
                        Rectangle {
                          width: 108; height: 22; radius: 4
                          color: errTermMouse.pressed ? root.theme.highlight : "#253b2e"
                          border.width: 1; border.color: "#8ef5b4"
                          Text {
                            anchors.centerIn: parent
                            text: "Open Terminal"
                            textFormat: Text.PlainText
                            font.family: balloonWin.bodyFont
                            font.pixelSize: 11
                            color: "#d8ffe8"
                          }
                          MouseArea {
                            id: errTermMouse
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: maxClient.openInTerminal()
                          }
                        }
                      }
                    }
                  }
                }

                // Live streaming message card (updates in-place without rebuilding history)
                Rectangle {
                  visible: root.balloonOpen && maxClient.liveMessage !== null
                  width: msgFeedCol.width
                  implicitHeight: liveBCol.implicitHeight + 16
                  radius: 7
                  color: balloonWin.asstCardBg
                  border.width: 1
                  border.color: balloonWin.softBorder

                  Column {
                    id: liveBCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 9
                    spacing: 6

                    Row {
                      width: parent.width
                      spacing: 6
                      Text {
                        text: "Max"
                        textFormat: Text.PlainText
                        font.family: balloonWin.bodyFont
                        font.pixelSize: 11
                        font.bold: true
                        color: balloonWin.paperMuted
                      }
                      Text {
                        text: "· thinking…"
                        textFormat: Text.PlainText
                        font.family: balloonWin.bodyFont
                        font.pixelSize: 11
                        color: balloonWin.paperMuted
                      }
                    }

                    TextEdit {
                      visible: !!(maxClient.liveMessage && (maxClient.liveMessage.content_md || "").length > 0)
                      width: parent.width
                      readOnly: true
                      selectByMouse: true
                      wrapMode: TextEdit.WordWrap
                      textFormat: TextEdit.PlainText
                      text: (maxClient.liveMessage && maxClient.liveMessage.content_md) ? maxClient.liveMessage.content_md : ""
                      font.family: balloonWin.bodyFont
                      font.pixelSize: 13
                      color: balloonWin.paperFg
                    }
                  }
                }
              }
            }
          }

          // Minimal live tool status pill
          Rectangle {
            visible: root.thinking && maxClient.liveToolStatus.length > 0
            width: parent.width
            height: 24
            radius: 3
            color: "#f3edc4"
            border.width: 1
            border.color: balloonWin.softBorder
            Text {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: 8
              anchors.rightMargin: 8
              elide: Text.ElideRight
              text: "⚙ " + maxClient.liveToolStatus
              textFormat: Text.PlainText
              font.family: balloonWin.codeFont
              font.pixelSize: 11
              color: balloonWin.paperMuted
            }
          }

          // Plan Approve bar inside speech balloon if a plan turn finished
          Rectangle {
            visible: !root.thinking && maxClient.planReadyToApprove
            width: parent.width
            height: 30
            radius: 3
            color: "#eaf7ec"
            border.width: 1
            border.color: "#46b850"
            Row {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "📐 Plan ready"
                textFormat: Text.PlainText
                font.family: balloonWin.bodyFont
                font.pixelSize: 12
                font.bold: true
                color: balloonWin.paperFg
              }
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: appLbl.implicitWidth + 16; height: 22; radius: 4
                color: appMouse.pressed ? root.theme.highlight : "#2e8b47"
                Text {
                  id: appLbl
                  anchors.centerIn: parent
                  text: "✓ Approve & Execute"
                  textFormat: Text.PlainText
                  font.family: balloonWin.bodyFont
                  font.pixelSize: 11
                  font.bold: true
                  color: "#ffffff"
                }
                MouseArea {
                  id: appMouse
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.theme.playSound("menu-click", "0.26")
                    maxClient.approvePlan()
                  }
                }
              }
            }
          }

          // Pending attachment chips in balloon
          Flow {
            visible: maxClient.pendingAttachments.length > 0
            width: parent.width
            spacing: 5
            Repeater {
              model: maxClient.pendingAttachments
              delegate: Rectangle {
                required property var modelData
                width: bAttRow.implicitWidth + 10
                height: 20; radius: 4
                color: balloonWin.userBubbleBg
                border.width: 1; border.color: root.theme.highlight
                Row {
                  id: bAttRow
                  anchors.centerIn: parent
                  spacing: 4
                  Text {
                    text: (modelData.is_image ? "🖼 " : "📎 ") + (modelData.name || "file")
                    textFormat: Text.PlainText
                    font.family: balloonWin.codeFont
                    font.pixelSize: 10
                    color: balloonWin.paperFg
                  }
                  Text {
                    text: "×"
                    textFormat: Text.PlainText
                    font.pixelSize: 11
                    color: balloonWin.paperMuted
                    MouseArea {
                      anchors.fill: parent
                      anchors.margins: -3
                      cursorShape: Qt.PointingHandCursor
                      onClicked: maxClient.removeAttachment(modelData.id)
                    }
                  }
                }
              }
            }
          }

          // Comfortable Auto-Growing Multi-Line Composer
          Rectangle {
            width: parent.width
            height: Math.min(96, Math.max(38, promptInput.implicitHeight + 12))
            radius: 7
            color: balloonWin.surfaceBg
            border.width: 1.2
            border.color: promptInput.activeFocus ? root.theme.highlight : balloonWin.softBorder

            Flickable {
              anchors.fill: parent
              anchors.margins: 4
              contentWidth: width
              contentHeight: promptInput.implicitHeight
              clip: true

              TextArea {
                id: promptInput
                width: parent.width
                text: maxClient.draftText
                onTextChanged: {
                  if (maxClient.draftText !== text) maxClient.draftText = text
                }
                wrapMode: TextArea.Wrap
                font.family: balloonWin.bodyFont
                font.pixelSize: 13
                color: balloonWin.paperFg
                selectionColor: root.theme.highlight
                selectedTextColor: "#ffffff"
                background: null
                padding: 4

                Text {
                  visible: promptInput.text.length === 0
                  x: 5; y: 5
                  text: "Ask " + root.agentName + "…  (Enter to send, Shift+Enter newline)"
                  textFormat: Text.PlainText
                  font.family: balloonWin.bodyFont
                  font.pixelSize: 12
                  color: balloonWin.paperMuted
                }

                Keys.onPressed: function(ev) {
                  if (ev.key === Qt.Key_Escape) {
                    ev.accepted = true
                    if (root.thinking) root.cancelAsk()
                    else root.balloonOpen = false
                  } else if (ev.key === Qt.Key_V && (ev.modifiers & Qt.ControlModifier)) {
                    maxClient.pasteClipboardImage()
                  } else if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && !(ev.modifiers & Qt.ShiftModifier)) {
                    ev.accepted = true
                    if (!root.thinking) root.submitPrompt(promptInput.text, false)
                  }
                }
              }
            }
          }

          // Classic Mac OS 8 Platinum Footer Bar
          Row {
            width: parent.width
            spacing: 6

            // Plan toggle button (Platinum beveled)
            Rectangle {
              width: 52; height: 24; radius: 2
              anchors.verticalCenter: parent.verticalCenter
              color: (maxClient.activeThread && maxClient.activeThread.plan_mode) ? root.theme.highlight : (planBMouse.pressed ? root.theme.highlight : balloonWin.platBtnBg)
              border.width: 1; border.color: balloonWin.paperBorder
              Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1; height: 1; color: balloonWin.platBevelTop; visible: !(maxClient.activeThread && maxClient.activeThread.plan_mode) && !planBMouse.pressed }
              Text {
                anchors.centerIn: parent
                text: "Plan"
                textFormat: Text.PlainText
                font.family: root.theme.font
                font.pixelSize: 11
                color: ((maxClient.activeThread && maxClient.activeThread.plan_mode) || planBMouse.pressed) ? "#ffffff" : balloonWin.paperFg
              }
              MouseArea {
                id: planBMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.theme.playSound("menu-click", "0.22")
                  maxClient.togglePlanMode()
                }
              }
            }

            // Superwhisper Mic button (Platinum beveled)
            Rectangle {
              width: 30; height: 24; radius: 2
              anchors.verticalCenter: parent.verticalCenter
              color: maxClient.voicePhase === "recording" ? "#d93025"
                : (maxClient.voicePhase === "processing" ? "#c88a14"
                : (micBMouse.pressed ? root.theme.highlight : balloonWin.platBtnBg))
              border.width: 1; border.color: balloonWin.paperBorder
              Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1; height: 1; color: balloonWin.platBevelTop; visible: maxClient.voicePhase === "idle" && !micBMouse.pressed }
              Text {
                anchors.centerIn: parent
                text: maxClient.voicePhase === "recording" ? "●" : "🎤"
                textFormat: Text.PlainText
                font.pixelSize: 11
                color: maxClient.voicePhase !== "idle" ? "#ffffff" : balloonWin.paperFg
              }
              MouseArea {
                id: micBMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                  root.theme.playSound("menu-click", "0.24")
                  maxClient.toggleVoice((mouse.modifiers & Qt.ShiftModifier) !== 0)
                }
              }
            }

            // Clear button (Platinum beveled)
            Rectangle {
              visible: maxClient.messages.length > 0 && !root.thinking
              width: 50; height: 24; radius: 2
              anchors.verticalCenter: parent.verticalCenter
              color: clrMouse.pressed ? root.theme.highlight : balloonWin.platBtnBg
              border.width: 1; border.color: balloonWin.paperBorder
              Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1; height: 1; color: balloonWin.platBevelTop; visible: !clrMouse.pressed }
              Text {
                anchors.centerIn: parent
                text: "Clear"
                textFormat: Text.PlainText
                font.family: root.theme.font
                font.pixelSize: 11
                color: clrMouse.pressed ? "#ffffff" : balloonWin.paperFg
              }
              MouseArea {
                id: clrMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.theme.playSound("menu-click", "0.25")
                  maxClient.clearBalloonState()
                  if (root.activity === "dysentery") root.setActivity("idle", 5.0)
                }
              }
            }

            Item { width: Math.max(2, parent.width - (maxClient.messages.length > 0 && !root.thinking ? 308 : 252)); height: 1 }

            // Terminal button (Platinum beveled)
            Rectangle {
              width: 72; height: 24; radius: 2
              anchors.verticalCenter: parent.verticalCenter
              color: termMouse.pressed ? root.theme.highlight : balloonWin.platBtnBg
              border.width: 1; border.color: balloonWin.paperBorder
              Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1; height: 1; color: balloonWin.platBevelTop; visible: !termMouse.pressed }
              Text {
                anchors.centerIn: parent
                text: "Terminal"
                textFormat: Text.PlainText
                font.family: root.theme.font
                font.pixelSize: 11
                color: termMouse.pressed ? "#ffffff" : balloonWin.paperFg
              }
              MouseArea {
                id: termMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.submitPrompt(promptInput.text, true)
              }
            }

            // Classic Mac OS 8 double-bordered default Send / Stop button
            Rectangle {
              width: 66; height: 26; radius: 3
              anchors.verticalCenter: parent.verticalCenter
              color: "transparent"
              border.width: 1.5
              border.color: balloonWin.paperBorder
              Rectangle {
                anchors.fill: parent; anchors.margins: 2; radius: 2
                color: root.thinking ? "#d93025" : (askMouse.pressed ? root.theme.highlight : balloonWin.platBtnBg)
                border.width: 1; border.color: balloonWin.paperBorder
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 1; height: 1; color: balloonWin.platBevelTop; visible: !root.thinking && !askMouse.pressed }
                Text {
                  anchors.centerIn: parent
                  text: root.thinking ? "Stop" : "Ask"
                  textFormat: Text.PlainText
                  font.family: root.theme.font
                  font.pixelSize: 11
                  font.bold: true
                  color: (root.thinking || askMouse.pressed) ? "#ffffff" : balloonWin.paperFg
                }
              }
              MouseArea {
                id: askMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (root.thinking) root.cancelAsk()
                  else root.submitPrompt(promptInput.text, false)
                }
              }
            }
          }
        }
      }

      Canvas {
        x: balloonWin.tailX
        y: card.height - 2
        width: 24
        height: 15
        property color fillCol: balloonWin.paperBg
        property color bdrCol: balloonWin.paperBorder
        onFillColChanged: requestPaint()
        onBdrColChanged: requestPaint()
        onPaint: {
          var c = getContext("2d")
          c.reset()
          c.fillStyle = fillCol
          c.strokeStyle = bdrCol
          c.lineWidth = 1.5
          c.beginPath()
          c.moveTo(2, 0); c.lineTo(10, 13); c.lineTo(20, 0); c.closePath()
          c.fill()
          c.beginPath()
          c.moveTo(2, 0); c.lineTo(10, 13); c.lineTo(20, 0); c.stroke()
        }
      }
    }
  }
}

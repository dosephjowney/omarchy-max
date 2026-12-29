// Shared reactive ACP client for Max (bridges Office 98 speech balloon & full Platinum chat window).
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: client
  visible: false

  readonly property string runtimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/mac-max"
  readonly property string curlCfgPath: runtimeDir + "/curl.cfg"
  property bool connected: false
  property string defaultAgent: "agy"
  property string defaultWorkspace: Quickshell.env("HOME") + "/Work"
  property var agents: []
  property var threads: []
  property string searchQuery: ""
  property bool showArchived: false
  property var nativeSessions: []
  property bool loadingNative: false

  // M3: models/effort, slash commands/skills, workspaces, attachments, voice, plan approval
  property var agentOptions: ({ models: [], efforts: [], modes: [], current_model: "", current_effort: "" })
  property bool loadingOptions: false
  property var commands: []
  property var quickWorkspaces: []
  property string activeWindowCwd: ""
  property bool followActiveWindow: false
  property var pendingAttachments: []
  property string voicePhase: "idle"
  property bool voiceAutoSend: false
  property bool planReadyToApprove: false

  property string activeThreadId: ""
  property var activeThread: null
  property var messages: []
  property var liveMessage: null
  property var sessionMeta: ({ commands: [], modes: [], current_mode_id: "", config_options: [] })

  // Shared draft & UI handoff state between speech balloon and full Platinum window
  property string draftText: ""
  property bool windowOpen: false
  property bool running: false
  property string liveToolStatus: ""
  property string liveToolKind: ""
  property bool lastTurnError: false
  property int lastExitCode: 0
  property string lastQuestion: ""
  property string lastAnswerText: ""
  property string lastUserPrompt: ""

  signal turnFinished(string threadId, bool isError, bool cancelled)
  signal openWindowRequested(string mode, string threadId)
  signal scrollNeeded()

  Component {
    id: reqProcComp
    Process {
      id: rproc
      property var callback: null
      property bool _exited: false
      property bool _streamDone: false
      property string _captured: ""

      function finishIfReady() {
        if (!_exited || !_streamDone) return
        var raw = _captured
        var nl = raw.lastIndexOf("\n")
        var bodyStr = nl >= 0 ? raw.slice(0, nl) : ""
        var codeStr = nl >= 0 ? raw.slice(nl + 1).trim() : raw.trim()
        var status = parseInt(codeStr, 10) || 0
        var ok = (status >= 200 && status < 300)
        var parsed = null
        try { if (bodyStr) parsed = JSON.parse(bodyStr) } catch (e) {}
        if (rproc.callback) {
          var fn = rproc.callback
          rproc.callback = null
          fn(ok, parsed, status, bodyStr)
        }
        rproc.destroy()
      }

      stdout: StdioCollector {
        onStreamFinished: {
          rproc._captured = text || ""
          rproc._streamDone = true
          rproc.finishIfReady()
        }
      }
      onExited: function() {
        rproc._exited = true
        rproc.finishIfReady()
      }
    }
  }

  function req(method, path, body, cb) {
    var args = ["curl", "-sS", "-K", curlCfgPath, "-w", "\n%{http_code}", "-X", method, "-H", "Accept: application/json"]
    if (body !== null && body !== undefined) {
      args.push("-H", "Content-Type: application/json", "--data-raw", JSON.stringify(body))
    }
    args.push("http://localhost" + path)
    var p = reqProcComp.createObject(client, { command: args, callback: cb || null })
    if (p) p.running = true
    else if (cb) cb(false, null, 0, "spawn failed")
  }

  function recomputeSummary() {
    var isRun = !!(activeThread && activeThread.status === "running")
    running = isRun
    var lastAsst = liveMessage || null
    var lastUsr = null
    for (var i = messages.length - 1; i >= 0; i--) {
      var m = messages[i]
      if (!lastAsst && (m.role === "assistant" || m.role === "error")) lastAsst = m
      if (!lastUsr && m.role === "user") lastUsr = m
      if (lastAsst && lastUsr) break
    }
    lastQuestion = lastUsr ? (lastUsr.content_md || "") : ""
    lastUserPrompt = lastQuestion
    if (lastAsst) {
      lastTurnError = (lastAsst.role === "error")
      lastExitCode = lastAsst.exit_code || 0
      lastAnswerText = lastAsst.content_md || ""
      // Compute minimal live tool status from most recent in-progress tool
      var tools = lastAsst.tool_calls || []
      var activeTool = null
      for (var t = tools.length - 1; t >= 0; t--) {
        if (tools[t].status === "in_progress" || tools[t].status === "pending") {
          activeTool = tools[t]
          break
        }
      }
      if (!activeTool && isRun && tools.length > 0) activeTool = tools[tools.length - 1]
      if (isRun && activeTool) {
        liveToolStatus = formatToolStatus(activeTool)
        liveToolKind = activeTool.kind || "other"
      } else {
        liveToolStatus = ""
        liveToolKind = ""
      }
    } else {
      lastTurnError = false
      lastExitCode = 0
      lastAnswerText = ""
      liveToolStatus = ""
      liveToolKind = ""
    }
  }

  function formatToolStatus(tool) {
    if (!tool) return ""
    var kind = tool.kind || "other"
    var title = (tool.title || "").trim()
    var prefix = kind === "read" ? "Reading"
      : kind === "search" ? "Searching"
      : kind === "edit" ? "Editing"
      : kind === "execute" ? "Running"
      : kind === "think" ? "Thinking"
      : "Working"
    if (title.length > 0) {
      if (title.length > 42) title = title.slice(0, 41) + "…"
      return prefix + ": " + title
    }
    return prefix + "…"
  }

  function refreshHealth(cb) {
    req("GET", "/health", null, function(ok, data) {
      connected = ok
      if (ok && data) {
        if (data.default_agent) defaultAgent = data.default_agent
        if (data.default_workspace) defaultWorkspace = data.default_workspace
        if (data.agents) agents = data.agents
        fetchAgentOptions(activeThread ? activeThread.agent : defaultAgent)
        fetchCommands()
        fetchWorkspaces()
      }
      if (cb) cb(ok)
    })
  }

  function fetchAgentOptions(agent, cb) {
    var ag = agent || (activeThread ? activeThread.agent : defaultAgent) || "agy"
    loadingOptions = true
    req("GET", "/agents/" + encodeURIComponent(ag) + "/options", null, function(ok, data) {
      loadingOptions = false
      if (ok && data) {
        agentOptions = data
      }
      if (cb) cb(ok, data)
    })
  }

  function fetchCommands(cb) {
    var qs = activeThreadId ? ("?thread_id=" + encodeURIComponent(activeThreadId)) : ""
    req("GET", "/commands" + qs, null, function(ok, data) {
      if (ok && data && data.commands) commands = data.commands
      if (cb) cb(ok)
    })
  }

  function fetchWorkspaces(cb) {
    req("GET", "/workspaces", null, function(ok, data) {
      if (ok && data) {
        activeWindowCwd = data.active_window_cwd || ""
        quickWorkspaces = data.workspaces || []
      }
      if (cb) cb(ok, data)
    })
  }

  function browseWorkspace(cb) {
    var startDir = (activeThread && activeThread.workspace) ? activeThread.workspace : defaultWorkspace
    req("POST", "/workspaces/browse", { start_dir: startDir }, function(ok, data) {
      var picked = (ok && data && data.path) ? data.path : ""
      if (picked) {
        if (activeThreadId) updateThread(activeThreadId, { workspace: picked })
        else defaultWorkspace = picked
        fetchWorkspaces()
      }
      if (cb) cb(picked)
    })
  }

  function pasteClipboardImage(cb) {
    req("POST", "/attachments/paste", {}, function(ok, data) {
      if (ok && data && data.ok && data.attachment) {
        var next = pendingAttachments.slice()
        next.push(data.attachment)
        pendingAttachments = next
        if (cb) cb(true, data.attachment)
      } else {
        if (cb) cb(false, null)
      }
    })
  }

  function addAttachmentPath(rawPath, cb) {
    req("POST", "/attachments/register", { path: String(rawPath || "") }, function(ok, data) {
      if (ok && data && data.ok && data.attachment) {
        var next = pendingAttachments.slice()
        next.push(data.attachment)
        pendingAttachments = next
        if (cb) cb(true, data.attachment)
      } else if (cb) cb(false, null)
    })
  }

  function removeAttachment(attId) {
    var next = []
    for (var i = 0; i < pendingAttachments.length; i++) {
      if (pendingAttachments[i].id !== attId) next.push(pendingAttachments[i])
    }
    pendingAttachments = next
  }

  function toggleVoice(autoSendNow) {
    if (voicePhase === "processing") return
    if (voicePhase === "recording") {
      voicePhase = "processing"
      var shouldSend = !!autoSendNow || voiceAutoSend
      req("POST", "/voice/stop", {}, function(ok, data) {
        voicePhase = "idle"
        if (ok && data && data.text && data.text.trim().length > 0) {
          var t = data.text.trim()
          draftText = draftText.trim().length > 0 ? (draftText.trim() + " " + t) : t
          if (shouldSend) sendPrompt(draftText)
        }
      })
    } else {
      voicePhase = "recording"
      req("POST", "/voice/start", {}, function(ok, data) {
        if (!ok || (data && data.ok === false)) voicePhase = "idle"
      })
    }
  }

  function togglePlanMode() {
    var nextPlan = !(activeThread && activeThread.plan_mode)
    if (activeThreadId) {
      updateThread(activeThreadId, { plan_mode: nextPlan })
    } else {
      var ws = (followActiveWindow && activeWindowCwd) ? activeWindowCwd : defaultWorkspace
      createThread(defaultAgent, ws, function(ok, th) {
        if (ok && th) updateThread(th.id, { plan_mode: nextPlan })
      })
    }
  }

  function approvePlan() {
    if (!activeThreadId || running) return
    planReadyToApprove = false
    req("POST", "/threads/" + activeThreadId + "/approve-plan", {}, null)
  }

  function refreshThreads(cb) {
    var qs = "?include_archived=" + (showArchived ? "1" : "0")
    if (searchQuery.trim().length > 0) {
      qs += "&q=" + encodeURIComponent(searchQuery.trim())
    }
    req("GET", "/threads" + qs, null, function(ok, data) {
      if (ok && data) {
        threads = data.threads || []
        if (data.default_agent) defaultAgent = data.default_agent
      }
      if (cb) cb(ok)
    })
  }

  function fetchNativeSessions(agentFilter, query, cb) {
    loadingNative = true
    var qs = "?agent=" + encodeURIComponent(agentFilter || "") + "&q=" + encodeURIComponent(query || "")
    req("GET", "/native-sessions" + qs, null, function(ok, data) {
      loadingNative = false
      if (ok && data) nativeSessions = data.sessions || []
      if (cb) cb(ok)
    })
  }

  function importNativeSession(sess, cb) {
    if (!sess) return
    req("POST", "/native-sessions/import", {
      agent: sess.agent,
      native_session_id: sess.native_session_id,
      title: sess.title,
      workspace: sess.workspace
    }, function(ok, data) {
      if (ok && data && data.thread) {
        activeThreadId = data.thread.id
        activeThread = data.thread
        liveMessage = null
        if (data.detail && data.detail.messages) {
          messages = data.detail.messages
        } else {
          messages = []
        }
        recomputeSummary()
        refreshThreads()
        scrollNeeded()
      }
      if (cb) cb(ok, data ? data.thread : null)
    })
  }

  function reportUiState(balloonOpen, winOpen) {
    req("POST", "/ui/state", {
      balloon_open: !!balloonOpen,
      window_open: !!winOpen
    }, null)
  }

  function selectThread(threadId, cb) {
    if (!threadId) {
      activeThreadId = ""
      activeThread = null
      messages = []
      liveMessage = null
      recomputeSummary()
      if (cb) cb(true)
      return
    }
    activeThreadId = threadId
    req("GET", "/threads/" + threadId, null, function(ok, data) {
      if (ok && data) {
        activeThread = data.thread
        var allMsgs = data.messages || []
        if (data.thread && data.thread.status === "running" && allMsgs.length > 0 && allMsgs[allMsgs.length - 1].role === "assistant") {
          liveMessage = allMsgs[allMsgs.length - 1]
          messages = allMsgs.slice(0, allMsgs.length - 1)
        } else {
          liveMessage = null
          messages = allMsgs
        }
        sessionMeta = data.session_meta || { commands: [], modes: [], current_mode_id: "", config_options: [] }
        planReadyToApprove = !!(data.thread && data.thread.plan_mode && messages.length > 0 && messages[messages.length - 1].role === "assistant" && data.thread.status !== "running")
        recomputeSummary()
        fetchAgentOptions(data.thread ? data.thread.agent : defaultAgent)
        fetchCommands()
        scrollNeeded()
        if (data.thread && data.thread.unread) {
          updateThread(threadId, { unread: false })
        }
      }
      if (cb) cb(ok)
    })
  }

  function createThread(agent, workspace, cb) {
    var payload = {}
    if (agent) payload.agent = agent
    if (workspace) payload.workspace = workspace
    req("POST", "/threads", payload, function(ok, data) {
      if (ok && data && data.thread) {
        activeThreadId = data.thread.id
        activeThread = data.thread
        messages = []
        liveMessage = null
        recomputeSummary()
        refreshThreads()
      }
      if (cb) cb(ok, data ? data.thread : null)
    })
  }

  function updateThread(threadId, patch, cb) {
    if (!threadId) return
    req("PATCH", "/threads/" + threadId, patch, function(ok, data) {
      if (ok && data && data.thread) {
        var agentChanged = activeThread && activeThread.agent !== data.thread.agent
        if (data.thread.id === activeThreadId) activeThread = data.thread
        upsertThreadList(data.thread)
        if (patch.plan_mode === false) planReadyToApprove = false
        if (agentChanged) fetchAgentOptions(data.thread.agent)
        recomputeSummary()
      }
      if (cb) cb(ok, data ? data.thread : null)
    })
  }

  function deleteThread(threadId, cb) {
    if (!threadId) return
    req("DELETE", "/threads/" + threadId, null, function(ok) {
      if (ok) {
        if (threadId === activeThreadId) {
          activeThreadId = ""
          activeThread = null
          messages = []
          liveMessage = null
          recomputeSummary()
        }
        refreshThreads()
      }
      if (cb) cb(ok)
    })
  }

  function sendPrompt(text, cb) {
    var q = String(text || "").trim()
    var atts = pendingAttachments.slice()
    if (!q && atts.length === 0) return

    // Built-in Max slash shortcuts
    if (q === "/plan") {
      draftText = ""
      togglePlanMode()
      return
    }
    if (q === "/new") {
      draftText = ""
      var ag = activeThread ? activeThread.agent : defaultAgent
      var ws = (followActiveWindow && activeWindowCwd) ? activeWindowCwd : (activeThread ? activeThread.workspace : defaultWorkspace)
      createThread(ag, ws)
      return
    }
    if (q === "/terminal") {
      draftText = ""
      openInTerminal()
      return
    }
    if (q === "/clear") {
      draftText = ""
      clearBalloonState()
      return
    }

    var dispatch = function(tid) {
      draftText = ""
      pendingAttachments = []
      planReadyToApprove = false
      req("POST", "/threads/" + tid + "/messages", { text: q, attachments: atts }, function(ok, data, status) {
        if (!ok) {
          lastTurnError = true
          lastExitCode = status || 1
          lastAnswerText = "Max has died of dysentery.\n\n(Daemon unreachable — HTTP " + status + ". Try clicking 'Terminal' to ford the river interactively!)"
          turnFinished(tid, true, false)
        }
        if (cb) cb(ok, data)
      })
    }

    if (activeThreadId) {
      dispatch(activeThreadId)
    } else {
      var launchNew = function(ws) {
        createThread(defaultAgent, ws || defaultWorkspace, function(ok, t) {
          if (ok && t) dispatch(t.id)
          else {
            lastTurnError = true
            lastExitCode = 1
            lastAnswerText = "Max has died of dysentery.\n\n(Could not reach mac-max-daemon. Try clicking 'Terminal' to ford the river interactively!)"
            turnFinished("", true, false)
            if (cb) cb(false, null)
          }
        })
      }
      if (followActiveWindow) {
        fetchWorkspaces(function(ok, d) {
          launchNew((d && d.active_window_cwd) ? d.active_window_cwd : defaultWorkspace)
        })
      } else {
        launchNew(defaultWorkspace)
      }
    }
  }

  function retryLast() {
    if (lastUserPrompt.trim().length > 0) {
      sendPrompt(lastUserPrompt)
    }
  }

  function cancelActive() {
    if (!activeThreadId) return
    req("POST", "/threads/" + activeThreadId + "/cancel", {}, null)
  }

  function openInTerminal(threadId) {
    var tid = threadId || activeThreadId
    if (tid) {
      req("POST", "/threads/" + tid + "/terminal", {}, null)
    } else {
      Quickshell.execDetached(["omarchy-agent"])
    }
  }

  function copyText(text) {
    req("POST", "/clipboard/copy", { text: String(text || "") }, null)
  }

  function clearBalloonState() {
    activeThreadId = ""
    activeThread = null
    messages = []
    liveMessage = null
    recomputeSummary()
  }

  function upsertThreadList(th) {
    if (!th || !th.id) return
    if (th.archived && !showArchived) {
      var pruned = []
      for (var p = 0; p < threads.length; p++) {
        if (threads[p].id !== th.id) pruned.push(threads[p])
      }
      threads = pruned
      return
    }
    var next = []
    var found = false
    for (var i = 0; i < threads.length; i++) {
      if (threads[i].id === th.id) {
        next.push(th)
        found = true
      } else {
        next.push(threads[i])
      }
    }
    if (!found) next.unshift(th)
    next.sort(function(a, b) {
      if (!!a.archived !== !!b.archived) return a.archived ? 1 : -1
      if (!!a.pinned !== !!b.pinned) return a.pinned ? -1 : 1
      return (b.updated_at || 0) - (a.updated_at || 0)
    })
    threads = next
  }

  function handleSseEvent(evName, data) {
    if (!data) return
    if (evName === "ready") {
      connected = true
      if (data.default_agent) defaultAgent = data.default_agent
      refreshHealth()
      refreshThreads()
      return
    }
    if (evName === "open_window") {
      if (data.thread_id) selectThread(data.thread_id)
      openWindowRequested(data.mode || "window", data.thread_id || "")
      return
    }
    if (evName === "thread_updated" && data.thread) {
      upsertThreadList(data.thread)
      if (data.thread.id === activeThreadId) {
        activeThread = data.thread
        recomputeSummary()
      }
      return
    }
    if (evName === "thread_deleted" && data.thread_id) {
      var filtered = []
      for (var d = 0; d < threads.length; d++) {
        if (threads[d].id !== data.thread_id) filtered.push(threads[d])
      }
      threads = filtered
      if (data.thread_id === activeThreadId) {
        activeThreadId = ""
        activeThread = null
        messages = []
        liveMessage = null
        recomputeSummary()
      }
      return
    }
    if (evName === "message_start" && data.thread) {
      upsertThreadList(data.thread)
      if (data.thread.id === activeThreadId) {
        activeThread = data.thread
        if (data.user_message) {
          var arr = messages.slice()
          arr.push(data.user_message)
          messages = arr
        }
        liveMessage = data.assistant_message || null
        recomputeSummary()
        scrollNeeded()
      }
      return
    }
    if (evName === "message_delta" && data.thread_id === activeThreadId) {
      if (liveMessage && liveMessage.id === data.message_id) {
        var copy = Object.assign({}, liveMessage)
        copy.content_md = data.content_md || ""
        if (data.blocks !== null && data.blocks !== undefined) copy.blocks = data.blocks
        liveMessage = copy
        recomputeSummary()
        scrollNeeded()
      }
      return
    }
    if (evName === "thought_delta" && data.thread_id === activeThreadId) {
      if (liveMessage && liveMessage.id === data.message_id) {
        var copyT = Object.assign({}, liveMessage)
        copyT.thought_text = data.thought_text || ""
        liveMessage = copyT
      }
      return
    }
    if (evName === "tool_call" && data.thread_id === activeThreadId && data.tool) {
      if (liveMessage && liveMessage.id === data.message_id) {
        var copy2 = Object.assign({}, liveMessage)
        var tlist = (copy2.tool_calls || []).slice()
        var replaced = false
        for (var k = 0; k < tlist.length; k++) {
          if (tlist[k].tool_call_id === data.tool.tool_call_id) {
            tlist[k] = data.tool
            replaced = true
            break
          }
        }
        if (!replaced) tlist.push(data.tool)
        copy2.tool_calls = tlist
        liveMessage = copy2
        recomputeSummary()
        scrollNeeded()
      }
      return
    }
    if (evName === "commands_update" && data.thread_id === activeThreadId) {
      fetchCommands()
      return
    }
    if (evName === "voice_state" && data.phase) {
      voicePhase = data.phase
      return
    }
    if ((evName === "turn_done" || evName === "turn_error") && data.thread) {
      upsertThreadList(data.thread)
      var isErr = (evName === "turn_error")
      var isCancel = !!data.cancelled
      if (data.thread.id === activeThreadId) {
        activeThread = data.thread
        planReadyToApprove = (!isErr && !isCancel && !!data.in_plan_mode)
        var finalized = null
        if (liveMessage && liveMessage.id === data.message_id) {
          finalized = Object.assign({}, liveMessage)
          if (isErr) finalized.role = "error"
          if (data.exit_code !== undefined) finalized.exit_code = data.exit_code
          finalized.content_md = data.content_md || finalized.content_md || ""
          if (data.blocks) finalized.blocks = data.blocks
          if (data.thought_text !== undefined) finalized.thought_text = data.thought_text
          liveMessage = null
          var arr4 = messages.slice()
          arr4.push(finalized)
          messages = arr4
        } else {
          liveMessage = null
          var arr5 = messages.slice()
          for (var m = arr5.length - 1; m >= 0; m--) {
            if (arr5[m].id === data.message_id) {
              var copy3 = Object.assign({}, arr5[m])
              if (isErr) copy3.role = "error"
              if (data.exit_code !== undefined) copy3.exit_code = data.exit_code
              copy3.content_md = data.content_md || copy3.content_md
              if (data.blocks) copy3.blocks = data.blocks
              if (data.thought_text !== undefined) copy3.thought_text = data.thought_text
              arr5[m] = copy3
              break
            }
          }
          messages = arr5
        }
        recomputeSummary()
        scrollNeeded()
        if (windowOpen && data.thread.unread) {
          updateThread(activeThreadId, { unread: false })
        }
      }
      turnFinished(data.thread.id, isErr, isCancel)
    }
  }

  // Persistent NDJSON event stream using authenticated Unix-socket curl -sN (auto-reconnects)
  Process {
    id: sseProc
    command: ["curl", "-sN", "--no-buffer", "-K", client.curlCfgPath, "http://localhost/stream"]
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        var s = line.trim()
        if (s.length === 0) return
        try {
          var msg = JSON.parse(s)
          if (msg && msg.event && msg.event !== "ping") {
            client.handleSseEvent(msg.event, msg.data || {})
          }
        } catch (e) {
          console.warn("MaxClient stream parse err:", e)
        }
      }
    }
    onExited: function() {
      client.connected = false
      reconnectTimer.restart()
    }
  }

  Timer {
    id: reconnectTimer
    interval: 2000
    repeat: false
    onTriggered: {
      if (!sseProc.running) sseProc.running = true
      client.refreshHealth()
    }
  }

  Component.onCompleted: {
    refreshHealth()
    refreshThreads()
    sseProc.running = true
  }
}

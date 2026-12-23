.pragma library

var MAX_INPUT_BYTES = 512 * 1024
var MAX_SERVERS = 50
var MAX_APPS_PER_SERVER = 100
var MAX_ADDRESSES_PER_APP = 10
var MAX_STRING_LEN = 120
var MAX_URL_LEN = 2048

var NAME_RE = /^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$/
var URL_RE = /^https?:\/\/[^\s"'<>\\]+$/
var CONTROL_RE = /[\x00-\x1f\x7f]/g
var TAG_BRACKET_RE = /[<>]/g
var CLOUD_URL = "https://moin.run/cloud"

function plainText(value, maxLen) {
  var limit = (typeof maxLen === "number" && maxLen > 0) ? maxLen : MAX_STRING_LEN
  var text = String(value === undefined || value === null ? "" : value)
  text = text.replace(TAG_BRACKET_RE, "")
  text = text.replace(CONTROL_RE, " ")
  text = text.replace(/\s+/g, " ").trim()
  if (text.length > limit) {
    text = text.slice(0, limit)
  }
  return text
}

function validName(value) {
  return typeof value === "string" && NAME_RE.test(value)
}

function validUrl(value) {
  if (typeof value !== "string") return false
  if (value.length === 0 || value.length > MAX_URL_LEN) return false
  if (CONTROL_RE.test(value)) {
    CONTROL_RE.lastIndex = 0
    return false
  }
  CONTROL_RE.lastIndex = 0
  return URL_RE.test(value)
}

function appAction(serverName, appName, primaryUrl) {
  if (validUrl(primaryUrl)) return "url"
  if (validName(serverName) && validName(appName)) return "logs"
  return "none"
}

function safeInt(value, fallback) {
  var n = Number(value)
  if (!isFinite(n) || n < 0) return fallback
  return Math.floor(n)
}

function appStateFromRaw(rawApp) {
  if (rawApp && rawApp.running === true) return "running"
  if (rawApp && rawApp.stopped === true) return "stopped"
  return "crashed"
}

function normalizeAddresses(rawAddresses) {
  var urls = []
  if (!Array.isArray(rawAddresses)) return urls
  var limit = Math.min(rawAddresses.length, MAX_ADDRESSES_PER_APP)
  for (var i = 0; i < limit; i++) {
    var candidate = rawAddresses[i]
    if (validUrl(candidate)) {
      urls.push(candidate)
    }
  }
  return urls
}

function normalizeApp(rawApp) {
  if (!rawApp || typeof rawApp !== "object") return null
  var rawName = typeof rawApp.name === "string" ? rawApp.name : ""
  var nameValid = validName(rawName)
  var displayName = plainText(rawName)
  if (displayName === "") return null
  var addresses = normalizeAddresses(rawApp.addresses)
  return {
    name: nameValid ? rawName : displayName,
    nameValid: nameValid,
    deploy: safeInt(rawApp.deploy, 0),
    running: rawApp.running === true,
    stopped: rawApp.stopped === true,
    appState: appStateFromRaw(rawApp),
    addresses: addresses,
    primaryUrl: addresses.length > 0 ? addresses[0] : "",
    password: rawApp.password === true,
    catalog: plainText(rawApp.catalog, 40),
    version: plainText(rawApp.version, 40)
  }
}

function normalizeServer(rawServer) {
  if (!rawServer || typeof rawServer !== "object") return null
  var rawName = typeof rawServer.server === "string" ? rawServer.server : ""
  var nameValid = validName(rawName)
  var displayName = plainText(rawName)
  if (displayName === "") return null

  var error = plainText(rawServer.error)
  var rawApps = Array.isArray(rawServer.apps) ? rawServer.apps : []
  var apps = []
  var limit = Math.min(rawApps.length, MAX_APPS_PER_SERVER)
  for (var i = 0; i < limit; i++) {
    var app = normalizeApp(rawApps[i])
    if (app) apps.push(app)
  }

  return {
    server: nameValid ? rawName : displayName,
    nameValid: nameValid,
    version: plainText(rawServer.version, 40),
    latest: plainText(rawServer.latest, 40),
    outdated: rawServer.outdated === true,
    error: error,
    unreachable: error !== "",
    cloud: rawServer.cloud === true,
    publicSsh: rawServer.public_ssh === true,
    apps: apps
  }
}

function buildSummary(servers) {
  var list = Array.isArray(servers) ? servers : []
  var runningCount = 0
  var crashedCount = 0
  var stoppedCount = 0
  var unreachableCount = 0
  var warningCount = 0

  for (var i = 0; i < list.length; i++) {
    var srv = list[i]
    if (!srv) continue
    if (srv.unreachable) {
      unreachableCount++
      continue
    }
    if (srv.outdated) warningCount++
    if (srv.publicSsh) warningCount++
    if (!srv.cloud) warningCount++
    var apps = Array.isArray(srv.apps) ? srv.apps : []
    for (var j = 0; j < apps.length; j++) {
      var app = apps[j]
      if (!app) continue
      if (app.appState === "running") runningCount++
      else if (app.appState === "stopped") stoppedCount++
      else crashedCount++
    }
  }

  return {
    servers: list,
    runningCount: runningCount,
    crashedCount: crashedCount,
    stoppedCount: stoppedCount,
    unreachableCount: unreachableCount,
    warningCount: warningCount,
    alertCount: crashedCount + unreachableCount
  }
}

function isCritical(alertCount, errorText) {
  return safeInt(alertCount, 0) > 0 || plainText(errorText) !== ""
}

function utf8ByteLength(text) {
  var bytes = 0
  for (var i = 0; i < text.length; i++) {
    var code = text.charCodeAt(i)
    if (code < 0x80) {
      bytes += 1
    } else if (code < 0x800) {
      bytes += 2
    } else if (code >= 0xd800 && code <= 0xdbff) {
      bytes += 4
      i++
    } else {
      bytes += 3
    }
  }
  return bytes
}

function parseOverview(raw) {
  if (typeof raw !== "string") {
    return { ok: false, errorCode: "parse", summary: buildSummary([]) }
  }
  if (raw.length > MAX_INPUT_BYTES || utf8ByteLength(raw) > MAX_INPUT_BYTES) {
    return { ok: false, errorCode: "tooLarge", summary: buildSummary([]) }
  }
  var trimmed = raw.trim()
  if (trimmed === "") {
    return { ok: true, errorCode: "", summary: buildSummary([]) }
  }
  var parsed
  try {
    parsed = JSON.parse(trimmed)
  } catch (e) {
    return { ok: false, errorCode: "parse", summary: buildSummary([]) }
  }
  if (!Array.isArray(parsed)) {
    return { ok: false, errorCode: "parse", summary: buildSummary([]) }
  }

  var servers = []
  var limit = Math.min(parsed.length, MAX_SERVERS)
  for (var i = 0; i < limit; i++) {
    var srv = normalizeServer(parsed[i])
    if (srv) servers.push(srv)
  }

  return {
    ok: true,
    errorCode: "",
    truncated: parsed.length > MAX_SERVERS,
    summary: buildSummary(servers)
  }
}

function findTransitions(prevServers, nextServers) {
  var events = []
  if (!Array.isArray(prevServers) || !Array.isArray(nextServers)) return events

  var prevMap = {}
  for (var i = 0; i < prevServers.length; i++) {
    var prevSrv = prevServers[i]
    if (!prevSrv || !prevSrv.server) continue
    var appMap = {}
    var prevApps = Array.isArray(prevSrv.apps) ? prevSrv.apps : []
    for (var j = 0; j < prevApps.length; j++) {
      var prevApp = prevApps[j]
      if (prevApp && prevApp.name) appMap[prevApp.name] = prevApp.appState
    }
    prevMap[prevSrv.server] = {
      unreachable: prevSrv.unreachable === true,
      apps: appMap
    }
  }

  for (var k = 0; k < nextServers.length; k++) {
    var nextSrv = nextServers[k]
    if (!nextSrv || !nextSrv.server) continue
    var before = prevMap[nextSrv.server]
    if (!before) continue

    if (!before.unreachable && nextSrv.unreachable) {
      events.push({
        kind: "server-unreachable",
        server: plainText(nextSrv.server),
        app: ""
      })
      continue
    }

    var nextApps = Array.isArray(nextSrv.apps) ? nextSrv.apps : []
    for (var m = 0; m < nextApps.length; m++) {
      var nextApp = nextApps[m]
      if (!nextApp || !nextApp.name) continue
      if (before.apps[nextApp.name] === "running" && nextApp.appState === "crashed") {
        events.push({
          kind: "app-crashed",
          server: plainText(nextSrv.server),
          app: plainText(nextApp.name)
        })
      }
    }
  }

  return events
}

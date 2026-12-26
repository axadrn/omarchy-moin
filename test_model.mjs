import assert from "node:assert/strict"
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"
import { fileURLToPath } from "node:url"

const dir = path.dirname(fileURLToPath(import.meta.url))
const rawSource = fs.readFileSync(path.join(dir, "Model.js"), "utf8")
const source = rawSource.replace(/^\.pragma\s+library\s*$/m, "")

const Model = {}
vm.runInNewContext(source, Model, { filename: "Model.js" })

assert.equal(Model.validName("web-1"), true)
assert.equal(Model.validName("a"), true)
assert.equal(Model.validName("shop-prod-01"), true)
assert.equal(Model.validName("foo; rm -rf /"), false)
assert.equal(Model.validName("../etc/passwd"), false)
assert.equal(Model.validName("-bad"), false)
assert.equal(Model.validName("bad-"), false)
assert.equal(Model.validName("UPPER"), false)
assert.equal(Model.validName("a".repeat(64)), false)
assert.equal(Model.validName(""), false)

assert.equal(Model.validUrl("https://shop.example.com"), true)
assert.equal(Model.validUrl("http://localhost:8080/health"), true)
assert.equal(Model.validUrl("javascript:alert(1)"), false)
assert.equal(Model.validUrl("data:text/html,<script>alert(1)</script>"), false)
assert.equal(Model.validUrl("file:///etc/passwd"), false)
assert.equal(Model.validUrl("https://example.com/\" onclick=alert(1)"), false)
assert.equal(Model.validUrl("https://example.com/<script>"), false)
assert.equal(Model.validUrl("https://example.com/foo\\bar"), false)
assert.equal(Model.validUrl("https://example.com/foo\nbar"), false)
assert.equal(Model.validUrl("https://example.com/" + "a".repeat(2050)), false)

const cleaned = Model.plainText('<img src="https://example.invalid/tracker">\nhello\x07world')
assert.equal(cleaned.includes("<"), false)
assert.equal(cleaned.includes(">"), false)
assert.equal(cleaned.includes("\x07"), false)
assert.equal(cleaned.includes("\n"), false)
assert.equal(Model.plainText("a".repeat(200)).length, 120)

const empty = Model.parseOverview("[]")
assert.equal(empty.ok, true)
assert.equal(empty.summary.servers.length, 0)
assert.equal(empty.summary.runningCount, 0)
assert.equal(empty.summary.alertCount, 0)

const sample = Model.parseOverview(JSON.stringify([
  {
    server: "web-1",
    version: "0.9.0",
    latest: "1.0.0",
    outdated: true,
    cloud: false,
    public_ssh: true,
    apps: [
      { name: "shop", deploy: 4, running: true, addresses: ["https://shop.example.com", "javascript:alert(1)"] },
      { name: "worker", deploy: 2, running: false, stopped: true, addresses: [] },
      { name: "api", deploy: 7, running: false, stopped: false, addresses: ["https://api.example.com"] }
    ]
  },
  {
    server: "db-1",
    error: '<img src="https://example.invalid/tracker"> ssh failed',
    apps: []
  }
]))
assert.equal(sample.ok, true)
assert.equal(sample.summary.runningCount, 1)
assert.equal(sample.summary.stoppedCount, 1)
assert.equal(sample.summary.crashedCount, 1)
assert.equal(sample.summary.unreachableCount, 1)
assert.equal(sample.summary.warningCount, 3)
assert.equal(sample.summary.alertCount, 2)
assert.deepEqual(Array.from(sample.summary.servers[0].apps[0].addresses), ["https://shop.example.com"])
assert.equal(sample.summary.servers[1].error.includes("<"), false)
assert.equal(sample.summary.servers[1].error.includes(">"), false)

const injection = Model.parseOverview(JSON.stringify([
  {
    server: "foo; rm -rf /",
    apps: [{ name: "bar$(id)", deploy: 1, running: true, addresses: ["https://ok.example.com"] }]
  }
]))
assert.equal(injection.ok, true)
assert.equal(injection.summary.servers[0].nameValid, false)
assert.equal(injection.summary.servers[0].apps[0].nameValid, false)

const oversizedPayload = " ".repeat(Model.MAX_INPUT_BYTES + 1)
assert.equal(Model.parseOverview(oversizedPayload).ok, false)
assert.equal(Model.parseOverview(oversizedPayload).errorCode, "tooLarge")

const multibytePayload = JSON.stringify(["€".repeat(200000)])
assert.equal(Model.parseOverview(multibytePayload).ok, false)
assert.equal(Model.parseOverview(multibytePayload).errorCode, "tooLarge")

const manyServers = Array.from({ length: 65 }, (_, i) => ({ server: `srv-${i}`, apps: [] }))
const boundedServers = Model.parseOverview(JSON.stringify(manyServers))
assert.equal(boundedServers.ok, true)
assert.equal(boundedServers.summary.servers.length, 50)
assert.equal(boundedServers.truncated, true)

const manyApps = [{ server: "web-1", apps: Array.from({ length: 130 }, (_, i) => ({ name: `app-${i}`, running: true })) }]
const boundedApps = Model.parseOverview(JSON.stringify(manyApps))
assert.equal(boundedApps.summary.servers[0].apps.length, 100)

assert.equal(Model.parseOverview("{not json").errorCode, "parse")
assert.equal(Model.parseOverview("{}").errorCode, "parse")

const prev = [
  {
    server: "web-1",
    unreachable: false,
    apps: [
      { name: "shop", appState: "running" },
      { name: "paused", appState: "stopped" }
    ]
  },
  {
    server: "db-1",
    unreachable: false,
    apps: []
  },
  {
    server: "old-down",
    unreachable: true,
    apps: []
  }
]
const next = [
  {
    server: "web-1",
    unreachable: false,
    apps: [
      { name: "shop", appState: "crashed" },
      { name: "paused", appState: "crashed" }
    ]
  },
  {
    server: "db-1",
    unreachable: true,
    apps: []
  },
  {
    server: "old-down",
    unreachable: true,
    apps: []
  },
  {
    server: "brand-new",
    unreachable: true,
    apps: []
  }
]
const transitions = Model.findTransitions(prev, next)
assert.deepEqual(JSON.parse(JSON.stringify(transitions)), [
  { kind: "app-crashed", server: "web-1", app: "shop" },
  { kind: "server-unreachable", server: "db-1", app: "" }
])

const protoTransitions = Model.findTransitions(
  [{ server: "web-1", unreachable: false, apps: [] }],
  [{ server: "constructor", unreachable: true, apps: [{ name: "toString", appState: "crashed" }] }]
)
assert.deepEqual(JSON.parse(JSON.stringify(protoTransitions)), [])

assert.equal(Model.isCritical(0, ""), false)
assert.equal(Model.isCritical(0, "   "), false)
assert.equal(Model.isCritical(0, "<img src=\"https://example.invalid\">"), true)
assert.equal(Model.isCritical(1, ""), true)
assert.equal(Model.isCritical(0, "Timed out waiting for moin"), true)
assert.equal(Model.isCritical(sample.summary.alertCount, ""), true)
assert.equal(Model.isCritical(empty.summary.alertCount, ""), false)

assert.equal(Model.appAction("web-1", "shop", "https://shop.example.com"), "url")
assert.equal(Model.appAction("web-1", "worker", ""), "logs")
assert.equal(Model.appAction("web-1", "worker", "javascript:alert(1)"), "logs")
assert.equal(Model.appAction("bad server", "worker", "https://shop.example.com"), "url")
assert.equal(Model.appAction("bad server", "worker", ""), "none")
assert.equal(Model.appAction("web-1", "bad$(id)", ""), "none")

assert.equal("CLOUD_URL" in Model, false)

const i18nDir = path.join(dir, "i18n")
const enKeys = Object.keys(JSON.parse(fs.readFileSync(path.join(i18nDir, "en.json"), "utf8"))).sort()
assert.equal(enKeys.includes("popup.action.cloud"), false)
for (const file of fs.readdirSync(i18nDir).filter((f) => f.endsWith(".json"))) {
  const catalog = JSON.parse(fs.readFileSync(path.join(i18nDir, file), "utf8"))
  assert.deepEqual(Object.keys(catalog).sort(), enKeys, `${file} keys should match en.json`)
}

console.log("test_model.mjs: all assertions passed")

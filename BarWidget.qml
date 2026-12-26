import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "axadrn.moin"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var servers: []
  property int runningCount: 0
  property int alertCount: 0
  property bool popupOpen: false
  readonly property bool loading: queryProc.running
  property string errorText: ""
  property bool autoRefresh: false
  property bool hasLoaded: false
  property string _stdoutText: ""
  property string _stderrText: ""
  property string _abortReason: ""
  property bool _queryStarted: false

  readonly property int refreshIntervalSec: {
    var value = Number(root.setting("refreshIntervalSec", 60))
    if (!isFinite(value)) return 60
    return Math.max(15, Math.min(3600, Math.round(value)))
  }

  readonly property string glyphRefresh: "󰑐"
  readonly property string glyphConsole: "󰆍"
  readonly property string glyphWeb: "󰖟"
  readonly property string glyphCloudOn: "󰅠"
  readonly property string glyphCloudOff: "󰅤"
  readonly property string glyphAlert: "󰀦"

  readonly property bool hasCritical: Model.isCritical(root.alertCount, root.errorText)

  readonly property string computedTooltip: {
    if (root.loading && !root.hasLoaded) {
      return Model.plainText(strings.t("widget.tooltip.loading"), 240)
    }
    if (root.errorText !== "") {
      return Model.plainText(strings.t("widget.tooltip.error").arg(root.errorText), 240)
    }
    if (root.alertCount > 0) {
      return Model.plainText(
        strings.tn("widget.tooltip.alert", root.alertCount)
          .arg(Commons.I18n.formatNumber(root.alertCount)),
        240
      )
    }
    if (!root.servers || root.servers.length === 0) {
      return Model.plainText(strings.t("widget.tooltip.empty"), 240)
    }
    return Model.plainText(
      strings.tn("widget.tooltip.summary", root.runningCount)
        .arg(Commons.I18n.formatNumber(root.runningCount)),
      240
    )
  }

  function close() {
    root.popupOpen = false
  }

  function refresh() {
    if (queryProc.running) return
    root._stdoutText = ""
    root._stderrText = ""
    root._abortReason = ""
    root._queryStarted = false
    timeoutTimer.restart()
    queryProc.command = ["moin", "--json"]
    queryProc.running = true
  }

  function abortQuery(reason) {
    if (root._abortReason !== "") return
    root._abortReason = reason
    root._stdoutText = ""
    root._stderrText = ""
    timeoutTimer.stop()
    if (queryProc.running) queryProc.signal(9)
    root.errorText = Model.plainText(strings.t(reason === "timeout" ? "error.timeout" : "error.tooLarge"))
  }

  function applyRawOutput(rawText) {
    var previous = root.servers
    var result = Model.parseOverview(rawText)
    if (!result.ok) {
      root.errorText = Model.plainText(strings.t("error." + result.errorCode))
      return
    }
    var summary = result.summary
    if (root.hasLoaded) {
      var events = Model.findTransitions(previous, summary.servers)
      var notifyLimit = Math.min(events.length, 5)
      for (var i = 0; i < notifyLimit; i++) {
        root.notifyTransition(events[i])
      }
    }
    root.servers = summary.servers
    root.runningCount = summary.runningCount
    root.alertCount = summary.alertCount
    root.errorText = ""
    root.hasLoaded = true
  }

  function notifyTransition(event) {
    if (!event) return
    var title = ""
    var body = ""
    if (event.kind === "app-crashed") {
      title = strings.t("notify.appCrashed.title").arg(Model.plainText(event.app))
      body = strings.t("notify.appCrashed.body")
        .arg(Model.plainText(event.app))
        .arg(Model.plainText(event.server))
    } else if (event.kind === "server-unreachable") {
      title = strings.t("notify.serverUnreachable.title").arg(Model.plainText(event.server))
      body = strings.t("notify.serverUnreachable.body").arg(Model.plainText(event.server))
    } else {
      return
    }
    Quickshell.execDetached([
      "omarchy-notification-send",
      Model.plainText(title),
      Model.plainText(body, 240)
    ])
  }

  function openAppLogs(serverName, appName) {
    if (!Model.validName(serverName) || !Model.validName(appName)) return
    root.close()
    Quickshell.execDetached([
      "omarchy-launch-tui",
      "--app-id=org.omarchy.moin-logs",
      "--title=moin logs",
      "moin", "app", "logs", "--follow",
      "--app", appName,
      "--server", serverName
    ])
  }

  function openUrl(url) {
    if (!Model.validUrl(url)) return
    root.close()
    Quickshell.execDetached(["xdg-open", url])
  }

  function openApp(serverName, appName, primaryUrl) {
    var action = Model.appAction(serverName, appName, primaryUrl)
    if (action === "url") root.openUrl(primaryUrl)
    else if (action === "logs") root.openAppLogs(serverName, appName)
  }

  function openWeb() {
    root.close()
    Quickshell.execDetached([
      "omarchy-launch-tui",
      "--app-id=org.omarchy.moin-web",
      "--title=moin web",
      "moin", "web"
    ])
  }

  function openTui() {
    root.close()
    Quickshell.execDetached([
      "omarchy-launch-tui",
      "--app-id=org.omarchy.moin",
      "--title=moin",
      "moin"
    ])
  }

  function stateSymbol(appState) {
    if (appState === "running") return "●"
    if (appState === "stopped") return "○"
    return "✗"
  }

  function stateColor(appState) {
    if (appState === "running") return Commons.Color.accent
    if (appState === "stopped") return Commons.Color.muted
    return Commons.Color.urgent
  }

  Component.onCompleted: {
    if (root.bar) root.refresh()
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Process {
    id: queryProc
    running: false
    onStarted: root._queryStarted = true
    onRunningChanged: {
      if (!running && !root._queryStarted && root._abortReason === "") {
        timeoutTimer.stop()
        root._stdoutText = ""
        root._stderrText = ""
        root.errorText = Model.plainText(strings.t("error.failed").arg("not found"))
      }
    }
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        if (root._abortReason !== "") return
        if (root._stdoutText.length + chunk.length > Model.MAX_INPUT_BYTES) {
          root.abortQuery("tooLarge")
          return
        }
        root._stdoutText += chunk
      }
    }
    stderr: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        if (root._stderrText.length >= 512) return
        root._stderrText += chunk.slice(0, 512 - root._stderrText.length)
      }
    }
    onExited: function(exitCode) {
      timeoutTimer.stop()
      var out = root._stdoutText
      var err = Model.plainText(root._stderrText)
      var aborted = root._abortReason !== ""
      root._stdoutText = ""
      root._stderrText = ""
      if (aborted) return
      if (exitCode !== 0 && out.trim() === "") {
        root.errorText = Model.plainText(strings.t("error.failed").arg(err || String(exitCode)))
        return
      }
      if (err !== "" && out.trim() === "") {
        root.errorText = Model.plainText(strings.t("error.failed").arg(err))
        return
      }
      root.applyRawOutput(out)
    }
  }

  Timer {
    id: timeoutTimer
    interval: 15000
    repeat: false
    onTriggered: root.abortQuery("timeout")
  }

  Timer {
    id: autoRefreshTimer
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: root.autoRefresh
    onTriggered: root.refresh()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    active: root.hasCritical
    tooltipText: root.computedTooltip
    iconComponent: Component {
      Item {
        MoinIcon {
          anchors.centerIn: parent
          iconSize: button.iconSize
          color: button.active ? button.activeColor : button.foreground
          badgeColor: button.activeColor
          warning: root.hasCritical
        }
      }
    }
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.refresh()
      } else {
        var opening = !root.popupOpen
        root.popupOpen = opening
        if (opening) root.refresh()
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(contentColumn.implicitHeight)

    Column {
      id: contentColumn
      width: parent.width
      spacing: Style.space(8)

      RowLayout {
        width: parent.width
        spacing: Style.space(8)

        MoinIcon {
          Layout.alignment: Qt.AlignVCenter
          iconSize: Style.font.subtitle
          color: root.hasCritical ? Commons.Color.urgent : Commons.Color.popups.text
          badgeColor: Commons.Color.urgent
          warning: root.hasCritical
        }

        PlainText {
          Layout.fillWidth: true
          Layout.alignment: Qt.AlignVCenter
          text: strings.t("popup.title")
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        PlainText {
          Layout.alignment: Qt.AlignVCenter
          font.pixelSize: Style.font.bodySmall
          color: root.alertCount > 0 ? Commons.Color.urgent : Commons.Color.muted
          text: root.loading
            ? strings.t("popup.loading")
            : (root.servers.length > 0
              ? strings.tn("popup.servers", root.servers.length).arg(Commons.I18n.formatNumber(root.servers.length))
              : "")
        }

        Button {
          Layout.alignment: Qt.AlignVCenter
          iconText: root.glyphRefresh
          iconSpinning: root.loading
          tooltipText: Model.plainText(strings.t("popup.action.refresh"), 240)
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(4)
          foreground: Commons.Color.popups.text
          onClicked: root.refresh()
        }
      }

      PanelSeparator {
        foreground: Commons.Color.popups.text
      }

      PlainText {
        visible: root.errorText !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        font.pixelSize: Style.font.bodySmall
        color: Commons.Color.urgent
        text: root.glyphAlert + " " + root.errorText
      }

      Column {
        visible: root.errorText === "" && (!root.servers || root.servers.length === 0)
        width: parent.width
        spacing: Style.space(4)
        topPadding: Style.space(8)
        bottomPadding: Style.space(8)

        PlainText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          font.bold: true
          text: strings.t("popup.empty.title")
        }

        PlainText {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          font.pixelSize: Style.font.bodySmall
          color: Commons.Color.muted
          text: strings.t("popup.empty.hint")
        }
      }

      Flickable {
        id: serverScroll
        visible: root.servers && root.servers.length > 0
        width: parent.width
        height: Math.min(serverListColumn.implicitHeight, Style.space(340))
        contentHeight: serverListColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: serverListColumn
          width: serverScroll.width
          spacing: Style.space(10)

          Repeater {
            model: root.servers

            Column {
              id: serverBlock
              required property var modelData
              width: serverListColumn.width
              spacing: Style.space(4)

              RowLayout {
                width: parent.width
                spacing: Style.space(6)

                PlainText {
                  Layout.alignment: Qt.AlignVCenter
                  font.bold: true
                  color: serverBlock.modelData.unreachable ? Commons.Color.urgent : Commons.Color.popups.text
                  text: serverBlock.modelData.server
                }

                PlainText {
                  Layout.alignment: Qt.AlignVCenter
                  visible: !serverBlock.modelData.unreachable
                  font.pixelSize: Style.font.bodySmall
                  color: serverBlock.modelData.cloud ? Commons.Color.muted : Commons.Color.warning
                  text: serverBlock.modelData.cloud ? root.glyphCloudOn : root.glyphCloudOff
                }

                PlainText {
                  Layout.alignment: Qt.AlignVCenter
                  visible: !serverBlock.modelData.unreachable && serverBlock.modelData.outdated
                  font.pixelSize: Style.font.bodySmall
                  color: Commons.Color.warning
                  text: strings.t("popup.server.outdated").arg(serverBlock.modelData.latest || "")
                }

                PlainText {
                  Layout.alignment: Qt.AlignVCenter
                  visible: !serverBlock.modelData.unreachable && serverBlock.modelData.publicSsh
                  font.pixelSize: Style.font.bodySmall
                  color: Commons.Color.warning
                  text: strings.t("popup.server.publicSsh")
                }

                PlainText {
                  Layout.alignment: Qt.AlignVCenter
                  visible: serverBlock.modelData.unreachable
                  font.pixelSize: Style.font.bodySmall
                  color: Commons.Color.urgent
                  text: strings.t("popup.server.unreachable")
                }

                Item {
                  Layout.fillWidth: true
                }
              }

              PlainText {
                visible: serverBlock.modelData.unreachable && serverBlock.modelData.error !== ""
                width: parent.width
                leftPadding: Style.space(8)
                wrapMode: Text.WordWrap
                font.pixelSize: Style.font.bodySmall
                color: Commons.Color.muted
                text: serverBlock.modelData.error
              }

              PlainText {
                visible: !serverBlock.modelData.unreachable && (!serverBlock.modelData.apps || serverBlock.modelData.apps.length === 0)
                width: parent.width
                leftPadding: Style.space(8)
                font.pixelSize: Style.font.bodySmall
                color: Commons.Color.muted
                text: strings.t("popup.server.noApps")
              }

              Repeater {
                model: serverBlock.modelData.apps || []

                Rectangle {
                  id: appRow
                  required property var modelData
                  width: serverBlock.width
                  height: appRowContent.implicitHeight + Style.space(8)
                  radius: Style.cornerRadius
                  color: appMouse.containsMouse
                    ? Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent)
                    : "transparent"

                  Behavior on color {
                    ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
                  }

                  RowLayout {
                    id: appRowContent
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(8)
                    anchors.rightMargin: Style.space(4)
                    spacing: Style.space(6)

                    PlainText {
                      Layout.alignment: Qt.AlignVCenter
                      color: root.stateColor(appRow.modelData.appState)
                      text: root.stateSymbol(appRow.modelData.appState)
                    }

                    PlainText {
                      Layout.fillWidth: true
                      Layout.alignment: Qt.AlignVCenter
                      elide: Text.ElideRight
                      text: appRow.modelData.name
                    }

                    PlainText {
                      Layout.alignment: Qt.AlignVCenter
                      visible: appRow.modelData.deploy > 0
                      font.pixelSize: Style.font.bodySmall
                      color: Commons.Color.muted
                      text: "v" + Commons.I18n.formatNumber(appRow.modelData.deploy)
                    }

                    Button {
                      id: logsButton
                      Layout.alignment: Qt.AlignVCenter
                      visible: serverBlock.modelData.nameValid && appRow.modelData.nameValid
                      iconText: root.glyphConsole
                      iconSize: Style.font.bodySmall
                      horizontalPadding: Style.space(5)
                      verticalPadding: Style.space(3)
                      foreground: appRow.modelData.appState === "crashed"
                        ? Commons.Color.urgent
                        : Commons.Color.muted
                      accent: appRow.modelData.appState === "crashed"
                        ? Commons.Color.urgent
                        : Commons.Color.accent
                      tooltipText: Model.plainText(
                        strings.t("popup.app.openLogs").arg(appRow.modelData.name),
                        240
                      )
                      onClicked: root.openAppLogs(serverBlock.modelData.server, appRow.modelData.name)
                    }
                  }

                  MouseArea {
                    id: appMouse
                    readonly property string rowAction: Model.appAction(
                      serverBlock.modelData.server,
                      appRow.modelData.name,
                      appRow.modelData.primaryUrl
                    )
                    anchors.fill: parent
                    anchors.rightMargin: logsButton.visible ? logsButton.width + Style.space(8) : 0
                    hoverEnabled: true
                    cursorShape: rowAction !== "none"
                      ? Qt.PointingHandCursor
                      : Qt.ArrowCursor
                    onClicked: root.openApp(
                      serverBlock.modelData.server,
                      appRow.modelData.name,
                      appRow.modelData.primaryUrl
                    )

                    PanelToolTip {
                      visible: appMouse.containsMouse && appMouse.rowAction !== "none"
                      text: appMouse.rowAction === "url"
                        ? Model.plainText(strings.t("popup.app.openUrl").arg(appRow.modelData.primaryUrl), 240)
                        : Model.plainText(strings.t("popup.app.openLogs").arg(appRow.modelData.name), 240)
                    }
                  }
                }
              }
            }
          }
        }
      }

      PanelSeparator {
        foreground: Commons.Color.popups.text
      }

      Toggle {
        width: parent.width
        label: strings.t("popup.action.autoRefresh")
        description: strings.t("popup.action.autoRefreshDesc").arg(Commons.I18n.formatNumber(root.refreshIntervalSec))
        checked: root.autoRefresh
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        onClicked: root.autoRefresh = !root.autoRefresh
      }

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Button {
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          Layout.minimumWidth: 0
          horizontalPadding: Style.space(8)
          text: strings.t("popup.action.tui")
          iconText: root.glyphConsole
          fontSize: Style.font.bodySmall
          foreground: Commons.Color.popups.text
          bordered: true
          onClicked: root.openTui()
        }

        Button {
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          Layout.minimumWidth: 0
          horizontalPadding: Style.space(8)
          text: strings.t("popup.action.web")
          iconText: root.glyphWeb
          fontSize: Style.font.bodySmall
          foreground: Commons.Color.popups.text
          bordered: true
          onClicked: root.openWeb()
        }
      }
    }
  }
}

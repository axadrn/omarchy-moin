# axadrn.moin

Omarchy shell bar widget showing your [moin](https://moin.run) servers and apps via `moin --json`.

![moin Omarchy bar widget](preview.png)

## Features

- Clean bar icon when healthy; urgent color and badge dot when a server is unreachable, an app crashes, or a refresh fails.
- Popup card listing each server, app status (`●` running, `✗` crashed, `○` stopped), deploy version, and warnings (outdated daemon, public SSH, no cloud).
- Click an app row to open its validated `https://` URL in the browser (falls back to live logs if it has no URL).
- Click the terminal icon on the right of an app row to follow logs (`moin app logs --follow --app <app> --server <server>`); highlighted in urgent color when crashed.
- Footer actions: **TUI** (`moin`) and **Web UI** (`moin web`), plus header **Refresh** and toggleable **Auto-refresh** (off by default).
- Notifications on `running` → `crashed` app transitions and newly unreachable servers.

## Install

From a public Git repository:

```bash
omarchy plugin add https://github.com/axadrn/omarchy-moin --enable
```

Update later:

```bash
omarchy plugin update axadrn.moin
```

Remove:

```bash
omarchy plugin remove axadrn.moin
```

## Usage & configuration

- **Left-click** the bar icon to open or close the popup card (refreshes status automatically on open).
- **Right-click** the bar icon to refresh immediately.
- **Click an app row** to open its validated `https://` URL in your browser (or follow its live logs if it has no URL).
- **Click the terminal icon** on the right of an app row to stream its logs (`moin app logs --follow --app <app> --server <server>`) in a terminal. Crashed apps tint the icon urgent.
- **Auto-refresh** is off by default and can be toggled inside the popup card. Set `refreshIntervalSec` (clamped `15`–`3600`, default `60`) in your widget settings if you want another interval.
- **Web UI** launches `moin web` in a terminal.
- Requires the [`moin`](https://moin.run) CLI on `PATH` and `omarchy-launch-tui`.

## Add a language

Adding a new locale takes one JSON file, with no QML changes required:

1. Copy `i18n/en.json` to `i18n/<locale>.json` (using an Omarchy locale code from `$OMARCHY_PATH/default/i18n/locales.json`).
2. Translate the values while keeping every key and `%1` / `%2` placeholder intact.
3. Match the CLDR plural categories for your language from `$OMARCHY_PATH/shell/Commons/Plural.js` (for example, `ja`, `ko`, and `zh-CN` use only `other`; `pl` uses `one`, `few`, `many`, `other`; `fr`, `pt-BR`, `es-MX`, and `it` use `one`, `many`, `other`).

Omarchy automatically falls back from regional codes to the base language and then to `en.json` (for example, `pt-BR` → `pt` → `en.json`).

## Tests

```bash
node test_model.mjs
omarchy plugin validate ~/.config/omarchy/plugins/axadrn.moin
```

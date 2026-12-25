# omarchy-moin

Omarchy top-bar widget for [moin](https://moin.run). See every server and app at a glance via `moin --json`.

![moin Omarchy bar widget](preview.png)

## Install

Requires the [moin](https://moin.run) CLI on `PATH` and `omarchy-launch-tui`.

```bash
omarchy plugin add https://github.com/axadrn/omarchy-moin --enable
```

Update or remove:

```bash
omarchy plugin update axadrn.moin
omarchy plugin remove axadrn.moin
```

## What it does

- **Bar icon**: stays quiet when everything runs; turns urgent with a dot if an app crashes or a server is unreachable.
- **Left-click**: opens the popup with servers, apps, deploy versions, and warnings.
- **Right-click**: refreshes immediately.
- **Click an app**: opens its `https://` URL (or follows its logs if it has no URL).
- **Terminal icon**: streams live logs (`moin app logs --follow`) in a terminal.
- **Footer buttons**: open the TUI (`moin`) or local web UI (`moin web`).
- **Auto-refresh**: off by default; toggle in the popup (`refreshIntervalSec`, default `60`).

## Languages

Follows your Omarchy language live (`i18n/`). To add one, copy `i18n/en.json` to `i18n/<locale>.json` and keep all `%1` / `%2` placeholders.

## License

MIT ([LICENSE](LICENSE))

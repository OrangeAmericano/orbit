# Orbit user guide

[Back to Orbit](../README_EN.md) · [简体中文](guide.md)

[Install](#install-orbit) · [Menu bar](#menu-bar) · [Quotas](#reading-quotas) · [Forecasts and activity](#forecasts-activity-and-alerts) · [Balances](#provider-balances) · [Widgets](#desktop-widgets) · [Updates](#checking-for-updates) · [Data sources](#data-sources-and-limits) · [Privacy](#privacy-and-compatibility) · [Build and test](#building-and-testing)

## Install Orbit

Requires **macOS 14 or later** on a Mac with **Apple silicon**. Orbit defaults to English.

1. Download the file ending in `-arm64.dmg` and `SHA256SUMS.txt` from the [latest release](https://github.com/OrangeAmericano/orbit/releases/latest). Save both in the same folder and run `shasum -a 256 -c SHA256SUMS.txt` there to verify the download.
2. If upgrading, click **Quit** (退出 in older versions) in the lower-right corner of the Orbit or Agent Pulse Next panel. Wait for the menu bar icon to disappear. Open the new DMG, drag **Orbit.app** to **Applications**, and choose **Replace** if prompted.
3. Launch Orbit from Applications. Click the Orbit icon in the menu bar. For plan quotas, sign in to the relevant CLI on this Mac.

**Change the language**

Right-click the Orbit menu bar icon. In **Settings → General → Language** (设置 → 通用 → 语言), select **English** or **简体中文**. Orbit applies and saves your choice immediately. Desktop widgets switch languages on their next refresh.

> The app is signed ad hoc, without a Developer ID signature or Apple notarization. macOS may block the first launch. Check the source and checksum, then see [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445).

**Still seeing the old version?** The update button in v0.7.0 only opens the download page. Even after you replace the app, macOS may reuse the running copy. In Finder, select Orbit in Applications and press `⌘I` to check the version. If the file is current, quit Orbit and reopen that copy. If the file is older, repeat the replacement above. In the new app, check the version and build number under **Settings → General**.

## Using Orbit

- **Click the menu bar icon** to see today’s token count and the last seven days of usage. Hover over the chart to read a daily total. The rightmost point is today.
- **Click the status row** to open **Agent Activity**. Waiting sessions appear first. Click a token count for its exact value. Each row has a switch to show or hide that agent’s quota.
- **Right-click the menu bar icon** or click the gear in the main panel to open the settings window.

<details>
  <summary>View the overview and Agent Activity screenshots</summary>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/overview-dark.png">
    <img src="assets/overview-light.png" width="47%" alt="Overview with today’s tokens, the seven-day trend, and remaining quotas">
  </picture>
  &nbsp;
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/activity-dark.png">
    <img src="assets/activity-light.png" width="47%" alt="Agent status, daily tokens, and a quota switch on each row">
  </picture>
</p>
<p align="center">
  <em>Overview and Agent activity. Screenshots use sample data and include light and dark variants.</em>
</p>

</details>

| Settings page | What you can change |
| --- | --- |
| Menu Bar | Combine the status icon, status text, provider logo, and quota with a live preview. |
| General | Choose your language and appearance, toggle Low Power Mode, and check for updates. |
| Agent Quotas | Choose which agents show quotas. |
| Quota Forecast | Compare measured quota and projected depletion with the reset time. |
| Activity Timeline | Review running, overlapping, and waiting agents today or over the last three hours. |
| Quota Alerts | Configure low quota, early depletion, recovery and quiet hours. |
| Balances | Add, edit, or remove independent balance accounts. |

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/settings-dark.png">
    <img src="assets/settings-light.png" width="740" alt="Settings window with a menu bar preview and a choice of status icons">
  </picture>
</p>

### Menu bar

In **Settings → Menu Bar → Quota Format**, **Percent** is the default. It shows the remaining percentage for the five-hour window or the shortest available window. **Period** (such as `7d 75%`) and **Countdown** (such as `3d 75%`) show up to two windows. Countdowns show hours below one day, minutes below one hour, and `—` for missing or expired times. The provider logo accompanies the quota. Set **Rotation Interval** to 3, 5, 10, or 15 seconds.

Choose from 11 status icons. The default is **Satellite**. Hover over any icon to preview Run, Wait, and Idle for two seconds each. Click to change the menu bar icon.

<p align="center">
  <img src="assets/satellite.gif" width="384" alt="Satellite shows a stationary blue ring for Load, a fast orbit for Run, a slower orbit for Wait, and a white checkmark on green for Idle">
</p>

| Status | What it means | Satellite |
| --- | --- | --- |
| `Load` | Orbit is reading its first samples | Stationary blue ring |
| `Run` | An agent is working | A red-orange dot circles the ring every 1.2 seconds |
| `Wait` | An agent may need approval or input. Some tools also report this state while running. | An amber dot circles the ring every 3 seconds |
| `Idle` | No active session detected | Stationary white checkmark on green |

When the status changes from Run or Wait to Idle, Orbit draws the checkmark once and leaves it in place. If the first reading is Idle, the checkmark appears immediately. The checkmark alone cannot tell you whether a task succeeded.

The satellite uses the blue ring from the Orbit app icon. The monochrome rocket points up and to the right as it spins around its nose-to-tail axis. One turn takes about 1 second in Run, 2.2 seconds in Wait, and 5.3 seconds in Idle. The nozzle shows three, two, and one exhaust lines respectively. Other options include traffic lights, a light bulb, a pinwheel, gears, a terminal, an equalizer, bouncing balls, and a pixel bunny.

To use the orange tabby, select the cat under **Settings → Menu Bar → Icon Style**. The pixel tabby bounds along in Run, sits and raises a paw under a question mark in Wait, and strolls with its tail up in Idle. With Reduce Motion on, each state keeps a distinct still pose.

If you used Ring (圆环), Orbit (轨道), or Pulse (脉冲) in v0.8.2, the upgrade selects Satellite and keeps your other display preferences. Icon animations now follow the macOS Reduce Motion setting. The separate animation switch has been removed.

**Settings → General → Low Power Mode** is off by default. When enabled, all looping icons and hover previews play the full sequence at 80% speed. The satellite still draws its checkmark on completion. Both modes respect macOS Reduce Motion. Low Power Mode switches quotas at the usual interval without sliding and batches widget usage updates every 30 seconds. Orbit still requests an immediate refresh for status changes, new models and quota changes. Agent detection runs at the usual frequency.

### Reading quotas

<p align="center">
  <img src="assets/quota-time.png" width="460" alt="Quota periods on the left. Reset times on the right show 45m for a single quota and 59m and 3d for two quotas.">
</p>

Turn off an agent’s quota in **Agent Activity** or **Settings → Agent Quotas** to hide it in the menu bar, main panel, activity list, and desktop widgets. Status, token counts, and separate account balances remain visible. Orbit continues to query quotas in the background.

If you hid the entire quota column in an earlier version, the upgrade turns off all individual quota switches. When the menu bar is set to show only quotas and none are available, Orbit shows the status text.

Install and sign in to the relevant CLI on this Mac. Each provider row shows the **remaining** quota, with five-hour and weekly limits side by side when available. Click a window for the exact reset time. **Resets** shows the number of manual resets left. A zero means you’ve used them all. A dash means the CLI didn’t report a value.

**Grok Build** and Cursor share one row and one quota switch. Orbit combines their activity and daily tokens and prefers the Cursor CLI account’s plan quota. If no quota is available and `grok` is installed, Orbit checks the Grok CLI instead. To use your Cursor account, run `cursor-agent login` in Terminal and click refresh in the main panel. A desktop sign-in alone is insufficient.

### Forecasts, activity and alerts

Right-click the menu bar icon and open the pages under **Usage** in Settings. The main panel also links to forecasts and alerts. Open **Agent Activity** for the timeline shortcut.

**Quota Forecast** plots live readings for Codex, Antigravity and Grok Build. The dashed line projects recent consumption. A drop from 72% to 42% in an hour suggests about 84 minutes left at that rate. Check each window for separate limits. Under **Menu Bar → Quota Format**, select **Forecast** for a menu estimate such as `42% · ~1h24m`. Orbit prefers the five-hour window and shows only the percentage while collecting samples.

- Windows up to one day use the last hour. Longer windows use up to 24 hours. Estimates need at least three readings and a drop of two percentage points over at least five or thirty minutes respectively. A refill, reset, source change or gap over ten minutes restarts sampling.
- Usage can change. Session snapshots, stale readings and reset times alone cannot confirm recovery. Switching accounts with identical source, pool and reset details may mix readings.

**Activity Timeline** records while Orbit runs. Hover or drag the slider to inspect a moment. Running time counts each instant once. Parallel time counts periods with at least two distinct agents running and is included in running time. Waiting can include tool execution and can overlap running. Sleep, quitting and sample gaps over twelve seconds leave unrecorded intervals.

**Quota Alerts** are off by default. Enable a rule to request notification permission. Click **Preview Alert** to see a sample message locally. Low quota uses a selected threshold. Early depletion requires two consecutive projections. Recovery requires observing exhaustion followed by live confirmation that all relevant windows are usable. Alerts are deduplicated per type and cycle. Hiding an agent’s quota pauses its alerts. Local quiet hours can cross midnight. Orbit checks conditions again on the next live reading after quiet hours.

Quota samples and alert preferences stay in local preferences. The timeline keeps a rolling 24 hours of timestamps and agent states at `~/Library/Application Support/Orbit/activity-v1.json`. It excludes commands and conversations. Neither history is included in the widget snapshot.

### Provider balances

Open **Settings → Balances**. The form opens automatically the first time. For subsequent accounts, click **Add Provider**. Enter a display name and the full HTTPS balance endpoint, or click **Use CodeAPI** to fill in the preset URL. Check the address, enter your API key, and click **Verify and Save**.

The main panel lists balances by account and refreshes them every five minutes or on demand. Balances are independent of agents. Existing CodeAPI accounts keep their saved Keychain credentials. To rename an account, leave the key field blank when editing.

The endpoint must accept a GET request with a Bearer token and return a monetary balance in JSON. Supported examples include `{"balance": 12.34, "currency": "USD"}` and `{"data": {"available_balance": "12.34"}}`. These fields default to USD when the currency is missing. For `quota` or `remaining`, Orbit requires a currency to distinguish money from token counts, except at the preset CodeAPI endpoint.

### Desktop widgets

Right-click the desktop, choose **Edit Widgets**, then search for **Orbit**. All three sizes show the agent name and status, today’s token count, and a blue seven-day usage curve. The dot between the agent name and status turns red for Run, orange for Wait, green for Idle, and gray for Load.

Gaps in the curve indicate missing records. Below the chart, the widget shows quotas for up to two recently used providers with quota display enabled. The chart expands when you hide all quotas.

The percentage beside the curve compares today’s usage with the first day of the chart. Medium and large widgets also show quota reset countdowns. At the bottom of the large widget, a 16-week activity grid and active-day count sit on the left, with today’s top four models on the right. The active-day count can include earlier history.

Keep Orbit running to refresh the data. WidgetKit schedules updates. After two minutes without fresh data, the last update time replaces the live status.

If a widget stops updating after an upgrade, reopen Orbit. On launch, Orbit checks for a widget process left over from the previous version. If it finds one, it asks that process to quit and requests a refresh. Your widget stays in place.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/widget-large-dark.png">
    <img src="assets/widget-large-light.png" width="49%" alt="Large widget with activity and model totals">
  </picture>
</p>

<details>
  <summary>Show the small and medium desktop widgets</summary>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/widget-small-dark.png">
    <img src="assets/widget-small-light.png" width="27%" alt="Small desktop widget">
  </picture>
  &nbsp;
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/widget-medium-dark.png">
    <img src="assets/widget-medium-light.png" width="58%" alt="Medium desktop widget">
  </picture>
</p>

</details>

## Checking for updates

Orbit checks [GitHub Releases](https://github.com/OrangeAmericano/orbit/releases) at launch and every six hours. In **Settings → General**, you can disable automatic checks or check manually. Background checks only notify you. Click **Update and Restart** to download and verify the package, replace the current app, and reopen Orbit. You can cancel the download or close the panel and let it continue. Release notes open separately.

Older versions need one manual upgrade to get this feature. Run Orbit from a writable Applications folder. If the Apple Silicon package or verification data is missing, Orbit offers a manual download. You can retry a failed update or download it manually. If the new app exits immediately, the helper tries to restore and reopen the previous version.

Orbit checks GitHub's file size and SHA-256, the app and widget identifiers and versions, system compatibility, and code signatures. Current builds use ad hoc signatures. The checks rely on this GitHub repository and cannot independently authenticate the publisher.

Orbit uses GitHub’s [latest release API](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) and accepts stable tags in the form `vX.Y.Z` with a matching HTTPS release page in this repository. Requests exclude account credentials, session data, and local paths.

## Data sources and limits

Orbit can miss brief requests or changes in CLI output formats. Check your provider’s billing records for exact charges.

| Agent | Activity and token data |
| --- | --- |
| Codex | Checks local sessions about every three seconds. After 15 minutes without activity, the session appears idle. Counts unique `token_count` events from active and archived sessions, skipping replayed events from forks. The main panel shows Orca (including `orca_desktop`) or T3 Code only when Codex alone is active and session metadata identifies the client. |
| Antigravity CLI | Every 750 ms, checks session locks for the CLI or open conversation databases for T3 Code ACP against the corresponding `conversation_summaries.db`. Reads generation metadata in `conversations` under `~/.gemini/antigravity-cli` and `~/.t3/userdata/providers/antigravity/<hash>/antigravity-acp`. Deduplicates by message ID and counts input, output, cache reads, and cache writes. Output includes thinking tokens. |
| Grok Build | Reads `events.jsonl` and `updates.jsonl` under `~/.grok/sessions`. Without fresh events, running status expires after two minutes and waiting status after 15 minutes. Orbit marks context-based estimates with **≈**. They can decrease after context compaction. |
| Claude Code and Gemini CLI | Reads local session records and tool events. Repeated Claude message updates count once. Gemini supports JSON and JSONL. |
| OpenCode and Hermes | Reads local SQLite databases. OpenCode tracks session, message, and tool state for clients including T3 Code and deduplicates usage by message ID across legacy and V2 tables. Hermes assigns usage to the last activity for each model in a session, which can shift counts across midnight. |
| Pi and Oh My Pi | Reads local JSONL events, including model and cache usage, and accounts for branches and duplicate records. |
| Cursor, GitHub Copilot, and Kiro | Infers activity from local turns, file changes, and commands. Kiro also has a local token table. Copilot tokens and past days of Cursor usage require the optional history file. |

### Quota sources

- **Codex** — Orbit queries `account/rateLimits/read` through `codex app-server --stdio` about once a minute. If that fails, it can display a timestamped session snapshot up to 30 minutes old. Expired windows are dropped. Snapshots cannot supply manual reset counts.
- **Antigravity** — Only `agy usage --json` supplies quotas. Orbit prefers the Gemini pool and otherwise uses the first valid pool. It never adds pools together. CLI metadata and `agy conversations list` supply activity times.
- **Cursor** — Orbit automatically queries the CLI account’s current billing cycle and token totals since local midnight. It uses the reported plan percentage or, if absent, included spend divided by the plan limit. On-demand spending is excluded. Daily input, output, cache read and cache write tokens can still appear when plan data is missing. The larger of the online and historical daily counts is used.
- **Grok Build** — If the Cursor query yields no quota, Orbit tries `grok usage --json`, then the billing query in `grok agent stdio`. As a fallback, it can run the dashboard’s `/usage` command in a separate terminal session inside an already trusted directory. It leaves existing terminals alone, never approves trust prompts, and discards terminal output. If no quota is available, the main panel explains why and the quota carousel and widgets skip Grok.

The Grok Build row refreshes roughly every three minutes when quota is available. After an error, Orbit usually retries in five minutes. Sign-in, subscription, team-managed quota, or trusted directory restrictions can extend that interval to an hour. Click refresh to retry sooner.

Grok parser tests use CLI help and public [CLI output examples](https://github.com/steipete/CodexBar/blob/main/Tests/CodexBarTests/GrokUsageCommandTests.swift) and [ACP response examples](https://github.com/steipete/CodexBar/blob/main/Tests/CodexBarTests/GrokACPUnknownUsageTests.swift).

### How daily totals work

Orbit groups usage by local date and source. It can supplement the `days` entries in `~/Library/Application Support/Token Monitor/daily-history-calendars.json` with newer local events. When only session totals exist, Orbit takes the larger of the historical and local counts for today. File timestamps can cause a brief discrepancy during refresh. For Grok, the estimate uses the most recent context size per session, so it cannot reconstruct per-turn charges.

Days with no records inside the observed range count as zero. Dates outside that range stay blank. For Codex, Orbit reads `~/.codex/sessions` by default and honors an absolute `CODEX_HOME` path. It may skip malformed records or lines over 1 MiB.

## Privacy and compatibility

Each CLI handles sign-in. **Starting in v0.8.2, Orbit queries Cursor usage automatically, regardless of the previous switch setting.** When it detects a Cursor or Grok command, data directory, or activity record, Orbit attempts to read the Cursor CLI access token from macOS Keychain. It uses the token only for `GetCurrentPeriodUsage` and `GetAggregatedUsageEvents` at `https://api2.cursor.sh`. Orbit never saves the token, reads the refresh token, or decrypts the desktop login. Changes to Cursor’s endpoints may affect availability.

Orbit sends each key to the configured endpoint when verifying or refreshing a balance. Check the domain before entering a key. The CodeAPI preset uses `https://codeapi.nexita.net/v1/usage`. URLs cannot contain credentials, query strings, or fragments. Orbit does not follow redirects. Add a new provider to change the endpoint.

Orbit stores display names and endpoints in local preferences and keeps each key in a separate login Keychain item on this Mac. A failed replacement leaves the previous key in place. Removing a provider deletes its Keychain item. Neither keys nor balances appear in display preferences or widget snapshots.

Orbit writes the widget snapshot to `~/Library/Application Support/Agent Pulse Next/glance.json` with owner-only permissions (`0600`). It contains your language preference, status text, visible quota windows, usage history, model totals, and timestamps. It excludes messages, tool arguments, session titles, and login credentials. The widget extension has read-only access to this directory.

Orbit was previously called Agent Pulse Next. It keeps the original data directory and bundle identifiers so upgrades preserve menu bar placement, display preferences, and existing widgets.

## Building and testing

Use a Mac with Apple silicon, macOS 14 or later, and Command Line Tools with Swift 6. Run these commands from the repository root.

```sh
./build.sh
open "out/Orbit.app"
```

Run `./package.sh` to rebuild and create a DMG and `SHA256SUMS.txt` in `out/release/`. The build uses ad hoc signatures for the app, relaunch helper, and widget.

```sh
./test.sh
codesign --verify --strict --deep "out/Orbit.app"
```

The default tests use synthetic data and temporary files. They check 72 frames per icon in each of three states (Run, Wait, and Idle), for a total of 2,376 frames across 11 icons. They also cover all three widget sizes and write menu bar, panel, and widget previews to `out/`.

For optional checks against local sessions, installed CLIs, and GitHub, run `./test.sh --live`. To report data availability once without opening a menu item or writing a widget snapshot, run `out/Orbit.app/Contents/MacOS/Orbit --inspect`.

Run `./test.sh --dmg out/release/Orbit-X.Y.Z-arm64.dmg X.Y.Z` with the actual version to test package validation, replacement, and rollback in a temporary directory. This test leaves the installed app untouched.

To monitor local builds, run `./build.sh --register-local-updates` once. It records the path to `out/Orbit.app` in `local-build.txt` in the app’s data directory. Orbit compares the bundle identifier, version, and build number. Clicking an update for a local build reveals it in Finder.

### Project layout and credits

- `App/` contains the AppKit menu bar item, SwiftUI panels, preferences, and refresh scheduling.
- `Readers/` reads local sessions and queries the CLIs. `Shared/` defines the data shared with the widget.
- `Widget/` implements the three WidgetKit sizes. `Project/` and `Tooling/` contain the build configuration and icon packaging code.
- Provider logos come from [Lobe Icons](https://github.com/lobehub/lobe-icons). See the [bundled MIT license](../Project/LobeIcons-LICENSE.txt).

## Support Orbit

If Orbit helps you, you can support ongoing development via WeChat Pay.

<details>
  <summary>Show the WeChat Pay collection code</summary>

  <p align="center">
    <img src="assets/wechat-pay.jpg" width="320" alt="WeChat Pay collection code for supporting Orbit">
  </p>
</details>

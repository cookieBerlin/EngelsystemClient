# 0017. Slim simulators (simslim) as the default for local test runs

- **Status**: Accepted
- **Date**: 2026-12-28

## Context

Simulators use much of the memory of the development Mac (M2, 16 GB): starting one stock iPhone and one stock Watch
simulator together pushed the load average above 700 and the Mac into swap.
[simslim](https://github.com/MobAI-App/simslim) (MIT) turns off background services inside a single simulator. A trial
on 2026-12-28 (simslim 0.19.1, iOS/watchOS 27.2, same builds, one simulator at a time) compared two stock runs with one
slim run:

| | Stock | Slim |
|---|---|---|
| iPhone, memory after boot | 1.6 / 1.5 GB | 1.0 GB |
| iPhone, memory after the UI tests | 3.0 / 2.7 GB | 1.7 GB |
| Watch, memory after boot | 1.05 / 1.0 GB | 0.7 GB |
| iOS UI tests | 631 / 492 s | 412 s |
| iOS unit tests | 49 / 67 s | 80 s |

The unit tests and the coverage gates passed in both states. Times depend heavily on what else the Mac is doing.

## Decision

- Local test runs use two dedicated simulators, `iPhone 17 (slim)` and `Apple Watch Series 12 46mm (slim)`, created by
  `Scripts/setup-slim-simulators.sh`. The coverage scripts pick them by default through `Scripts/test-simulator.sh`.
- `Scripts/simslim-profile.json` keeps the services behind CloudKit, push, widgets/complication and WatchConnectivity.
- **simslim stays optional.** Without it, or without the slim simulators, the scripts use the stock simulators and say
  so. It is a development tool only: nothing of it is linked into or shipped with the apps.
- **Stock simulators** remain in use for the check before a release (`STOCK_SIMULATORS=1`) and for all screenshots.
- Not used: `simslim watch` and its Homebrew service (they slim *every* simulator, including the screenshot ones) and
  `simslim auto` (replaces system service jobs and loads its own library into them).

## Consequences

- About 30 to 40 % less memory per simulator; the speed gain is smaller and less certain.
- A slim simulator can hide a problem: during the trial one UI test failed on stock services with a fresh install and
  passed on the slim simulator. This is why the release check uses stock simulators.
- A failure that only happens on a slim simulator may come from a disabled service; repeat it with `STOCK_SIMULATORS=1`
  before looking for a bug in the app.
- Not tried: real iCloud sync, the complication and the iPhone–Watch connection on slim simulators.
- simslim is young and changes quickly; repeat the comparison if results change after an update.

# Architecture Decision Records

Started 2026-10-09. Records significant architectural decisions made
from this point forward — context, the decision itself, and the
consequences/trade-offs accepted. Decisions made before this date were
recorded retroactively (0003–0008, 2026-10-12) as short summaries that
link to the original narrative in [`../architecture.md`](../architecture.md)
and [`../history.md`](../history.md), which stay as written.

## When to write one

Write an ADR when a decision has real trade-offs worth a future session
understanding *why* — not for routine implementation choices that
[`../features.md`](../features.md) already
documents fine on its own. Rule of thumb: if reversing the decision
later would require re-deriving the reasoning from scratch, it belongs
here.

## Format

One file per decision, numbered sequentially:
`NNNN-short-kebab-case-title.md`. Copy [`template.md`](template.md).

A superseded ADR is **not** deleted or edited to reflect the new
decision — add a new ADR, and change the old one's `Status` line to
point at it, so the history of *why things changed* stays readable.

## Index

| ADR | Title | Status |
|-----|-------|--------|
| [0001](0001-github-pages-over-wiki-for-legal-pages.md) | GitHub Pages (not a Wiki) for the Privacy Policy/Support pages | Accepted |
| [0002](0002-adopt-structured-documentation-layout.md) | Adopt a structured documentation layout and working rules | Accepted |
| [0003](0003-generated-dtos-from-openapi.md) | DTOs generated from the OpenAPI spec, never hand-written | Accepted |
| [0004](0004-swiftdata-cloudkit-for-instance-metadata-only.md) | SwiftData with CloudKit for `Instance` metadata only | Accepted |
| [0005](0005-watch-standalone-watchconnectivity-as-nudge.md) | Watch app is standalone; WatchConnectivity only as an optional nudge | Accepted |
| [0006](0006-messages-live-only-with-capability-probe.md) | Messages are live-only and gated by a runtime capability probe | Accepted |
| [0007](0007-demo-mode-via-sentinel-url.md) | Demo mode through a sentinel base URL inside `APIClient` | Accepted |
| [0008](0008-local-notifications-only.md) | Shift reminders as local notifications only | Accepted |
| [0009](0009-full-line-coverage-gate.md) | 100 % line coverage gate for non-excluded code | Accepted |
| [0010](0010-swiftui-views-excluded-logic-extracted.md) | SwiftUI view bodies are excluded from the coverage gate; their logic is extracted and tested | Accepted |
| [0011](0011-native-tooling-for-app-store-screenshots.md) | Native tooling and Debug-only launch arguments for App Store screenshots | Accepted |
| [0012](0012-own-bootstrap-layout-for-the-pages-site.md) | Own self-hosted Bootstrap 5 layout for the GitHub Pages site | Accepted |
| [0014](0014-embedded-map-web-view.md) | Optional embedded map view for location map links | Accepted |
| [0015](0015-per-feature-server-compatibility-and-instance-feature-list.md) | Per-feature server compatibility and a feature list per instance | Proposed |
| [0016](0016-exports-as-fallback-without-api-privilege.md) | Older exports as a fallback for accounts without the `api` privilege | Accepted |
| [0017](0017-slim-simulators-for-local-tests.md) | Slim simulators (simslim) as the default for local test runs | Accepted |
| [0018](0018-testflight-upload-from-a-script.md) | TestFlight builds are archived and uploaded by a local script | Accepted |
| [0013](0013-temporary-device-local-server-capabilities.md) | Temporary, device-local server capabilities for features of unmerged Engelsystem PRs | Accepted (temporary) |

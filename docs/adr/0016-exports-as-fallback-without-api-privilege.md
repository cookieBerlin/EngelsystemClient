# 0016. Older exports as a fallback for accounts without the `api` privilege

- **Status**: Accepted
- **Date**: 2026-12-28

## Context

Upstream Engelsystem answers every data request below `/api/v0-beta` with 403 unless the account holds the `api`
privilege. By default only the groups "API" and "Bureaucrat" have it, so for a regular angel the app stayed empty (seen at
40C3). Pull request #1709 would change this, but it is not part of upstream, and the app has to be useful until that
changes.

Engelsystem also has older exports outside the API: `/shifts-json-export` (the own shifts, made for the Fahrplan app) and
`/atom` (news). They have their own privileges (`shifts_json_export`, `atom`), which the default group "Angel" holds, and accept
the same key in the `x-api-key` header.

## Decision

- The API always comes first. Only when it answers **403** does the app read the export for **shifts** and **news**.
- A 403, a 404 or a web page instead of the export leaves the API's 403 as the answer (hidden silently, ADR 0015). Other
  failures of the export are real errors.
- The exports are mapped to the generated `Shift` and `News` types with the same ids as the API, so caching, reminders, the
  Watch and notifications work unchanged and nothing is duplicated when an account gets API access later.
- From the shift export only the keys that upstream documents as stable are read.
- News are requested twice (`meetings=0` and `meetings=1`), because the feed marks a meeting only by a translated title prefix.
- The shift export also supplies the own sign-up comment and, when the locations list is refused, the locations of the own shifts.
- Exception to ADR 0015's silent hiding: when neither shifts nor news can be read in any way, the main page says so.
- A new state `FeatureState.limited` tells the user in the Features list that less detail is available.

## Consequences

- Regular angels see their shifts (with location, shift type and descriptions) and get reminders and news without any change
  on the server.
- Not available this way: the team and the angel type of a shift, the sign-out deadline, pinned/highlighted news and comments,
  the profile, work logs, locations without an own shift, descriptions of locations and messages. The feed holds only the latest posts (server setting, 10 by default,
  for news and for meetings).
- Two hand-written parsers exist next to the generated DTOs (ADR 0003), because the exports are not part of `openapi.yml`.
- An account without `api` costs one refused request more per list and sync.
- The fallback can be removed when regular accounts can read the API.

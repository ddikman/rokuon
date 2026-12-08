## What changed

<!-- One or two sentences on what this PR changes. -->

## Why

<!-- The problem or feature behind it. Link the issue or the spec section if there is one. -->

## How it was tested

<!-- The commands you ran (make lint, make test, make app) and, for UI changes, the preview scenes you looked at. -->

## Definition of Done

Mirrors the Definition of Done in `AGENTS.md`. Tick what applies and explain anything left unticked.

- [ ] `make lint` exits 0 and `make build` prints no warnings
- [ ] `make test` passes with no warnings or stray prints, and every new behaviour has a test that went red first
- [ ] `make app` succeeds when you touched `App/`, `Package.swift` or `AppFeature`
- [ ] UI changes: scenes rendered with `make previews` and the PNGs looked at
- [ ] Colours, spacing, radii and fonts come from tokens; every control is labelled; Reduce Motion is honoured
- [ ] Shipping code has no force unwraps, `try!`, `fatalError` or `print`; diagnostics go through `Logger`
- [ ] No code path overwrites or deletes a user's file
- [ ] No dependency was added and no target dependency changed without an approved ADR
- [ ] Docs match the change (`docs/architecture.md`, an ADR, the README)
- [ ] Commits are Conventional and on the current branch

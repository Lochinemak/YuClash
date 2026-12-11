# AGENTS.md

This file is the entry point for AI coding agents working in this repository. Keep it small: each rule below is the
one-line form, and its explanation lives in the linked `.agents/` file.

## Start Here

Read these files before making changes:

- [.agents/project.md](.agents/project.md): project overview, versions, and build dependencies.
- [.agents/commands.md](.agents/commands.md): build, development, code generation, and test commands.
- [.agents/rules.md](.agents/rules.md): lint, testing, generated-code, and workflow rules.

Read these only when the task touches their area:

- [.agents/architecture.md](.agents/architecture.md): core integration, providers, database, managers, build system, and
  local plugins.
- [.agents/upstream-sync.md](.agents/upstream-sync.md): how upstream's `main` and `dev` relate, and why this fork
  tracks `upstream/main` only.
- [.agents/setting-changes.md](.agents/setting-changes.md): whether a changed setting is patched live, re-applies the
  profile, or asks for an Android VPN restart.
- [.agents/surfaces.md](.agents/surfaces.md): fill levels, selection and status colors, and the few borders that
  remain, for any change to how a surface is colored.
- [.agents/ios-measurements.md](.agents/ios-measurements.md): measured iOS values the iOS-style surfaces and motion
  follow, and the deliberate deviations from them.
- [.agents/agent-config.md](.agents/agent-config.md): where agent guidance belongs, the repo skills in
  `.agents/skills/`, and worktree hygiene.
- [.agents/flutter-upgrade.md](.agents/flutter-upgrade.md): SDK-pinned workarounds to recheck before changing the
  Flutter version.

## Highest Priority Rules

- When the user explicitly requests a scoped, low-risk change, inspect the relevant context and implement it directly.
  Do not require brainstorming, design documents, implementation plans, multiple-option proposals, or repeated confirmation.
  Ask only when material ambiguity, destructive impact, additional authority, or scope expansion could change the result.
- The request sets the scope. A pre-existing bug, cleanup, or refactor the task did not ask for is a follow-up in the
  summary, not part of the change. Edit a file surgically when a rewrite would give the same result, keep scratch checks
  out of the repository, and commit tests only where the task asks for them or the neighbouring code already keeps them.
- Do not add code or configuration comments unless the user explicitly asks for comments. This includes explanatory,
  narrative, TODO, and documentation comments. Never annotate line by line; comments belong only at the few key points
  that cannot be understood without one, and there you must propose the exact text and wait for approval. Delete
  commented-out code and stale notes whenever you touch the surrounding code. Put assertable behavior in a test,
  repository-wide invariants in `.agents/`, and keep a comment only for a fact that is local to one call site.
  See [.agents/rules.md](.agents/rules.md) for the full policy.
- Start YuClash on the host only as a safe mode build, and end only processes you started, by recorded pid. Never
  kill a YuClash instance by name; the user's own instance is not yours to close. See
  [.agents/rules.md](.agents/rules.md).
- Use `flutter test`, not `dart test`, because models pull in Flutter types.
- Use a Flutter that matches CI's `FLUTTER_VERSION` in `.github/workflows/build.yaml` (currently 3.50.0). There is no
  `.fvmrc`; an older SDK cannot even resolve this project's dependencies.
- After every Android release build, preserve the R8 mapping that covers app and bundled `service` code by copying
  `build/app/outputs/mapping/release/mapping.txt` beside the release artifact as `app-release-mapping.txt`.
- Unit and widget tests are allowed. Add focused tests when they protect changed behavior or integration contracts.
- Run code generation after modifying models, providers, or database schema.
- Do not manually edit generated files.
- Preserve lifecycle ownership: desktop Core process convergence belongs to `lib/core/desktop/`; Android service intent
  arbitration belongs to `ServiceState`. UI/provider code may request a transition but must not become a second source of
  truth.
- Keep start/stop/restart paths latest-intent-safe. Flutter-to-Android service commands are deliberately optimistic, while
  native state serializes the actual work; desktop lifecycle results distinguish applied, coalesced, and superseded
  requests.
- Never write machine-local identifiers into the repository: the home directory or user name, an absolute checkout
  path, the host name, or a personal email. Use `$HOME`, a repository-relative path, or a placeholder.
- Round every corner with a superellipse, pills included: `AppShape`/`AppRadius` tokens from `prism_ui/lib/shape.dart`,
  never `StadiumBorder`, `RoundedRectangleBorder`, `ClipRRect`, `drawRRect`, or a `borderRadius` on `BoxDecoration` or
  `InkWell`. `test/lint/superellipse_corners_test.dart` enforces it; see the Corner Radius section of
  [.agents/rules.md](.agents/rules.md).
- Keep the UI isolate within its frame: work that grows with user data and can exceed about 8 ms on the largest
  expected data runs in an isolate, once its algorithm is linear or cached. See the UI Isolate Work section of
  [.agents/rules.md](.agents/rules.md).
- Follow `lint_options.yaml` (included by every `analysis_options.yaml`), especially single quotes, trailing commas, `child:` last, no `print()`, const/final
  preferences, and declared return types.
- Before reporting a change done, run `flutter pub get`, `flutter analyze --no-fatal-infos`, and the `flutter test`
  suites that cover it, as CI does. If a toolchain the build hook needs is missing (Go, and on Linux and Windows
  cargo), say which check was skipped rather than dropping it silently.

## Repo Skills

Use the skills in `.agents/skills/` when a task matches their descriptions; `.claude/skills/` symlinks expose them to
Claude Code. They cover localization, UI work, UI performance, core/platform changes, and pre-commit structural review.

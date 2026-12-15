# Versioning Policy

Butterfly follows **Semantic Versioning (`MAJOR.MINOR.PATCH`)** across all workspace packages (`apps/mobile`, `apps/web`, `apps/sync_host`, `packages/core`, `packages/theme`, `packages/ui/compact`, `packages/ui/wide`).

Android `versionCode` is automatically derived in `apps/mobile/android/app/build.gradle.kts` as:

```text
versionCode = MAJOR * 10000 + MINOR * 100 + PATCH
```

For example, `1.2.3` produces `versionCode = 10203`.

## When to Bump Each Segment

| Segment | Format | When to Bump | Examples |
| :--- | :--- | :--- | :--- |
| **MAJOR** | `X.0.0` | Breaking changes, major architectural rewrites, or incompatible DB/backup format overhauls. | `1.0.0` -> `2.0.0` (breaking storage or sync format overhaul) |
| **MINOR** | `1.X.0` | Brand-new user-facing features, new screens/modules, or major new capabilities. | `1.1.0` (new analytics module or workflow) |
| **PATCH** | `1.0.X` | Bug fixes, UX/UI polish, parser/provider updates, and follow-up refinements to an existing feature. | `1.0.1` (notification parser fix or UI refinement) |

## Release Checklist

1. Ensure `dart analyze --fatal-infos --fatal-warnings`, `dart run tool/check_ui_repo_guard.dart`, `dart test packages/core/test`, `dart test apps/sync_host/test`, and `(cd apps/mobile && flutter test)` all pass.
2. Bump `version:` in lockstep across all 7 workspace `pubspec.yaml` files.
3. Add a human-readable release overview at `docs/releases/vX.Y.Z.md` (published automatically as the GitHub Release body and displayed in the in-app **App Updates** screen).
4. Commit with a clear `Release vX.Y.Z: ...` message.
5. Create and push tag `vX.Y.Z` to trigger `.github/workflows/release.yml`.

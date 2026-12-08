# Versioning Policy

Butterfly follows **Semantic Versioning (`MAJOR.MINOR.PATCH`)** across all workspace packages (`apps/mobile`, `apps/web`, `packages/core`, `packages/theme`, `packages/ui/compact`, `packages/ui/wide`).

Android `versionCode` is automatically derived in `apps/mobile/android/app/build.gradle.kts` as:

```text
versionCode = MAJOR * 10000 + MINOR * 100 + PATCH
```

For example, `2.5.1` produces `versionCode = 20501`.

## When to Bump Each Segment

| Segment | Format | When to Bump | Examples |
| :--- | :--- | :--- | :--- |
| **MAJOR** | `X.0.0` | Breaking changes, major architectural rewrites, or incompatible DB/backup format overhauls. | `1.x` -> `2.0.0` (double-entry ledger & monorepo rewrite) |
| **MINOR** | `2.X.0` | Brand-new user-facing features, new screens/modules, or major new capabilities. | `2.4.0` (True OLED + compact finance UI), `2.5.0` (Wallet reconciliation) |
| **PATCH** | `2.5.X` | Bug fixes, UX/UI polish, parser/provider updates, and follow-up refinements to an existing feature. | `2.2.1` (notification capture fixes), `2.5.1` (automated split CC payment & Available Limit input in Reconcile) |

## Release Checklist

1. Ensure `dart analyze --fatal-infos --fatal-warnings`, `dart test packages/core/test`, and `(cd apps/mobile && flutter test)` all pass.
2. Bump `version:` in lockstep across all 6 workspace `pubspec.yaml` files.
3. Add a human-readable release overview at `docs/releases/vX.Y.Z.md` (published automatically as the GitHub Release body and displayed in the in-app **App Updates** screen).
4. Commit with a clear `Release vX.Y.Z: ...` message.
5. Create and push tag `vX.Y.Z` to trigger `.github/workflows/release.yml`.

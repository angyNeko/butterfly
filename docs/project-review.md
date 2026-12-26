# Project Review — Butterfly (Red Cracker) v1.1.5

**Scope:** Full-stack review of the 7-package Dart/Flutter pub workspace (`packages/core`, `packages/theme`, `packages/ui/{compact,wide}`, `apps/mobile`, `apps/web`, `apps/sync_host`), Android native Kotlin layer (`apps/mobile/android`), CI/CD workflows, and test suites.

---

## 1. Live Verification Summary

| Check | Command | Result |
| --- | --- | --- |
| Static analysis | `dart analyze --fatal-infos --fatal-warnings` | **Pass** (`0` issues across all 7 packages) |
| UI/repo boundary guard | `dart run tool/check_ui_repo_guard.dart` | **Pass** (68 UI files checked; 85 legacy `*RepositoryProvider` refs across 16 allowlisted files) |
| Secret / legacy tracking | `git ls-files "*.jks" "*key.properties*" "android/*"` | **Pass** (none tracked) |
| Core unit tests | `dart test packages/core/test` | **Pass** (`187/187`) |
| Sync host tests | `dart test apps/sync_host/test` | **Pass** (`4/4` — includes CSRF/Origin/Token/WS/body-cap & client-proof-first pairing checks) |
| Theme widget tests | `flutter test` in `packages/theme` | **Pass** (`10/10` — fixed `'Cards & Loans'` legend assertion and added to CI) |
| Compact UI tests | `flutter test` in `packages/ui/compact` | **Pass** (`1/1` — baseline suite added and wired to CI) |
| Wide UI tests | `flutter test` in `packages/ui/wide` | **Pass** (`1/1` — baseline suite added and wired to CI) |
| Web tests | `flutter test` in `apps/web` | **Pass** (`3/3` — `MockButterflyBackend` ledger invariant suite added and wired to CI) |
| Mobile tests | `flutter test` in `apps/mobile` | **Pass** (`137/137` — includes OTA SHA-256/host checks, 3DS OTP rejection, draft/scenario restore & payslip FK tests) |

---

## 2. Architectural Strengths

- **Clean monorepo boundaries:** Lockstep `version: 1.1.5` across all 7 workspace packages, zero Flutter/`dart:io` imports in `packages/core`, zero cross-imports between `packages/ui/compact` and `packages/ui/wide`, and a ratcheting guard script (`tool/check_ui_repo_guard.dart`).
- **Sound double-entry ledger core:** Integer minor-unit math (`BigInt` / Hamilton splits in `packages/core/lib/money/money.dart:313-363`), immutable posted entries with `voidAndRepost`, SQLite `CHECK` constraints + WAL/FK pragmas (`apps/mobile/lib/db/tables.dart:279-302`), and materialized `daily_ledger_rollups`.
- **Solid Android 14+ (`minSdk = 34`) baseline:** `android:allowBackup="false"`, `auto` vs `standard` flavor split, `PendingIntent.FLAG_IMMUTABLE`, `FileProvider`-backed widget gauge PNGs (`WidgetDataStore.kt:404-433`), and secrets stored in `FlutterSecureStorage`.

---

## 3. High-Severity Findings

### 3.1 Security & Privacy

#### 1. LAN Sync Offline 6-Digit PIN Brute-Force Oracle & Pre-Auth Nonce Poisoning
- **Locations:**
  - `apps/sync_host/lib/sync_host_server.dart:501-603`
  - `packages/core/lib/sync/lan_sync_crypto.dart:65-107, 206-219, 233`
- **Issue:**
  - `/api/lan/pair/init` returns `serverEphemeralPubKeyB64`, `serverNonceB64`, and `serverProofB64` *before* the client proves knowledge of the 6-digit PIN, with no rate limit or challenge cap. A single HTTP request lets any attacker on the same Wi-Fi brute-force all $10^6$ PINs offline in milliseconds.
  - `decryptEnvelope` records nonces in `LanSyncNonceReplayGuard` *before* AES-GCM tag verification, and `_seen` has no size cap (pre-auth replay/memory-exhaustion vector).
- **Remediation:** Require client proof before returning server proof (or use a PAKE such as SPAKE2), enforce strict per-IP rate limiting and short challenge TTLs/caps, and record nonces *only after* authenticated decryption succeeds with a bounded LRU/ring buffer.

#### 2. Localhost CSRF, CSWSH & Unbounded Body DoS (`apps/sync_host`)
- **Location:** `apps/sync_host/lib/sync_host_server.dart:213-301, 422-443, 1049-1057`
- **Issue:**
  - `POST /api/web/reset` and `POST /api/web/sync` on `127.0.0.1:48764` have no auth token, do not reject non-loopback `Origin` headers, and do not enforce `Content-Type: application/json`. Any visited webpage can issue `fetch(..., { mode: 'no-cors' })` to wipe or poison the local host store, which then syncs to the phone.
  - `/api/web/ws` skips `Origin` validation (Cross-Site WebSocket Hijacking).
  - `_readJsonBody` buffers unbounded request bodies on `0.0.0.0:48765` (OOM DoS).
- **Remediation:** Require a per-session bearer/CSRF token on all `/api/web/*` HTTP and WebSocket endpoints, validate `Origin` strictly against the local web origin, enforce `Content-Type: application/json`, and cap request body sizes.

#### 3. Cleartext 3DS/Bank OTP Capture & Lock-Screen `VISIBILITY_PUBLIC` Exposure
- **Locations:**
  - `apps/mobile/android/app/src/main/kotlin/com/angyorg/butterfly/TransactionNotificationListener.kt:668-674, 696-716`
  - `apps/mobile/android/app/src/main/kotlin/com/angyorg/butterfly/HyperIslandManager.kt:296-339, 858`
- **Issue:**
  - `TransactionNotificationListener` retains OTP notifications whenever they also contain an amount and an action verb (`sending|paying|...`), writing raw OTPs to `filesDir/notif_inbox.jsonl`.
  - `HyperIslandManager` renders `body.take(110)` with `Notification.VISIBILITY_PUBLIC`, exposing balances/OTP text on locked screens.
- **Remediation:** Unconditionally drop or redact OTP/verification-code notifications before persistence, and switch financial notifications to `Notification.VISIBILITY_PRIVATE` with a redacted public version.

#### 4. Confused-Deputy Own-UID `content://` Read & `.dev` Package Spoofing
- **Locations:**
  - `apps/mobile/android/app/src/main/kotlin/com/angyorg/butterfly/ShareReceiverActivity.kt:81-120`
  - `apps/mobile/android/app/src/main/kotlin/com/angyorg/butterfly/TransactionNotificationListener.kt:573-592`
- **Issue:**
  - `ShareReceiverActivity` blocks `file://` URIs but does not reject own-UID `content://` authorities (`Process.myUid()`), and falls back to caller-supplied `incomingIntent.type`.
  - `isTrustedDevTestTrigger` accepts forged notifications in **release** builds from any debuggable app claiming package name `com.angyorg.butterfly.dev` without checking `BuildConfig.DEBUG` or signing certificates.
- **Remediation:** Resolve `content://` provider authorities via `PackageManager.resolveContentProvider` and reject any provider belonging to `Process.myUid()`. Gate `isTrustedDevTestTrigger` behind `BuildConfig.DEBUG` (and optionally signing-cert verification).

#### 5. Unencrypted Public `Downloads/` Auto-Backup, Unverified OTA & Silent Release Debug-Signing Fallback
- **Locations:**
  - `apps/mobile/android/app/src/main/kotlin/com/angyorg/butterfly/MainActivity.kt:823-909, 1184-1202`
  - `apps/mobile/lib/native/ota/ota_update_bridge_impl.dart:369-448`
  - `.github/workflows/release.yml:20, 51, 92-94, 121`
  - `apps/mobile/android/app/build.gradle.kts:89-93`
- **Issue:**
  - Auto-backup writes an unencrypted SQLite copy of the entire ledger to shared `MediaStore.Downloads` (`Downloads/Butterfly/`).
  - OTA update downloads perform no SHA-256 verification (even though `SHA256SUMS.txt` is published), no HTTPS/GitHub host allowlist, and no APK `packageName`/signing-cert check before install.
  - `build.gradle.kts` / `release.yml` silently fall back to debug signing when keystore secrets are missing, and `workflow_dispatch` checks out `main` instead of `inputs.tag`.
- **Remediation:** Encrypt auto-backups (or keep them in app-private storage / user-chosen SAF tree), verify OTA downloads against pinned HTTPS hosts + `SHA256SUMS.txt` + APK signature, fail release builds hard when keystore credentials are absent, and pass `ref: ${{ inputs.tag }}` on `workflow_dispatch`.

---

### 3.2 Data Integrity, Accounting & Cross-Platform Bugs

#### 1. Duplicate `SharedPrefsAppPreferencesRepository` Instances
- **Locations:**
  - `apps/mobile/lib/main.dart:63, 163`
  - `apps/mobile/lib/repos/entity_repos.dart:1938-1940`
  - `apps/mobile/lib/sync/mobile_lan_sync_service.dart:920`
- **Issue:** `MobileLanSyncService` and `MobileNotificationCaptureService` hold Instance A, while `ProviderScope` constructs Instance B with a separate broadcast `StreamController`. Synced preference updates never notify UI watchers.
- **Remediation:** Construct a single `SharedPrefsAppPreferencesRepository` instance in `main.dart` and inject it into both background services and `ProviderScope` overrides.

#### 2. Backup/Restore & Migration Hazards
- **Locations:**
  - `apps/mobile/lib/native/saf_backup_service.dart:38-64, 449-464, 511-525`
  - `apps/mobile/lib/native/v3_backup_importer.dart:163-188`
  - `apps/mobile/lib/db/app_db.dart:75-315`
- **Issue:**
  - `restoreFromSqliteFile` validates `SUM(debit_minor) != SUM(credit_minor)` without excluding `entries.status = 'draft'` — any saved unbalanced draft bricks restore.
  - Restore only copies `_syncedTablesInInsertOrder`, silently wiping `projection_scenarios`, `projection_adjustments`, and custom AI configs; export leaks local `ai_providers`.
  - `v3_backup_importer.dart` deletes `accounts` before `payslips` (`ON DELETE RESTRICT`), causing an FK crash if payslips exist.
  - `app_db.dart` `onUpgrade` runs destructive DDL without a pre-migration `.sqlite.bak` snapshot and has non-idempotent DDL in `from < 3..7`.
- **Remediation:** Filter balance checks to posted entries (`status != 'draft'`), align backup/restore table lists (and exclude sensitive local `ai_providers`), fix delete order in `v3_backup_importer.dart`, and snapshot the DB before running idempotent migrations.

#### 3. Sync Tombstone Gaps & Web `mock_repos.dart` Divergence
- **Locations:**
  - `apps/mobile/lib/repos/ledger_repo.dart:43, 1629-1634`
  - `apps/web/lib/repos/mock_repos.dart:1875-1936, 2357-2413`
  - `apps/mobile/lib/sync/mobile_lan_sync_service.dart:768, 830`
- **Issue:**
  - Mobile `ledger_repo.dart` hard-deletes synced drafts instead of using `deleted_at` tombstones.
  - Web `mock_repos.dart` duplicates postings when re-saving drafts, skips reconciliation soft-delete in `voidAndRepost`, and skips validation in `reconcile` — syncing corrupted rows back into Android SQLite.
  - Post-pairing mobile preference edits send `preferencesUpdatedAt: null` and are ignored by the host; incoming preference-only deltas are dropped when `rows.isEmpty`.
- **Remediation:** Soft-delete synced drafts with `deleted_at`, bring `mock_repos.dart` into parity with mobile ledger invariants (or share usecase/validator logic), and propagate `preferencesUpdatedAt` + handle preference-only deltas in `MobileLanSyncService`.

#### 4. Non-Atomic Multi-Step Mutations & Missing Currency/Unit Validation
- **Locations:**
  - `packages/ui/compact/lib/schedules/compact_schedules_view.dart:1680-1890`
  - `packages/ui/wide/lib/schedules/wide_schedules_view.dart:1380-1580`
  - `packages/core/lib/usecases/receipt_actions.dart:148-159`
  - `packages/core/lib/usecases/master_data_actions.dart:250` & `packages/core/lib/money/money.dart:258`
  - `packages/core/lib/models/forecast_models.dart:726`
  - `packages/core/lib/usecases/entry_actions.dart:494`, `credit_card_actions.dart:77-86`, `apps/mobile/lib/repos/ledger_repo.dart:1559-1584`, `ledger_queries.dart:115`
- **Issue:**
  - Schedule views run sequential multi-repo mutations without a transaction or `try/finally`, deadlocking `_saving = true` on error.
  - `receipt_actions.dart` voids existing entries *before* validating/posting the replacement.
  - `master_data_actions.dart` allows `minorUnitFactor <= 0`, causing release-mode divide-by-zero in `money.dart:258`.
  - `forecast_models.dart` silently falls back to 1:1 raw minor units when an FX rate is unknown.
  - Entry/card actions allow mismatched currency postings onto single-currency accounts, which `watchAccountBalances` (`ledger_queries.dart:115`) then silently drops.
- **Remediation:** Wrap multi-step mutations in DB transactions and `try/finally` guards; validate replacements before voiding; enforce `minorUnitFactor > 0`; surface missing FX rates explicitly; reject currency mismatches against account currency at both usecase and repository layers.

#### 5. JS Web Bit-Shift Zeroing (`1 << 60 == 0`) & DST Calendar Drift
- **Locations:**
  - `packages/core/lib/reports/report_calculator.dart:466, 471-474`
  - `packages/core/lib/reports/report_glance.dart:80-107`
  - `packages/core/lib/forecast/granular_cash_forecast_projector.dart:495`
  - `packages/core/lib/forecast/cash_flow_projector.dart:192`
  - `packages/core/lib/models/schedule_template.dart:301`
- **Issue:**
  - `.clamp(0, 1 << 60)` and `1 << 50` overflow 32-bit JS bitwise shifts on `dart2js` Web, evaluating to `.clamp(0, 0)` and zeroing report values.
  - `localMidnight.add(Duration(days: ...))` duplicates or skips calendar dates across DST transitions.
- **Remediation:** Replace `1 << 60` / `1 << 50` with a JS-safe constant (e.g., `const maxSafeInt = 9007199254740991;` or `double.maxFinite` where appropriate) and replace `add(Duration(days: n))` with `DateTime(d.year, d.month, d.day + n)`.

---

## 4. Medium-Severity Findings

### 4.1 Wide UI (`>= 840dp`) Completeness
- Intentionally reset in v1.0.11 (`docs/releases/v1.0.11.md`), `packages/ui/wide/lib/dashboard/wide_dashboard_view.dart:23-39` and `wide_{daily,weekly,monthly}_report_view.dart` render blank canvases while ~5,100 LOC of extracted widgets remain unwired.

### 4.2 Android Native Performance, Lifecycle & Play Policy
- **Main-thread I/O (ANR risk):**
  - SAF/share URI copies on the main thread (`MainActivity.kt:603-629`, `ShareReceiverActivity.kt:111-145`).
  - `notif_inbox.jsonl` file I/O and active status-bar scans on main thread (`TransactionNotificationListener.kt:153-163`).
  - Widget PNG rendering on main thread and unrevoked `grantUriPermission` leaks (`WidgetDataStore.kt:404-487`).
- **Lifecycle & state bugs:**
  - `BackgroundKeepAliveService.stop()` (`BackgroundKeepAliveService.kt:182-191`) calls `startService(ACTION_STOP)` instead of `stopService()` (Android 14+ foreground-service crash risk).
  - `AiCoreBridge.close()` (`AiCoreBridge.kt:489-510`) closes `GenerativeModel` while inference may still be in flight.
  - `HyperIslandManager.kt:557-606` reads `"todayDate"`/`"isOver"` instead of `"snapshotDate"`/`"isOverLimit"` and skips midnight refresh.
- **Manifest & privacy policy:**
  - `REQUEST_INSTALL_PACKAGES` in `src/main/AndroidManifest.xml:8` leaks into the `standard` (Play Store) flavor; move it to `src/auto/AndroidManifest.xml`.
  - `CAMERA` (`AndroidManifest.xml:5`) lacks `<uses-feature android:name="android.hardware.camera" android:required="false" />`.
  - Default-enabled SMS capture matches personal contacts (`"Maya ..."`, `"Grab ..."`).
  - OCR waterfall (`apps/mobile/lib/native/ocr/gemini_ocr_service.dart:1555-1575`) silently escalates payslips/receipts to cloud on on-device total mismatch without explicit user confirmation.

### 4.3 Riverpod, UI Performance, Accessibility & Maintainability
- **Riverpod & rebuilds:**
  - 13 `.family` `StreamProvider`s in `packages/core/lib/providers/providers.dart:200-341` omit `autoDispose`.
  - `cashFlowForecastProvider` (`providers.dart:515-523`) hydrates all-time card history on every update.
  - `IndexedStack` rebuilds all 5 tabs with `0` `.select(...)` calls.
  - ~411/418 `AsyncValue` reads in `packages/ui` use `.asData?.value ?? const []`, masking loading and error states.
- **Rendering & accessibility:**
  - Near-zero `Semantics` annotations across `packages/theme` and `packages/ui`.
  - Broken `shouldRepaint` implementations in `report_charts.dart:1034-1039` and `collection_receipt_card.dart:740-751`.
  - Main-isolate QR binarization in `qr_auto_cropper.dart:565-573`.
  - Several oversized 2,000–4,500 LOC files reduce maintainability.

### 4.4 CI, Testing & Linting
- `.github/workflows/ci.yml` lacks a `pull_request` trigger, skips `packages/theme/test`, and never builds `--flavor standard`, R8 `--release`, or `apps/web`.
- `packages/ui/compact`, `packages/ui/wide`, and `apps/web` have no `test/` suites.
- All 7 `analysis_options.yaml` files omit `strict-casts`, `strict-inference`, and `strict-raw-types`.

---

## 5. Priority Remediation Checklist

### P0 — Security & Release Safety
- [x] Fix LAN sync PIN pairing oracle (client-proof-first + per-IP rate limiting + pending challenge cap) and move `LanSyncNonceReplayGuard` recording *after* AES-GCM verification with a bounded cache.
- [x] Add per-session auth token (`X-Butterfly-Web-Token`), loopback `Host` & `Origin` checks, `Content-Type: application/json` enforcement, WebSocket token check, and body size caps to `apps/sync_host`.
- [x] Unconditionally drop OTP notifications (even with 3DS amounts/verbs) in Kotlin & Dart before writing `notif_inbox.jsonl` and set `VISIBILITY_PRIVATE` + redacted `publicVersion` in `HyperIslandManager`.
- [x] Block own-UID `content://` URIs and validate image magic bytes in `ShareReceiverActivity`, and gate `isTrustedDevTestTrigger` behind `BuildConfig.DEBUG`.
- [x] Store auto-backups in private `filesDir/auto_backups` (purging legacy `Downloads/` copies), verify OTA APK SHA-256 + HTTPS GitHub host allowlist + APK package/signing certificate, fail release signing when keystore secrets are missing, and fix `workflow_dispatch` checkout ref.
- [x] Move `REQUEST_INSTALL_PACKAGES` to `src/auto/AndroidManifest.xml`, move `.dev` `<queries>` to `src/debug/AndroidManifest.xml`, and add `camera` `uses-feature required="false"`.

### P1 — Data Integrity & Correctness
- [x] Share a single `SharedPrefsAppPreferencesRepository` instance across `main.dart`, sync/capture services, and `ProviderScope`.
- [x] Fix `packages/theme/test/forecast_ui_test.dart:63` (`'Loans'` -> `'Cards & Loans'`) and add `packages/theme/test` + `pull_request` trigger to `ci.yml`.
- [x] Fix `saf_backup_service.dart` draft balance check, preserve `projection_scenarios`/`projection_adjustments` on restore & strip local `ai_*` tables on export, fix `v3_backup_importer.dart` payslip FK delete order, and add pre-migration `.sqlite.bak` snapshot + idempotent DDL in `app_db.dart`.
- [x] Fix JS `1 << 60` / `1 << 50` clamps and DST `add(Duration(days: ...))` date arithmetic via `addCalendarDays`.
- [x] Enforce single-currency balance account matching, `minorUnitFactor > 0`, validate-before-void receipt saves, `try/finally` + rollback guards on schedule mutations, synced draft tombstones, post-pairing mobile preference sync, and `mock_repos.dart` parity.

### P2 — Android Reliability, UX & Maintainability
- [x] Move SAF/share copies, `notif_inbox.jsonl` I/O, and widget PNG writes off the Android main thread; revoke pruned widget `FileProvider` URI grants; fix `BackgroundKeepAliveService.stop()`, ref-counted `AiCoreBridge.close()`, and `HyperIslandManager` `snapshotDate`/`isOverLimit` keys + midnight rollover.
- [x] Add `autoDispose` to 9 per-entity/date-window `.family` providers, bound `cashFlowForecastProvider` card history window, adopt `.select(...)` on root preferences & lazy-mount `CompactShell` tabs, fix `shouldRepaint` in `report_charts.dart` and `collection_receipt_card.dart`, and offload QR binarization to a background isolate.
- [x] Add baseline test suites for `packages/ui/compact`, `packages/ui/wide`, and `apps/web` and wire all 7 package test suites + Web build + `standard` R8 verification into CI. *(Note: the intentionally blank `wide` Home & Report canvases from v1.0.11 remain ready for a dedicated UI layout design pass when desired.)*

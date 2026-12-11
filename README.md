# Butterfly (Red Cracker)

Offline-first Android receipt splitter and personal finance tracker built with Flutter and Riverpod.

## Features
- **Receipt Splitting & AI Scan**: Snap or share receipts, split items across people (including yourself), track balances to collect, pick settlement dates, and batch-collect across multiple people.
- **Daily Spend Gauge & Analytics**: Color-coded daily discretionary spend gauge, monthly cashflow charts, category breakdowns, and Bills & Debt Paid tracking.
- **Wallets, Credit Cards & BNPL Splits**: Track cash, e-wallets, bank accounts, credit card limits/utilization, balance reconciliation, and installment plans with partial/advance payments.
- **Budgets & Recurring Rules**: Monthly overall and per-category budgets, semi-monthly/monthly recurring income, transfers, and fixed bills with automatic daily-gauge exclusion.
- **Android Notification Auto-Logging**: Local-only `NotificationListenerService` for supported payment apps with merchant cleanup, duplicate guards, and optional real-time balance updates.
- **Home Screen Widgets**: Stackable `2×2` Daily Spend Gauge, `2×2` Owed & Wallets, and adaptive `2×1`/`1×2` Daily Spend Mini widgets.
- **Local Data Ownership**: All data stays on-device in Drift/SQLite (app-private storage) with versioned schema migrations, pre-update SQLite backups (`.sqlite`), double-entry CSV exports, and optional encrypted LAN sync. Android Auto Backup is disabled by default.

## Development
```bash
flutter pub get
flutter analyze --fatal-infos --fatal-warnings
flutter test
flutter build apk --release
```

## Release Signing
Release builds read signing credentials from `android/key.properties` (ignored by git) or CI secrets. Without `key.properties`, local release dry-runs fall back to the debug signing config.

## License
Copyright (C) 2026 angyNeko

This project is licensed under the GNU Affero General Public License v3.0 or later (`AGPL-3.0-or-later`) - see the [LICENSE](LICENSE) file for details.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the [LICENSE](LICENSE) for details.

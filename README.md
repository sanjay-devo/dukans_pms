# DUKANS INDIA (Android, Flutter)

Shop billing / POS, inventory and reports app. Package `com.dukansindia.icc`.

## Architecture (feature-first)
- `lib/core` — theme (monochrome design tokens), decimal-safe money/qty helpers, app state, shared widgets
- `lib/data` — SQLite schema, session & permissions, repositories (auth, shop, catalog, stock ledger, sales, purchases, parties, staff, reports)
- `lib/features/*` — screens per module

Offline-first: all data in a local SQLite DB on the device. Money is stored in paise, quantities in milli-units (no floating point). Every stock change goes through `StockLedger` with a movement record. Sales are saved atomically with an idempotency key.

## Modules
Splash, onboarding, sign in / register / recovery-code password reset / sign out / delete account · shop profile & settings (GST optional, invoice prefix, payment modes, discount cap, negative-stock & credit policy, paper width, theme) · dashboard · products (search/filter/sort, categories, units, loose/weighted items, archive, CSV import) · barcode scan (camera + manual) & in-store EAN-13 generation, label printing · POS (cart, discounts, tax incl/excl, cash change, UPI/card/other, credit sales) · sale history, receipts (print / PDF / WhatsApp text share), refunds · purchases & restock (draft → confirm, reversal) · stock adjustments & movement ledger, low/out-of-stock · customers · suppliers · staff with granular permissions & activity log · reports (sales, payment modes, top products, refunds, purchases, profit estimate, CSV export) · backup export / restore.

## Build
CI (`.github/workflows/android.yml`) builds release APK/AAB with Flutter 3.27.4 and pushes them to the `ci-builds` branch (debug-signed). Signed releases are in `release/<version>/`.
Local signed build: put `key.properties` (storePassword, keyPassword, keyAlias=dukans, storeFile) in `android/` and run `flutter build apk --release` / `flutter build appbundle --release`.

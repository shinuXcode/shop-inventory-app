# SBILL next implementation plan

**Baseline:** PR #6 branch `feat/sbill-one-phase-complete-system` plus merged PR #7 changes.  
**Delivery branch:** `feat/sbill-payments-udhar-designer-sync`  
**Rule:** keep SQLite as the offline source of truth; preserve historical invoice snapshots and existing schema-v6 records. Do not ship a feature that merely displays a success state without a durable transaction or an independently verifiable provider result.

## Delivery sequence

### 1. Checkout payments and cash drawer
- Collect note/coin counts for ₹500, ₹200, ₹100, ₹50, ₹20, ₹10, ₹5, ₹2 and ₹1.
- Calculate tendered amount, shortfall and change using integer paise.
- Record the amount applied to the invoice separately from cash physically tendered; never treat change as revenue.
- Support multiple tender allocations (cash, UPI, card, bank/other) and partial payment; create one receipt-ledger row per allocation.
- UPI QR must use a merchant VPA configured by the business. A QR scan is not proof of payment: require manual confirmation/reference or a verified provider callback before marking paid.
- Card payment is recorded only after the operator confirms the external terminal result; do not fake a gateway integration.

### 2. Udhar manager and reminders
- Customer-wise outstanding, overdue buckets, invoice ledger, receipts, statement and ageing views.
- Record partial receipts against the invoice; prevent overpayment and retain receipt method/reference.
- WhatsApp reminder opens a prefilled message to the customer's normalized phone number. Scheduled notifications require explicit permission and a supported notification implementation; sending WhatsApp messages automatically is not assumed.

### 3. Product detail and media
- Make product rows open the editor directly; expose all existing fields and add missing product attributes only through a versioned migration.
- Add product images with local-first storage, WebP conversion, size/dimension limits, thumbnail generation and safe fallback for unsupported formats.
- Never replace an image until conversion succeeds; keep originals or recoverable backups during migration.

### 4. Invoice designer
- Persist per-business template settings: logo, heading, address/GST fields, typography, column visibility, tax breakup, terms, footer and A4/80-mm layouts.
- Provide preview before saving; PDF output must use the same template model as preview.
- Preserve existing defaults for businesses without custom settings.

### 5. Import mapping
- Preview CSV/XLSX headers and sample rows; let the user map source columns to product/customer fields.
- Validate required fields, numeric formats, duplicate SKU/barcode, tax/HSN and references before writing.
- Provide row-level errors and a dry-run summary; import in a transaction or resumable batches with a rollback/recovery strategy.

### 6. BYOC cloud and multi-device sync
- Add editable Supabase URL and publishable key configuration, validate the endpoint, and initialize/reinitialize the client safely. Never store service-role keys in the app.
- Add explicit workspace/device identity, per-entity sync cursors, retry/backoff, idempotency, conflict records and a visible sync health screen.
- Resolve edits by version/updated-at where safe; use append-only ledgers/events for money and stock movements. Do not use last-write-wins for additive balances or stock deltas.
- Validate RLS isolation, offline replay, duplicate delivery, simultaneous edits and two-device recovery in a staging Supabase project before production.

### 7. Reporting centre
- Date-range sales, returns, gross margin, expenses, GST breakup, payment-method mix, receivables/ageing, stock valuation and top/slow-moving products.
- Use consistent definitions (net sales after returns, cost snapshots, cancelled invoices excluded) and export CSV/PDF.

### 8. Pusher / sync engine reliability
- Serialize sync runs before the first asynchronous operation; coalesce duplicate queue events safely; keep retry diagnostics and expose pending/failed counts.
- Test simultaneous timer/connectivity/auth triggers, process restart, partial failures and idempotent replay.
- If “Pusher” means a separate push-notification provider rather than SBILL's data-sync pusher, identify the provider before adding credentials or SDKs.

## Current delivery in this branch

- Added a pure cash denomination calculator using integer paise, with shortfall and change results.
- Added a checkout payment-allocation model and database support for multiple/partial payment rows on an invoice; amounts applied to the invoice cannot exceed the total.
- Added regression tests for denomination calculations and split/partial checkout receipts.
- Moved the sync in-progress lock before the first await to prevent concurrent timer/connectivity events from entering the same push cycle.
- Product rows now open the existing full-field editor on tap (desktop and mobile).

## External inputs / release gates

- UPI QR needs the business's merchant VPA and display name; QR generation alone cannot verify settlement.
- BYOC requires a Supabase project URL and publishable/anon client key. Service-role keys must remain server-side.
- Multi-device correctness requires a staging Supabase project and at least two test devices/accounts.
- WebP/media, scheduled reminders, notifications and actual card/UPI gateway confirmation need platform/provider decisions and permission tests.
- Run `dart format`, `flutter analyze`, `flutter test`, migration fixtures and Android build for every delivery. CI results must be reviewed before merging.

## Acceptance criteria

No feature is marked complete until data survives restart/backup restore, invalid inputs are rejected, failure paths are visible, tests cover transaction boundaries, and the relevant device/provider workflow is exercised. Do not merge directly to `main` while this delivery is still under development.

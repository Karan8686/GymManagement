# Instructions: Migrate Google Sheets → Supabase (MVVM + Riverpod)

These instructions are the step-by-step companion to `SKILL.md`. Follow the
workflow rules there (plan → permission → implement → `flutter analyze` → fix
→ summarize) for every step below.

## 0. Before starting
- Inventory every place the app currently talks to Google Sheets (API calls,
  service classes, models parsing sheet rows). List them in the implementation
  plan — this becomes the migration checklist.
- Confirm the Supabase project exists, get the project URL + anon key, and
  confirm where they'll live (`--dart-define`, `.env` via `flutter_dotenv`, or
  a generated config — pick one, don't hardcode keys in source).
- Note any Sheets-specific quirks currently being worked around (e.g. all
  values arriving as strings, manual type coercion, row-index-as-id) — these
  usually disappear with real Postgres types but must be accounted for in the
  Supabase schema design.

## 1. Project structure (target)
```
lib/
  core/
    supabase/
      supabase_client_provider.dart   # Riverpod provider wrapping SupabaseClient
      result.dart                     # Result<T>/Failure type used across repos
  features/
    <feature>/
      domain/
        <entity>.dart                 # immutable model
        <entity>_repository.dart      # abstract repository interface
      data/
        <entity>_supabase_repository.dart  # implements the interface
      presentation/
        <feature>_viewmodel.dart      # Riverpod AsyncNotifier
        <feature>_screen.dart         # View, watches viewmodel only
```
One `features/<feature>/` folder per existing Sheets-backed screen/module —
migrate one feature at a time, not the whole app in one pass.

## 2. Dependencies
- `supabase_flutter` — client + auth
- `flutter_riverpod` (+ `riverpod_annotation`/`riverpod_generator` if using
  codegen providers)
- `freezed` + `freezed_annotation` + `json_annotation` (models)
- `build_runner`, `json_serializable` (dev)
Run `flutter pub get`, then confirm no version conflicts before writing code.

## 3. Supabase setup
- Initialize once in `main.dart`:
  ```dart
  await Supabase.initialize(url: ..., anonKey: ...);
  ```
- Wrap the client in a Riverpod provider (`core/supabase/supabase_client_provider.dart`)
  so nothing else calls `Supabase.instance.client` directly — this is the only
  place that does.
- Design tables to match each old Sheet: proper column types (not everything
  `text`), a real primary key (`uuid default gen_random_uuid()` unless there's
  a natural key), `created_at`/`updated_at` timestamps.
- Enable Row Level Security on every table from day one. Write explicit
  policies (even permissive ones initially) rather than leaving RLS off —
  turning it on later after the app ships is the harder path.

## 3a. Design the schema from the Sheet — don't mirror it 1:1
A Google Sheet is a UI, not a schema. Before creating any table, look at each
Sheet's columns and re-derive a proper relational structure — don't just
`CREATE TABLE` with one column per Sheet column.

- **Infer real types per column**, don't default to `text`: dates →
  `timestamptz`/`date`, numbers → `numeric`/`int`, yes/no or TRUE/FALSE
  columns → `boolean`, fixed sets of values (status, category, type) →
  Postgres `enum` or a `check` constraint, not free-text.
- **Split comma/pipe-separated cells into real relations.** If a column holds
  multiple values in one cell (e.g. "tags: red, urgent, vip"), that's a
  many-to-many relationship — model it as a join table, not a delimited
  string to be parsed at runtime.
- **Normalize repeated/lookup columns.** If several rows repeat the same
  descriptive text (customer name + address + phone typed into every order
  row, for example), pull that into its own table (`customers`) and reference
  it by foreign key instead of duplicating text everywhere.
- **Collapse duplicate tabs/near-duplicate sheets** that represent the same
  entity with slightly different columns (e.g. "Orders 2023", "Orders 2024")
  into one table with a `year`/`created_at` column — don't create one
  Supabase table per tab.
- **Drop spreadsheet-only artifacts**: helper/computed columns, formula
  outputs, running totals, formatting-driven "status" columns (color-coded
  cells) — recompute these in a view, a generated column, or app logic
  instead of storing them as stale text.
- **Use real foreign keys** wherever a column was "looked up" by name/ID
  against another tab (e.g. `VLOOKUP`) — that's a `references` constraint,
  not a text column to match manually.
- **Give every table a real primary key** (`uuid` default) instead of relying
  on row position or a human-typed "ID" column that may have gaps/duplicates
  in the original sheet.
- **Add indexes** on columns that will be filtered/sorted on
  (`eq()`/`order()` in the app) — Sheets doesn't need this, Postgres does.
- Write this derived schema (tables, types, relations) into the implementation
  plan for that feature and get it approved *before* creating tables — schema
  changes later are more expensive than getting it right up front.

## 4. Migrate one feature at a time
For each feature currently reading/writing Google Sheets:
1. **Model** — define the Supabase-backed model in `domain/`, matching the
   new table's columns (snake_case in `fromJson`, camelCase in Dart).
2. **Repository interface** — abstract methods mirroring what the old Sheets
   service exposed (`getAll()`, `getById()`, `create()`, `update()`, `delete()`,
   plus any filtered queries actually used).
3. **Supabase implementation** — `data/<entity>_supabase_repository.dart`
   implementing the interface using the client provider. Catch
   `PostgrestException`/`AuthException`, return `Result`/`Failure`, don't let
   raw exceptions escape to the ViewModel.
4. **ViewModel** — Riverpod `AsyncNotifier<T>` (or `AsyncNotifier<List<T>>`)
   that calls the repository through `ref.read`, exposes state the View
   consumes via `AsyncValue.when(...)`.
5. **View** — update the screen to watch the new ViewModel provider instead
   of the old Sheets service. Remove the old service call once verified.
6. **Data migration** — one-time script or Supabase SQL import to move
   existing Sheet rows into the new table (CSV export from Sheets → `COPY`/
   Supabase table editor import, or a small Dart/Node script if transforms
   are needed). Don't leave this for later — verify row counts match.
7. **Delete the old Sheets code path** for that feature once the new one is
   verified working — don't leave both wired up "just in case" beyond a
   short overlap window.

## 5. State management conventions (Riverpod)
- One `AsyncNotifier` per feature/screen; avoid a single app-wide notifier.
- Use `.autoDispose` for screen-scoped providers; `keepAlive` only for data
  genuinely worth caching across navigations (e.g. current user profile,
  rarely-changing lookup tables).
- Mutations (`create`/`update`/`delete`) go through ViewModel methods that
  optimistically update state or re-fetch, never directly from the View.
- Use `ref.listen` for one-off side effects (snackbars on error), `ref.watch`
  for rebuilding UI.

## 6. Verification checklist (every feature, before marking done)
- [ ] `flutter analyze` clean for all touched files
- [ ] No direct `Supabase.instance` or `supabase_flutter` import outside
      `core/supabase` and the feature's `data/` layer
- [ ] RLS policy exists and was tested (not just default-deny/allow left as is)
- [ ] Old Sheets call sites for this feature removed or explicitly flagged as
      pending
- [ ] Loading/error/empty states handled in the View via `AsyncValue.when`
- [ ] Migrated row counts spot-checked against the original Sheet

## 7. Rollout order suggestion
Migrate low-risk, low-traffic features first (e.g. static reference data)
before user-facing write-heavy screens, so the pattern is proven before it's
applied to anything critical.

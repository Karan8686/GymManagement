---
name: supabase-mvvm-refactor
description: >
  Use this skill whenever the task involves migrating this Flutter project's data
  layer from Google Sheets to Supabase, restructuring code into MVVM, or touching
  Riverpod providers/state that depend on data fetching. Trigger on mentions of
  "Supabase", "migrate backend", "MVVM refactor", "repository layer", "ViewModel",
  or any file under lib/data, lib/features/*/data, lib/services related to the old
  Sheets integration. Do NOT trigger for pure UI/styling work that doesn't touch
  data or state.
---

# Supabase + MVVM Refactor (Riverpod)

## Context
- Migrating off Google Sheets (used as an ad-hoc DB) to Supabase (Postgres + Auth + Storage).
- Target architecture: MVVM — View (widgets) → ViewModel (Riverpod Notifier/AsyncNotifier) → Repository (abstract interface) → DataSource (SupabaseDataSource impl).
- Goal: correctness, clean separation of concerns, performance, and minimal wasted Antigravity credits.

## Non-negotiable workflow (every task, no exceptions)
1. **Plan first.** Before touching any file, write a short implementation plan:
   what files will be created/changed, what layer each change belongs to
   (Model / Repository / DataSource / ViewModel / View), and any schema or
   RLS assumptions being made.
2. **Ask permission.** Present the plan and stop. Do not write/edit code until
   the plan is explicitly approved.
3. **Implement.** Make the approved changes only. Don't opportunistically
   refactor unrelated code in the same pass — flag it instead, as a separate
   follow-up item.
4. **Verify before declaring done.** Run `flutter analyze` after every change
   set. If it reports errors/warnings introduced by the change, fix them
   before reporting completion. Never tell the user "done" with unresolved
   analyzer errors in touched files.
5. **Summarize, don't dump.** Report what changed, what `flutter analyze`
   showed (before/after), and any open questions — not a full file re-print
   unless asked.

## Architecture rules
- **Strict layering, one direction of dependency:** View → ViewModel → Repository (interface) → DataSource (impl). Views never import Supabase directly. ViewModels never import `supabase_flutter` directly.
- **Repository is an abstract class/interface** in `domain/`; `SupabaseXRepository` implements it in `data/`. This keeps DB swappable and makes ViewModels testable with fakes.
- **Models are immutable** (freezed or manual `copyWith`), with `fromJson`/`toJson` matching Supabase's snake_case columns explicitly — don't rely on auto key-casing.
- **ViewModels are Riverpod `AsyncNotifier`/`Notifier`**, one per screen or cohesive feature slice. No business logic in widgets. No direct `ref.watch` of Supabase streams inside build methods — wrap in a provider.
- **Errors are typed**, not raw exceptions bubbled to UI. DataSource catches `PostgrestException`/`AuthException` and maps to a domain-level `Failure`/`Result` type the ViewModel exposes as `AsyncError`.
- **No God repositories.** Split by feature/entity, not one repository for the whole app.
- **Never mirror a Sheet's columns 1:1 into a table.** Re-derive a normalized
  schema: correct types instead of all-text, delimited multi-value cells
  split into join tables, repeated descriptive text pulled into its own
  lookup table with a foreign key, spreadsheet-only artifacts (formulas,
  color-coded status, computed columns) dropped or recomputed. See
  `instructions.md` §3a for the full checklist — do this analysis and get it
  approved as part of the plan before creating any table.

## Performance & optimization
- Prefer Supabase `select()` with explicit column lists over `select('*')`.
- Use `.range()`/pagination for lists instead of fetching entire tables.
- Batch writes (`upsert` with lists) instead of looping single inserts.
- Use Supabase realtime/streams only where actually needed (live screens); use one-shot `select` for static/rarely-changing data to save connections and rebuilds.
- Cache read-mostly reference data (e.g. lookup tables) in a provider with a sensible `keepAlive`/`autoDispose` policy instead of refetching per navigation.
- Index columns used in `eq()`/`order()` filters on the Supabase/Postgres side — flag this to the user rather than silently assuming it's done.
- Avoid rebuilding whole screens on every provider change — scope `ref.watch` to the smallest widget subtree (`Consumer`/`select`).

## Credit-efficient use of Antigravity
- Don't re-read files that were already viewed this session unless they may have changed.
- Batch related edits to the same file into one pass instead of multiple round trips.
- When exploring the old Google Sheets integration, grep/search for usage sites first instead of opening every file blindly.
- Keep the implementation plan concise (bullet points, not prose essays) — it's for approval, not documentation.
- Prefer targeted `flutter analyze` on affected packages/dirs when the project is large, falling back to full-project analyze only when needed.
- Don't regenerate boilerplate (freezed/json_serializable) manually — run `build_runner` once per batch of model changes, not per file.

## Definition of done for any task under this skill
- [ ] Plan was shared and approved before code changes
- [ ] Layering rules respected (no Supabase leakage into View/ViewModel)
- [ ] `flutter analyze` run after changes, output clean (or pre-existing unrelated issues explicitly called out)
- [ ] No unused old Google Sheets code left half-migrated without a note
- [ ] Summary given: files touched, what changed, analyze result

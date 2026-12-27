# shelf

E-book manager in C# / .NET 10. Requirements: `docs/prd.md`. Plan and milestones: `docs/roadmap.md`.

## Development Process: BDD with Reqnroll

Every feature is developed behavior-driven with Reqnroll. These rules are mandatory:

1. **Feature files first.** Before writing any implementation code, specify the behavior in Gherkin feature files in `tests/Shelf.Specs/`.
2. **Concrete examples.** Back every scenario with concrete examples. Express variations as `Scenario Outline` with `Examples` tables instead of copying scenarios.
3. **English only.** Feature files, scenario names, steps, and examples are written in English.
4. **Traceability.** Tag every feature or scenario with the PRD requirement ID it covers (e.g. `@F-GRP-1`) and its milestone (e.g. `@M1`).
5. **Implementation second.** Start implementing only once the feature files exist. Write step definitions alongside the implementation.
6. **Always green.** After implementing, run the full BDD suite. A task is not done while any scenario is red.

Unit tests complement the BDD scenarios for internal details (e.g. title normalization, SimHash, pattern engine) but do not replace them.

## Web app (`web/`): BDD with Cabbage

The web interface is a Phoenix LiveView app in `web/` (ADR 0023, `docs/web.md`). The same rules apply, with Cabbage in place of Reqnroll:

1. **Feature files first** in `web/test/features/*.feature`, each with a `*_feature_test.exs` that holds its steps; shared steps are in `web/test/support`.
2. **English, concrete examples, `Scenario Outline` with `Examples`**, tags `@F-APP-n` (or the PRD ID) and `@M25` on every feature.
3. **`mix test` must be green** (and `mix format --check-formatted`, `mix compile --warnings-as-errors`) before a task is done. Scenarios tagged `@real_shelf` need `SHELF_BINARY` and run in CI.
4. **The fake shelf** (`web/test/support/fake_shelf.exs`) stands in for `shelf rpc`; a scenario checks what the app sends and does, not the rules of the library (those are Reqnroll features in `tests/Shelf.Specs/Features/Rpc`). A new rpc method needs a Reqnroll feature in shelf first.
5. **Cabbage quirks:** every scenario starts with a `Given` (a first `When` is dropped); a `Background` is ignored, so repeat its steps; a doc string line that starts with `#` is a comment; `<name>` of an outline is not replaced inside a doc string of the examples of another step.
6. A step that returns a value from `assert` changes the state: end it with `:ok`.
7. The script of the reader (`web/assets/js/reader`) is not in the suite; check it in a headless browser against a real library when it changes. Exception: `turning.mjs` (rules without a page) is run in Node.js by `reader-turning.feature`.


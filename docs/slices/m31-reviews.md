# Slice m31-reviews: Reviews

| | |
|---|---|
| **Slice ID** | `m31-reviews` |
| **Branch** | `feat/m31-reviews` |
| **Milestone** | M31 – Reviews |
| **PRD references** | F-REV-1 to F-REV-4, F-APP-28 |
| **Inputs** | `BookExtractor`, `MarkdownExtractor`, `LibraryService.Files`, `NotesCommand`, rpc handlers, `work_live.ex` |

## 1. Scope

**In scope:** `.md` as notes file; `review.md`; `shelf notes review`; rpc `reviews.get` / `reviews.save`; export section; tab "Review" in the web app.

**Not in scope:** several reviews per work, a rich text editor, syncing the rating.

## 2. Feature Files

`Features/Reviews/ReviewsFile.feature`, `ReviewsWrite.feature`, `ReviewsSearch.feature`, `Features/Rpc/RpcReviews.feature`; `web/test/features/review.feature`.

## 3. Verification

`dotnet test` and `mix test` green; `mix format --check-formatted`; `mix compile --warnings-as-errors`.

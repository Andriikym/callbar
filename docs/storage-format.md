# Favorites and Recents on disk

A fresh install starts with an empty storage directory. A pre-v1 development build may have written a bare JSON array. Opening that file shows the affected list's recovery message and preserves its contents. Favorites and Recents both use version 1.

## V1 file format

`Favorites.json` and `Recents.json` each contain a UTF-8 JSON object with two required fields. `schemaVersion` is the integer `1`. `entries` is an array, and an empty array represents a saved, empty list. The schema version is independent of the app release. The v1 examples use synthetic records. [Favorites fixture](storage-fixtures/v1/Favorites.json) · [Recents fixture](storage-fixtures/v1/Recents.json)

| Entry field | Favorites | Recents |
| --- | --- | --- |
| `id` | UUID string identifying the favorite across edits. | UUID string identifying one attempt. Repeated attempts to the same number have distinct IDs. |
| `number` | Canonical phone number as a JSON string. Each number appears at most once. | Canonical phone number as a JSON string, captured when the user initiates the attempt. |
| `name` | Required display name, trimmed and nonempty. | |
| `time` | | Unix timestamp in seconds for the explicit call action, stored as a JSON number without app-level rounding. Example: `1793534400.125` (`2026-11-01T12:00:00.125Z`). |
| `result` | | Required string. Allowed values are `pending`, `sent`, `noHandler`, `openFailed`, and `unknown`. |

Both lists preserve an optional leading plus and all 3–15 ASCII digits, including leading zeros. IDs are unique within a list. Favorites uses array order for display. Existing entries keep their positions when edited. New entries are inserted at the top, and existing entries shift down in their current order. Recents stores up to 100 attempts in newest-first activation order. Array order settles ties when timestamps match. A stored `pending` from an earlier session displays as “Result unknown.” A stored `sent` records only a successful system handoff. [Number rules](architecture.md#number-handling-rules) · [Product decisions Q1–Q8](requirements.md)

## Compatibility rules

1. Swift uses the stored property names on `Favorite` and `CallAttempt` as JSON keys. Those names, the result strings, and Unix seconds for dates (`secondsSince1970`) are part of the v1 contract.
2. On open, identify the file version before decoding entries. A missing file starts an empty list. An unreadable file, a pre-v1 array, or an invalid v1 record puts that list in its existing recovery state and blocks writes to it. A newer version also blocks writes and tells the user which list needs a newer CallBar. Opening the other file proceeds independently.
3. Write the affected list atomically on each commit. A Favorites reorder changes the array order. Opening or canceling a move leaves the original file intact. A failed write preserves the original bytes and allows retry.

## Storage test plan

Copy the fixtures into a fresh temporary directory for each test. Freeze the examples when v1 ships so future releases are checked against the actual earlier representation. Use the production storage entry points and a stub launcher for checks involving the dialer.

| Scenario | Acceptance check |
| --- | --- |
| Open with both files missing, save the first favorite, and record one attempt through the stub. | Both files are created at version 1 on their first commits. Reopening preserves both records and causes zero additional handoffs. |
| Open both fixtures. Rename one favorite, then reopen both lists. | IDs and numbers survive exactly, including `00123` and the leading plus. Recents retains all five result values on disk and the activation order of the tied attempts. The interrupted attempt displays as unknown. |
| Give either file an unsupported newer version. Try an edit or history save, then retry. Repeat for the other file. | The app identifies the newer file and preserves its exact bytes. The other list can still be opened, changed, and reopened. |
| Try a bare array, malformed JSON, and a v1 file with one invalid record among valid records. | Each case blocks writes to the affected file, including after retry. The complete original file survives. |
| Open the fixtures, reorder Favorites, and reopen both files. | Opening shows Favorites in their stored order. A successful move saves the same records in the new order under schema v1. Reopening preserves the new order and leaves the files untouched. Recents retains its exact bytes. |
| Force a Favorites write failure during a move. Restore write access and retry. | The failed move preserves the previous order and file bytes. Retry saves the new order once, with zero launcher requests. |

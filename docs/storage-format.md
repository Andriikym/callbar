# Favorites and Recents on disk

A fresh install starts with an empty storage directory. A pre-v1 development build may have written a bare JSON array. Opening that file shows the affected list's recovery message and preserves its contents. Recents uses version 1. Favorites uses version 2 to store the user's order and reads version 1 files.

## File format

`Favorites.json` and `Recents.json` each contain a UTF-8 JSON object with two required fields. `schemaVersion` is an integer. `entries` is an array, and an empty array represents a saved, empty list. Each file has its own version number, independent of the app release. The frozen v1 examples use synthetic records. [Favorites fixture](storage-fixtures/v1/Favorites.json) · [Recents fixture](storage-fixtures/v1/Recents.json)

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
3. Write the current version atomically on each commit. Bump the affected file's version when the meaning changes or an older writer could discard data. For example, adding a saved note to Favorites needs a version bump if the v1 writer would drop it when renaming a favorite.
4. Opening Favorites v1 validates the full list and reads its stored order. The next successful Favorites mutation atomically writes v2, using the same record fields. Opening or canceling a move leaves the original file intact. A failed write preserves the original bytes and allows retry. Older releases treat Favorites v2 as a newer format and preserve it. Recents continues to use v1.

## Upgrade test plan

Copy the fixtures into a fresh temporary directory for each test. Freeze the examples when v1 ships so future releases are checked against the actual earlier representation. Use the production storage entry points and a stub launcher for checks involving the dialer.

| When | Scenario | Acceptance check |
| --- | --- | --- |
| Current | Open with both files missing, save the first favorite, and record one attempt through the stub. | Favorites is created at version 2 and Recents at version 1 on their first commits. Reopening preserves both records and causes zero additional handoffs. |
| v1 | Open both fixtures. Rename one favorite, then reopen both lists. | IDs and numbers survive exactly, including `00123` and the leading plus. Recents retains all five result values on disk and the activation order of the tied attempts. The interrupted attempt displays as unknown. |
| Current | Give Favorites version 3 or Recents version 2. Try an edit or history save, then retry. Repeat for the other file. | The app identifies the newer file and preserves its exact bytes. The other list can still be opened, changed, and reopened. |
| v1 | Try a bare array, malformed JSON, and a v1 file with one invalid record among valid records. | Each case blocks writes to the affected file, including after retry. The complete original file survives. |
| Favorites v2 | Open the frozen v1 fixtures, reorder Favorites, and reopen both files. | Opening initially preserves the v1 files and shows Favorites in their stored order. A successful move saves Favorites at version 2 with the same records in the new order. Reopening preserves the new order and leaves the files untouched. Recents retains its exact bytes. |
| Favorites v2 | Force a failure on the first write after opening Favorites v1. Restore write access and retry. | The failed attempt preserves the v1 bytes. Retry produces the same records as a clean upgrade, with zero duplicate entries and zero launcher requests. |

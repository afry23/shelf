@F-APP-20 @F-DUP-8 @M25
Feature: The trash
  The trash page lists what was deleted, the newest deletion first, and takes a deletion back with one click. What is
  deleted for good (Tools) is gone from the list; a deletion that shelf can no longer revert is shown without a button.

  Scenario: An empty trash
    Given the app has no token
    And an empty library
    And shelf answers "trash.list" with {"runs": [], "files": 0, "bytes": 0}
    When I open "/trash"
    Then the heading "Trash" is shown
    And the page shows the text "The trash is empty."

  Scenario: The deletions are listed with their files
    Given the app has no token
    And an empty library
    And shelf answers "trash.list" with {"runs": [{"id": "20261024T101500.000Z", "label": "delete", "at": "2026-10-24T10:15:00.000+00:00", "files": ["Ibryam/Kubernetes Patterns/kp.pdf"], "bytes": 2048, "restorable": true}, {"id": "20261023T080000.000Z", "label": "dupes", "at": "2026-10-23T08:00:00.000+00:00", "files": ["Davis/Cloud Native Patterns/b.epub", "Davis/Cloud Native Patterns/book.json"], "bytes": 4096, "restorable": true}], "files": 3, "bytes": 6144}
    When I open "/trash"
    Then the list "Deletions" has 2 items
    And the page shows the text "Ibryam/Kubernetes Patterns/kp.pdf"
    And the page shows the text "Davis/Cloud Native Patterns/b.epub"
    And the page shows the text "3 files (6.0 KB)"
    And the "Restore 20261024T101500.000Z" button is shown

  Scenario: A deletion is taken back
    Given the app has no token
    And an empty library
    And shelf answers "trash.list" with {"runs": [{"id": "20261024T101500.000Z", "label": "delete", "at": "2026-10-24T10:15:00.000+00:00", "files": ["Ibryam/Kubernetes Patterns/kp.pdf"], "bytes": 2048, "restorable": true}], "files": 1, "bytes": 2048}
    And shelf answers "trash.restore" with {"label": "delete", "reverted": 1, "skipped": []}
    And I opened "/trash"
    When I click the "Restore 20261024T101500.000Z" button
    Then the page shows the text "Restored the delete run: 1 file is back."

  Scenario: A file whose place is taken is kept in the trash
    Given the app has no token
    And an empty library
    And shelf answers "trash.list" with {"runs": [{"id": "20261024T101500.000Z", "label": "delete", "at": "2026-10-24T10:15:00.000+00:00", "files": ["Ibryam/Kubernetes Patterns/kp.pdf"], "bytes": 2048, "restorable": true}], "files": 1, "bytes": 2048}
    And shelf answers "trash.restore" with {"label": "delete", "reverted": 0, "skipped": [{"path": ".shelf/trash/20261024T101500.000Z/Ibryam/Kubernetes Patterns/kp.pdf", "reason": "target taken"}]}
    And I opened "/trash"
    When I click the "Restore 20261024T101500.000Z" button
    Then the page shows the text "Restored the delete run: 0 files are back."
    And the page shows the text "Kept Ibryam/Kubernetes Patterns/kp.pdf: target taken"

  Scenario: A deletion that cannot be reverted has no button
    Given the app has no token
    And an empty library
    And shelf answers "trash.list" with {"runs": [{"id": "20250101T000000.000Z", "label": "", "at": "2025-01-01T00:00:00.000+00:00", "files": ["Old/old.epub"], "bytes": 10, "restorable": false}], "files": 1, "bytes": 10}
    When I open "/trash"
    Then the page shows the text "Old/old.epub"
    And the page shows the text "cannot be restored"
    And the "Restore 20250101T000000.000Z" button is not shown

  Scenario: Shelf refuses to restore
    Given the app has no token
    And an empty library
    And shelf answers "trash.list" with {"runs": [{"id": "20261024T101500.000Z", "label": "delete", "at": "2026-10-24T10:15:00.000+00:00", "files": ["a/b.pdf"], "bytes": 1, "restorable": true}], "files": 1, "bytes": 1}
    And I opened "/trash"
    And shelf answers "trash.restore" with the error "NotFound" and the message "no such entry in the trash: 20261024T101500.000Z"
    When I click the "Restore 20261024T101500.000Z" button
    Then an alert says "no such entry in the trash"

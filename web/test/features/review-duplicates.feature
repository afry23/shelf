@F-APP-13 @M25
Feature: Review and duplicates
  The review page lists what the import was not sure about: a file that may belong to another book, a file that
  could not be read, weak metadata. The duplicates page lists files that are the same, and works that probably are
  one book. A merge or a trash is asked for twice, because shelf undo cannot always take it back.

  Scenario: Nothing to review
    Given the app has no token
    And an empty library
    And shelf answers "review.list" with {"total": 0, "entries": []}
    When I open "/review"
    Then the heading "Review" is shown
    And the page shows the text "Nothing to review"

  Scenario: The entries of the queue
    Given the app has no token
    And a review queue with a grouping, an extraction error and a weak metadata entry
    When I open "/review"
    Then the page shows the text "3 entries to decide."
    And the page shows the text "May belong to another book"
    And the page shows the text "Could not be read"
    And the page shows the text "Weak metadata"
    And the page shows the text "Books/broken.pdf"
    And the page shows the text "86 %, same title, same author"
    And the link "Kubernetes Patterns" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: A merge is asked for twice
    Given the app has no token
    And a review queue with a grouping, an extraction error and a weak metadata entry
    And shelf merges the review entry "r1" into "01J9Z3K0000000000000000001" and moves 2 files
    And I opened "/review"
    When I click the "Merge into Kubernetes Patterns" button
    Then the "Confirm merge" button is shown
    When I click the "Confirm merge" button
    Then the page shows the text "Merged into Kubernetes Patterns: 2 files moved. A merge cannot be undone with shelf undo."

  Scenario: A merge can be called off
    Given the app has no token
    And a review queue with a grouping, an extraction error and a weak metadata entry
    And I opened "/review"
    When I click the "Merge into Kubernetes Patterns" button
    And I click the "Cancel merge" button
    Then the "Confirm merge" button is not shown
    And the "Merge into Kubernetes Patterns" button is shown

  Scenario: Two works are kept apart
    Given the app has no token
    And a review queue with a grouping, an extraction error and a weak metadata entry
    And shelf dismisses the review entry "r1"
    And I opened "/review"
    When I click the "Keep apart: r1" button
    Then the page shows the text "Kept apart. They are not suggested again."

  Scenario: An entry is dismissed
    Given the app has no token
    And a review queue with a grouping, an extraction error and a weak metadata entry
    And shelf dismisses the review entry "r2"
    And I opened "/review"
    When I click the "Dismiss: r2" button
    Then the page shows the text "Dismissed."

  Scenario: Shelf refuses a merge
    Given the app has no token
    And a review queue with a grouping, an extraction error and a weak metadata entry
    And shelf answers "review.accept" with the error "Conflict" and the message "the entry is already decided"
    And I opened "/review"
    When I click the "Merge into Kubernetes Patterns" button
    And I click the "Confirm merge" button
    Then an alert says "the entry is already decided"

  Scenario: No duplicates
    Given the app has no token
    And an empty library
    And shelf answers "duplicates.list" with {"total": 0, "groups": []}
    And shelf answers "duplicates.probable" with {"total": 0, "note": null, "pairs": []}
    When I open "/duplicates"
    Then the heading "Duplicates" is shown
    And the page shows the text "No duplicates"

  Scenario: Groups of duplicate files
    Given the app has no token
    And two groups of duplicate files
    When I open "/duplicates"
    Then the page shows the text "2 groups of duplicates"
    And the page shows the text "Identical files"
    And the page shows the text "Different files of one book"
    And the page shows the text "These files have the same content."
    And the page shows the text "These are different pdf files of one book."
    And the page shows the text "Suggested to keep"
    And the page shows the text "Books/a/kp.epub"
    And the page shows the text "1.0 MB"
    And the page shows the text "7 of 8"

  Scenario Outline: A file is kept or trashed after a second click
    Given the app has no token
    And two groups of duplicate files
    And shelf answers "duplicates.<action>" with {"trashed": 1, "worksRemoved": ["01J9Z3K0000000000000000002"]}
    And I opened "/duplicates"
    When I click the "<button>: kp.epub" button
    Then the "Confirm <action>" button is shown
    When I click the "Confirm <action>" button
    Then the page shows the text "Moved 1 file to the trash. 1 work was removed. Undo with shelf undo."

    Examples:
      | action | button        |
      | keep   | Keep this file |
      | trash  | Move to trash  |

  Scenario: A group is marked as no duplicates
    Given the app has no token
    And two groups of duplicate files
    And shelf answers "duplicates.ignore" with {"trashed": 0, "worksRemoved": []}
    And I opened "/duplicates"
    When I click the "Not duplicates: kp.epub" button
    Then the page shows the text "Marked as not duplicates."
    And the page does not show the text "Undo with shelf undo."

  Scenario: A file is split off into a work of its own
    Given the app has no token
    And two groups of duplicate files
    And shelf splits the file "01J9Z3K0000000000000000001~b.pdf" off into the work "NEWWORK"
    And I opened "/duplicates"
    When I click the "Split into own work: b.pdf" button
    And I click the "Confirm split" button
    Then the page shows the text "Split b.pdf off into a work of its own."
    And the link "Open the new work" goes to "/works/NEWWORK"

  Scenario: Probable duplicates are only shown
    Given the app has no token
    And a probable pair of works
    When I open "/duplicates"
    Then the page shows the text "1 pair of works that probably are one book."
    And the page shows the text "Same text (distance 3), Similar meaning (0.93)"
    And the link "Kubernetes Patterns" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: A probable pair is merged after a second click
    Given the app has no token
    And a probable pair of works
    And shelf merges the work "01J9Z3K0000000000000000002" into "01J9Z3K0000000000000000001" and moves 1 file
    And I opened "/duplicates"
    When I click the "Merge the other into: Kubernetes Patterns" button
    And I click the "Confirm merge" button
    Then the page shows the text "Merged Kubernetes Patterns 2nd into Kubernetes Patterns: 1 file moved."
    And the link "Open the merged work" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: A probable pair is marked as no duplicate
    Given the app has no token
    And a probable pair of works
    And shelf answers "duplicates.ignoreProbable" with {"trashed": 0, "worksRemoved": []}
    And I opened "/duplicates"
    When I click the "Not a duplicate" button
    Then the page shows the text "Marked as not duplicates."

  Scenario: Shelf cannot be reached
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I open "/duplicates"
    Then an alert says "shelf is not reachable"

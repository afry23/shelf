@F-APP-14 @M25
Feature: Organize, statistics and the health check
  The organize page shows where a pattern would put the files and moves them after a second click; the last change
  can be taken back. The statistics show the library in numbers and what was read. The health check shows what is
  broken or incomplete and what to do about it.

  Scenario: Everything is where the pattern puts it
    Given the app has no token
    And shelf would move 0 files of 0 works and leave 5 where they are with the pattern "{author}/{title}"
    When I open "/organize"
    Then the heading "Organize" is shown
    And the page shows the text "Everything is where the pattern puts it"
    And the page shows the text "5 files already in place."
    And the "Pattern" field holds "{author}/{title}"

  Scenario: The moves are listed
    Given the app has no token
    And shelf would move 2 files of 2 works and leave 1 where they are with the pattern "{author}/{title}"
    When I open "/organize"
    Then the page shows the text "2 files of 2 works would move; 1 file already in place."
    And the list "Moves" has 2 items
    And the page shows the text "Old/file-1.epub"
    And the page shows the text "New/file-1.epub"

  Scenario: Another pattern is tried
    Given the app has no token
    And shelf would move 2 files of 2 works and leave 1 where they are with the pattern "{author}/{title}"
    And shelf would move 1 files of 1 works and leave 0 where they are with the pattern "{year}/{title}"
    And I opened "/organize"
    When I try the pattern "{year}/{title}"
    Then the page shows the text "1 file of 1 work would move"
    And the "Pattern" field holds "{year}/{title}"

  Scenario: The files are moved after a second click
    Given the app has no token
    And shelf would move 2 files of 2 works and leave 1 where they are with the pattern "{author}/{title}"
    And shelf moves the files with the pattern "{author}/{title}" and leaves one in place
    And I opened "/organize"
    When I click the "Move the files" button
    Then the "Confirm move" button is shown
    When I click the "Confirm move" button
    Then the page shows the text "Moved 2 files of 2 works."
    And the page shows the text "Left in place: Old/x.epub (the target is taken)"

  Scenario: Moving can be called off
    Given the app has no token
    And shelf would move 2 files of 2 works and leave 1 where they are with the pattern "{author}/{title}"
    And I opened "/organize"
    When I click the "Move the files" button
    And I click the "Cancel move" button
    Then the "Confirm move" button is not shown
    And the "Move the files" button is shown

  Scenario: Files that cannot move are listed
    Given the app has no token
    And shelf would move 2 files of 2 works and leave 1 where they are with the pattern "{author}/{title}"
    And shelf lists the collision "Old/x.epub" for "New/x.epub" because "the target is taken"
    When I open "/organize"
    Then the page shows the text "Left where they are"
    And the page shows the text "New/x.epub"

  Scenario: The last change is taken back
    Given the app has no token
    And shelf would move 2 files of 2 works and leave 1 where they are with the pattern "{author}/{title}" and the undo "organize"
    And shelf undoes the last "organize" run and keeps "Old/y.epub" because "it was changed since"
    And I opened "/organize"
    When I click the "Undo organize" button
    Then the page shows the text "Reverted the last organize run."
    And the page shows the text "Kept Old/y.epub: it was changed since"

  Scenario: Shelf refuses a pattern
    Given the app has no token
    And shelf would move 2 files of 2 works and leave 1 where they are with the pattern "{author}/{title}"
    And I opened "/organize"
    And shelf answers "organize.preview" with the error "Invalid" and the message "the pattern has an unknown field {foo}"
    When I try the pattern "{foo}"
    Then an alert says "unknown field {foo}"

  Scenario: Nothing read yet
    Given the app has no token
    And shelf has the statistics of an unread library
    When I open "/stats"
    Then the heading "Statistics" is shown
    And the page shows the text "Nothing read yet."

  Scenario: The library in numbers and what was read
    Given the app has no token
    And shelf has the statistics of a library that was read in
    When I open "/stats"
    Then the page shows the text "3 works, 4 files, 1.0 MB"
    And the page shows the text "2 authors, 5 tags"
    And the page shows the text "epub 3, pdf 1"
    And the page shows the text "1 read, 1 reading, 1 unread"
    And the list "Finished by month" has 3 items
    And the month "2026-02" has 0 books
    And the page shows the text "2 books are marked as read without a date."
    And the link "Kubernetes Patterns" goes to "/works/01J9Z3K0000000000000000001"
    And the page shows the text "2026-03-05"

  Scenario: Shelf cannot be reached
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I open "/stats"
    Then an alert says "shelf is not reachable"

  Scenario: A healthy library
    Given the app has no token
    And shelf has a health report with no findings
    When I open "/doctor"
    Then the heading "Health check" is shown
    And the page shows the text "3 works checked: no errors, no warnings, no notes."

  Scenario: The findings of the health check
    Given the app has no token
    And shelf has a health report with an error and a warning
    When I open "/doctor"
    Then the page shows the text "1 error, 1 warning, 0 notes in 3 works"
    And the page shows the text "A sidecar cannot be read (2)"
    And the page shows the text "Broken Book"
    And the page shows the text "line 3"
    And the page shows the text "Run shelf reindex"
    And the page shows the text "Index is behind"

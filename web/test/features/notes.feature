@F-APP-17 @M25
Feature: Notes on the page of a book, and the highlights of the day
  The page of a book lists the highlights, notes and bookmarks of all its files and leads to their places. A few
  highlights come back each day on the highlights page, which also exports all notes.

  Scenario: A book without notes has no tab for them
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has no notes
    When I open "/works/01J9Z3K0000000000000000001"
    Then the page does not show the text "Highlights and notes"

  Scenario: The tab lists the notes with links to their places
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And the file "01J9Z3K0000000000000000001~kp.epub" has a bookmark at "page=7"
    When I open "/works/01J9Z3K0000000000000000001?tab=notes"
    Then the tab "Highlights and notes (2)" is selected
    And the link "Sidecars extend containers" goes to "/read/01J9Z3K0000000000000000001~kp.epub#cfi=epubcfi(/6/4!/4/2)"
    And the link "Page 7" goes to "/read/01J9Z3K0000000000000000001~kp.epub#page=7"
    And the page shows the text "first"

  Scenario: A note is edited on the page of the book
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And I opened "/works/01J9Z3K0000000000000000001?tab=notes"
    When I click the "Edit note: Sidecars extend containers" button
    And I save the note "second"
    Then the page shows the text "second"

  Scenario: A highlight is deleted on the page of the book
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And the file "01J9Z3K0000000000000000001~kp.epub" has a bookmark at "page=7"
    And I opened "/works/01J9Z3K0000000000000000001?tab=notes"
    When I click the "Delete highlight: Sidecars extend containers" button
    Then the list "Notes" has 1 items

  Scenario: No highlights yet
    Given the app has no token
    And the sample works
    And shelf has the highlights of the day "2026-11-30" with 0 highlights
    When I open "/highlights"
    Then the heading "Highlights" is shown
    And the page shows the text "No highlights yet"

  Scenario: The highlights of the day
    Given the app has no token
    And the sample works
    And shelf has the highlights of the day "2026-11-30" with 1 highlights
    When I open "/highlights"
    Then the page shows the text "From your reading, for 2026-11-30."
    And the page shows the text "Pods share a network"
    And the page shows the text "Kubernetes Patterns, Page 12"
    And the page shows the text "Bilgin Ibryam"
    And the link "Kubernetes Patterns" goes to "/read/01J9Z3K0000000000000000001~kp.epub#page=12"
    And the page shows the text "important"

  Scenario: The export is linked
    Given the app has no token
    And the sample works
    And shelf has the highlights of the day "2026-11-30" with 0 highlights
    When I open "/highlights"
    Then the link "Export Markdown" goes to "/tools/notes-export?format=markdown"
    And the link "Export Readwise CSV" goes to "/tools/notes-export?format=readwise-csv"

  Scenario: Shelf cannot be reached
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I open "/highlights"
    Then an alert says "shelf is not reachable"

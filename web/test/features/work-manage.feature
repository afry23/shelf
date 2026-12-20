@F-APP-8 @M25
Feature: Links, similar books and managing a work
  A person links works that belong together, sees similar books, exports a work and merges or deletes it.
  Anything that cannot be undone asks first.

  Scenario: A work without links says so
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Links" tab
    Then the page shows the text "No links yet"

  Scenario: Two works are linked with a note, and the link shows on both
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Links" tab
    And I search a work to link for "event"
    Then the list "Works to link" has 1 items
    When I choose the work "Event Sourcing in Practice" to link
    And I link it with the note "same pattern, other angle"
    Then the list "Links" has 1 items
    And the first item of the list "Links" is "Event Sourcing in Practice"
    And the note of the link "Event Sourcing in Practice" is "same pattern, other angle"
    When I open "/works/01J9Z3K0000000000000000002?tab=links"
    Then the first item of the list "Links" is "Kubernetes Patterns"

  Scenario: Nothing found to link
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    When I search a work to link for "zzz"
    Then the page shows the text "No other work found"

  Scenario: A work is not offered to link with itself
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    When I search a work to link for "kubernetes"
    Then the page shows the text "No other work found"

  Scenario: The note of a link is changed and the link is removed
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And the works "01J9Z3K0000000000000000001" and "01J9Z3K0000000000000000002" are linked
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    When I change the note of the link "Event Sourcing in Practice" to "a reply"
    Then the note of the link "Event Sourcing in Practice" is "a reply"
    When I click the "Remove link Event Sourcing in Practice" button
    Then the page shows the text "No links yet"

  Scenario: Similar books have a tab of their own when shelf knows some
    Given the app has no token
    And the sample works
    And shelf finds the similar book "Event Sourcing in Practice" for the work "01J9Z3K0000000000000000001"
    When I open "/works/01J9Z3K0000000000000000001?tab=similar"
    Then the tabs are "Description, Contents, Files (1), Similar books (1), Review, Links, Manage"
    And the first item of the list "Similar books" is "Event Sourcing in Practice"

  Scenario: The tabs of a book with nothing similar
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000001"
    Then the tabs are "Description, Contents, Files (1), Review, Links, Manage"

  Scenario: Export and citation links need a cite key
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=manage"
    Then the page shows the text "Set a cite key"
    When I open "/works/01J9Z3K0000000000000000003?tab=manage"
    Then the link "Export Markdown" goes to "/works/01J9Z3K0000000000000000003/export.md"
    And the link "BibTeX" goes to "/works/01J9Z3K0000000000000000003/citation/bibtex"

  Scenario: The export is a download
    Given the app has no token
    And the sample works
    And shelf exports the work "01J9Z3K0000000000000000003" as "verteilte2015.md" with the text "# Verteilte Systeme"
    When I request "/works/01J9Z3K0000000000000000003/export.md"
    Then the answer status is 200
    And the answer header "content-disposition" starts with "attachment; filename="
    And the answer body is "# Verteilte Systeme"

  Scenario: The citation is a download in the format asked for
    Given the app has no token
    And the sample works
    And shelf cites the work "01J9Z3K0000000000000000003" in "bibtex" as "verteilte2015.bib" with the text "@book{verteilte2015}"
    When I request "/works/01J9Z3K0000000000000000003/citation/bibtex"
    Then the answer status is 200
    And the answer body is "@book{verteilte2015}"

  Scenario: An export of an unknown work is not found
    Given the app has no token
    And the sample works
    When I request "/works/NOPE/export.md"
    Then the answer status is 404

  Scenario: Merging asks first and moves nothing before
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/works/01J9Z3K0000000000000000001?tab=manage"
    When I search a work to merge in for "event"
    And I click the "Merge into this book" button
    Then the page shows the text "A merge cannot be undone"
    When I click the "Cancel merge" button
    And I click the "Files" tab
    Then the tabs are "Description, Contents, Files (1), Review, Links, Manage"

  Scenario: A merge moves the files of the other work here
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/works/01J9Z3K0000000000000000001?tab=manage"
    When I search a work to merge in for "event"
    And I click the "Merge into this book" button
    And I click the "Confirm merge" button
    Then the page shows the text "Merged Event Sourcing in Practice into this book: 1 file moved"
    When I click the "Files" tab
    Then the tabs are "Description, Contents, Files (2), Review, Links, Manage"

  Scenario: Deleting asks first
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=manage"
    When I click the "Delete this work" button
    Then the page shows the text "Move Kubernetes Patterns and its file to the trash?"
    When I click the "Cancel delete" button
    Then the "Delete this work" button is shown

  Scenario: A deleted work goes to the trash and the library opens
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=manage"
    When I click the "Delete this work" button
    And I click the "Confirm delete" button
    Then I am sent to "/library"
    When I open "/works/01J9Z3K0000000000000000001"
    Then the page shows the text "This book is not in the library"

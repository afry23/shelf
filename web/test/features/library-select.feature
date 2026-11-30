@F-APP-11 @F-BLK-3 @M25
Feature: Several books at once, and saved searches
  A person ticks books in the library and changes them together: a reading status, a language, tags. The changes
  are shown before they are made. Saved searches are kept by shelf and listed next to the filters.

  Scenario: The books can be ticked
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Select books" button
    And I tick the book "Kubernetes Patterns"
    And I tick the book "Event Sourcing in Practice"
    Then the page shows the text "2 selected"
    And the book "Kubernetes Patterns" is ticked
    And the book "Verteilte Systeme verstehen" is not ticked

  Scenario: Nothing is ticked before the person asks to select
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the "Edit selection" button is not shown
    And the page does not show the text "selected"

  Scenario: A tick can be taken back
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Select books" button
    And I tick the book "Kubernetes Patterns"
    And I tick the book "Kubernetes Patterns"
    Then the page shows the text "0 selected"
    And the "Edit selection" button is disabled

  Scenario: All books of the page are ticked and the selection is cleared
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Select books" button
    And I click the "Select this page" button
    Then the page shows the text "3 selected"
    When I click the "Clear selection" button
    Then the page shows the text "0 selected"

  Scenario: Leaving the selection mode forgets the ticks
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Select books" button
    And I click the "Select this page" button
    And I click the "Select books" button
    Then the page does not show the text "selected"

  Scenario: Changes are shown before they are made
    Given the app has no token
    And a library of three sample books
    And shelf would change the works "01J9Z3K0000000000000000001, 01J9Z3K0000000000000000002" to read
    And I opened "/library"
    When I click the "Select books" button
    And I tick the book "Kubernetes Patterns"
    And I tick the book "Event Sourcing in Practice"
    And I click the "Edit selection" button
    And I set the reading status of the selection to "read"
    And I preview the changes
    Then the page shows the text "2 of 2 books change"
    And the page shows the text "readStatus"
    And the page shows the text "unread"
    And the "Apply to 2 books" button is shown

  Scenario: The changes are applied and the selection is done
    Given the app has no token
    And a library of three sample books
    And shelf would change the works "01J9Z3K0000000000000000001, 01J9Z3K0000000000000000002" to read
    And I opened "/library"
    When I click the "Select books" button
    And I tick the book "Kubernetes Patterns"
    And I tick the book "Event Sourcing in Practice"
    And I click the "Edit selection" button
    And I set the reading status of the selection to "read"
    And I preview the changes
    And I click the "Apply to 2 books" button
    Then the page shows the text "Changed 2 books. Undo with shelf undo."
    And the page does not show the text "selected"

  Scenario: Tags are added and removed for the selection
    Given the app has no token
    And a library of three sample books
    And shelf would change the works "01J9Z3K0000000000000000001" with the tags added "to-read, cloud/azure" and removed "old"
    And I opened "/library"
    When I click the "Select books" button
    And I tick the book "Kubernetes Patterns"
    And I click the "Edit selection" button
    And I add the tags "to-read, cloud/azure" and remove the tags "old"
    And I preview the changes
    Then the page shows the text "1 of 1 book change"

  Scenario: Nothing to change is said
    Given the app has no token
    And a library of three sample books
    And shelf answers "works.bulkEdit" with the error "Invalid" and the message "nothing to change; give set, addTags or removeTags"
    And I opened "/library"
    When I click the "Select books" button
    And I tick the book "Kubernetes Patterns"
    And I click the "Edit selection" button
    And I preview the changes
    Then an alert says "nothing to change"

  Scenario: The form can be closed
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Select books" button
    And I tick the book "Kubernetes Patterns"
    And I click the "Edit selection" button
    And I click the "Cancel editing the selection" button
    Then the page does not show the text "Preview changes"

  Scenario: Saved searches are listed next to the filters
    Given the app has no token
    And a library of three sample books
    And shelf has the saved searches "cloud" for "tag:cloud" and "german" for "language:de"
    When I open "/library"
    Then the link "cloud" goes to "/library?q=tag%3Acloud"
    And the link "german" goes to "/library?q=language%3Ade"

  Scenario: A search is saved under a name
    Given the app has no token
    And a library of three sample books
    And shelf saves the search "german" for "language:de"
    And I opened "/library?q=language%3Ade"
    When I save the search as "german"
    Then the page shows the text "Saved the search german."

  Scenario: There is nothing to save without a search
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the page does not show the text "Save search"

  Scenario: A saved search is removed
    Given the app has no token
    And a library of three sample books
    And shelf has the saved searches "cloud" for "tag:cloud" and "german" for "language:de"
    And shelf removes the saved search "cloud"
    And I opened "/library"
    When I click the "Remove saved search cloud" button
    Then the page shows the text "Removed the saved search cloud."

  Scenario: Shelf refuses a name
    Given the app has no token
    And a library of three sample books
    And shelf answers "savedSearches.save" with the error "Invalid" and the message "the name 'a b' cannot be used"
    And I opened "/library?q=language%3Ade"
    When I save the search as "a b"
    Then an alert says "the name 'a b' cannot be used"

@F-APP-24 @M27
Feature: Reading lists for topics
  A person keeps a list for each subject, such as "Go Programming", in the order they mean to read it. The reading
  list page shows the lists and how far they are read; a list has a page of its own; the page of a book and the
  selection in the library put books on a list. Every change goes through shelf.

  Scenario: There are no topic lists yet
    Given the app has no token
    And the sample works
    When I open "/reading-list"
    Then the page shows the text "No topic lists yet"

  Scenario: The lists and their progress are shown
    Given the app has no token
    And the sample works
    And the topic list "Go Programming" with the works "01J9Z3K0000000000000000001, 01J9Z3K0000000000000000003"
    When I open "/reading-list"
    Then the list "Topic lists" has 1 items
    And the page shows the text "1 of 2 read"
    And the link "Go Programming" goes to "/reading-list/L1"

  Scenario: A new list is made
    Given the app has no token
    And the sample works
    And I opened "/reading-list"
    When I create the topic list "Architecture"
    Then the link "Architecture" goes to "/reading-list/L1"
    And the page shows the text "0 of 0 read"

  Scenario: A name that is taken is refused
    Given the app has no token
    And the sample works
    And the topic list "Architecture" with the works "01J9Z3K0000000000000000001"
    And I opened "/reading-list"
    When I create the topic list "architecture"
    Then an alert says "there is a reading list 'architecture' already"

  Scenario: A list shows its works in order
    Given the app has no token
    And the sample works
    And the topic list "Go Programming" with the works "01J9Z3K0000000000000000001, 01J9Z3K0000000000000000003"
    When I open "/reading-list/L1"
    Then the heading "Go Programming" is shown
    And the list "Go Programming" has 2 items
    And the first item of the list "Go Programming" is "Kubernetes Patterns"
    And the page shows the text "1 of 2 read"
    And the "Move up: Kubernetes Patterns" button is disabled

  Scenario Outline: A work is moved
    Given the app has no token
    And the sample works
    And the topic list "Go" with the works "01J9Z3K0000000000000000001, 01J9Z3K0000000000000000002"
    And I opened "/reading-list/L1"
    When I click the "<button>" button
    Then the first item of the list "Go" is "Event Sourcing in Practice"

    Examples:
      | button                           |
      | Move down: Kubernetes Patterns   |
      | Move up: Event Sourcing in Practice |

  Scenario: A work that is marked as read stays and counts
    Given the app has no token
    And the sample works
    And the topic list "Go" with the works "01J9Z3K0000000000000000001, 01J9Z3K0000000000000000002"
    And I opened "/reading-list/L1"
    When I click the "Mark as read: Kubernetes Patterns" button
    Then the list "Go" has 2 items
    And the page shows the text "1 of 2 read"

  Scenario: A work is taken off the list
    Given the app has no token
    And the sample works
    And the topic list "Go" with the works "01J9Z3K0000000000000000001"
    And I opened "/reading-list/L1"
    When I click the "Remove from the list: Kubernetes Patterns" button
    Then the page shows the text "No books on this list yet"

  Scenario: A list is renamed
    Given the app has no token
    And the sample works
    And the topic list "Go" with the works "01J9Z3K0000000000000000001"
    And I opened "/reading-list/L1"
    When I click the "Rename list" button
    And I rename the list to "Golang"
    Then the heading "Golang" is shown

  Scenario: A list is deleted only after a second click
    Given the app has no token
    And the sample works
    And the topic list "Go" with the works "01J9Z3K0000000000000000001"
    And I opened "/reading-list/L1"
    When I click the "Delete list" button
    Then the page shows the text "The books stay"
    When I click the "Confirm delete list" button
    Then I am sent to "/reading-list"

  Scenario: A list that does not exist
    Given the app has no token
    And the sample works
    When I open "/reading-list/L9"
    Then an alert says "no reading list 'L9'"

  Scenario: A book is put on a list from its page and taken off again
    Given the app has no token
    And the sample works
    And the topic list "Go" with the works "01J9Z3K0000000000000000002"
    And I opened "/works/01J9Z3K0000000000000000001"
    Then the box "List Go" is not ticked
    When I tick the box "List Go"
    Then the box "List Go" is ticked
    When I tick the box "List Go"
    Then the box "List Go" is not ticked

  Scenario: A new list is made from the page of a book
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I create the list "Architecture" from the page of the book
    Then the box "List Architecture" is ticked

  Scenario: The selected books of the library are put on a list
    Given the app has no token
    And a library of three sample books
    And the topic list "Go" with the works ""
    And I opened "/library"
    When I click the "Select books" button
    And I click the "Select this page" button
    And I add the selection to the list "L1"
    Then the page shows the text "Added 3 books to Go."
    And the page does not show the text "selected"

@F-APP-12 @F-PAP-8 @M25
Feature: New works from the library page
  A person makes a work of a file from their computer, with the values that should replace what the file says, or
  loads a paper from the internet by its DOI or arXiv ID. Both lead to the page of the new work.

  Scenario: A work is made of a file
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I choose the file for the new work "notes.pdf" with the content "%PDF-1.4"
    And I create the work
    Then I am sent to "/works/NEW-notes.pdf"

  Scenario: The values of the person replace what the file says
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I choose the file for the new work "notes.pdf" with the content "%PDF-1.4"
    And I fill the new work with the title "Cloud Notes", the author "Ada Example", the year "2024" and the type "paper"
    And I create the work
    Then I am sent to "/works/NEW-notes.pdf"
    When I open "/works/NEW-notes.pdf"
    Then the heading "Cloud Notes" is shown
    And the page shows the text "Ada Example"
    And the page shows the text "2024"

  Scenario: Without a file there is nothing to make
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I create the work
    Then an alert says "Choose a file or give a web address."

  Scenario Outline: The chosen file is shown with its size and can be removed
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I choose the file for the new work "<name>" with the content "<content>"
    Then the page shows the text "<name>"
    And the page shows the text "<size>"
    When I click the "Remove <name>" button
    And I create the work
    Then an alert says "Choose a file or give a web address."

    Examples:
      | name      | content     | size |
      | notes.pdf | %PDF-1.4    | 8 B  |
      | kp.epub   | PK epub zip | 11 B |

  Scenario: A file that is no book is refused
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I choose the file for the new work "photo.png" with the content "x"
    And I create the work
    Then an alert says "photo.png is not a book file"

  Scenario: Shelf refuses the year
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I choose the file for the new work "notes.pdf" with the content "%PDF-1.4"
    And I give the new work the year "soon"
    And I create the work
    Then an alert says "year 'soon' is not a number"

  Scenario: The form can be closed
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I click the "Cancel new work" button
    Then the page does not show the text "Create work"

  Scenario: A paper is loaded by its arXiv ID
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And shelf fetches the paper "1706.03762" as the work "01J9Z3K0000000000000000009"
    And I opened "/library"
    When I click the "Add paper" button
    And I fetch the paper "1706.03762"
    Then I am sent to "/works/01J9Z3K0000000000000000009"

  Scenario: A paper needs a reference
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "Add paper" button
    And I fetch the paper "  "
    Then an alert says "Enter a DOI or an arXiv ID first."

  Scenario: Shelf cannot find the paper
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And shelf answers "works.fetch" with the error "Failed" and the message "no paper found for 0000.00000"
    And I opened "/library"
    When I click the "Add paper" button
    And I fetch the paper "0000.00000"
    Then an alert says "no paper found for 0000.00000"

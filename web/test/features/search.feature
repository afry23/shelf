@F-APP-6 @M25
Feature: Search
  A person searches the library by words, by meaning or by both, and opens a book or the place in it where the
  words were found. The search field is in every page; the query and the options are in the address.

  Scenario: Every page has a search field that leads to the search page
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the page has a search field that sends to "/search"

  Scenario: Without a query the page explains what to type
    Given the app has no token
    And a library of three sample books
    When I open "/search"
    Then the page shows the text "Type a word or a phrase"

  Scenario: A full text search shows books with the places where the words were found
    Given the app has no token
    And a library of three sample books
    And shelf finds for the query "kubernetes" in mode "fulltext" these books:
      | id                         | title                      | authors        | year | formats | passages                                                          |
      | 01J9Z3K0000000000000000001 | Kubernetes Patterns        | Bilgin Ibryam  | 2019 | epub    | epubcfi(/6/4!/4/2)::Section 2::The [sidecar] container extends      |
      | 01J9Z3K0000000000000000002 | Event Sourcing in Practice | Jördis Ålander | 2021 | pdf     | page=2::Page 2::[Kubernetes] is only mentioned once here            |
    When I open "/search?q=kubernetes"
    Then the page shows the text "2 books for “kubernetes”"
    And the list "Results" has 2 items
    And the first item of the list "Results" is "Kubernetes Patterns"
    And the link "Open at Page 2" goes to "/read/F-01J9Z3K0000000000000000002#page=2"
    And the link "Open at Section 2" goes to "/read/F-01J9Z3K0000000000000000001#cfi=epubcfi(/6/4!/4/2)"
    And the passage "Page 2" marks the word "Kubernetes"

  Scenario: Nothing found
    Given the app has no token
    And a library of three sample books
    And shelf finds for the query "zzz" in mode "fulltext" these books:
      | id | title | authors | year | formats | passages |
    When I open "/search?q=zzz"
    Then the page shows the text "Nothing found for zzz"

  Scenario Outline: The mode and the scope go to shelf and into the address
    Given the app has no token
    And a library of three sample books
    And shelf finds for the query "patterns" in mode "<mode>" these books:
      | id                         | title               | authors       | year | formats | passages |
      | 01J9Z3K0000000000000000001 | Kubernetes Patterns | Bilgin Ibryam | 2019 | epub    |          |
    And I opened "/search?q=patterns"
    When I click the "<button>" button
    Then the "<button>" button is pressed
    And the browser address contains "<address>"
    And the page shows the text "1 book for “patterns”"

    Examples:
      | mode     | button  | address       |
      | semantic | Meaning | mode=semantic |
      | hybrid   | Both    | mode=hybrid   |

  Scenario: Titles only is sent as the scope
    Given the app has no token
    And a library of three sample books
    And shelf finds for the query "patterns" with the scope "title" these books:
      | id                         | title               | authors       | year | formats | passages |
      | 01J9Z3K0000000000000000001 | Kubernetes Patterns | Bilgin Ibryam | 2019 | epub    |          |
    And I opened "/search?q=patterns"
    When I click the "Titles only" button
    Then the browser address contains "scope=title"
    And the page shows the text "1 book for “patterns”"

  Scenario: The level can be chosen for a search by meaning but not for a full text search
    Given the app has no token
    And a library of three sample books
    And I opened "/search?q=patterns"
    Then the "Passages" button is not shown
    When I click the "Meaning" button
    Then the "Passages" button is shown
    When I click the "Titles only" button
    Then the "Passages" button is not shown

  Scenario: A note from shelf is shown
    Given the app has no token
    And a library of three sample books
    And shelf answers "search" with {"total": 0, "results": [], "note": "No embeddings yet. Run shelf embed."}
    When I open "/search?q=patterns&mode=semantic"
    Then the page shows the text "No embeddings yet"

  Scenario: A query that shelf refuses is explained
    Given the app has no token
    And a library of three sample books
    And shelf answers "search" with the error "Invalid" and the message "year: 'abc' is not a number"
    When I open "/search?q=year%3Aabc"
    Then an alert says "year"

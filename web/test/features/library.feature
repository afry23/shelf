@F-APP-5 @M25
Feature: The library as a shelf
  A person with a library sees the books as covers or rows, narrows them down with filters, sorts them and pages
  through them. The state is in the address, so a reload or a link keeps it.

  Scenario: The library shows every book, ordered by title
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the page shows the text "3 books"
    And the list "Books" has 3 items
    And the first item of the list "Books" is "Event Sourcing in Practice"

  Scenario: The root shows the library too
    Given the app has no token
    And a library of three sample books
    When I open "/"
    Then the page shows the text "3 books"

  Scenario: A book with a cover shows it, a book without one shows a spine
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the book "Event Sourcing in Practice" shows its cover
    And the book "Kubernetes Patterns" shows a spine instead of a cover
    And the book "Kubernetes Patterns" shows its author "Bilgin Ibryam"

  Scenario Outline: A book on the shelf shows its year of publication
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the book "<title>" shows its year "<year>"

    Examples:
      | title                       | year |
      | Kubernetes Patterns         | 2019 |
      | Event Sourcing in Practice  | 2021 |
      | Verteilte Systeme verstehen | 2015 |

  Scenario: A facet narrows the shelf and shows as a filter that can be removed
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Format: pdf" button
    Then the page shows the text "1 book"
    And the list "Books" has 1 items
    And the first item of the list "Books" is "Event Sourcing in Practice"
    And the "Format: pdf" button is pressed
    And the "Remove filter Format: pdf" button is shown
    And the browser address contains "q=format%3Apdf"
    When I click the "Remove filter Format: pdf" button
    Then the page shows the text "3 books"
    And the "Format: pdf" button is not pressed

  Scenario: Several filters work together
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Language: en" button
    And I click the "Format: epub" button
    Then the list "Books" has 1 items
    And the first item of the list "Books" is "Kubernetes Patterns"

  Scenario Outline: Every facet filters
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "<facet>" button
    Then the list "Books" has <count> items
    And the first item of the list "Books" is "<first>"

    Examples:
      | facet                           | count | first                       |
      | Tags: architektur/ddd           | 2     | Event Sourcing in Practice  |
      | Authors: Lukas Weiß             | 1     | Verteilte Systeme verstehen |
      | Language: de                    | 1     | Verteilte Systeme verstehen |
      | Year: 2019                      | 1     | Kubernetes Patterns         |
      | Format: epub                    | 2     | Kubernetes Patterns         |
      | Reading status: read            | 1     | Kubernetes Patterns         |
      | Publisher: Manning Publications | 2     | Event Sourcing in Practice  |
      | Publisher: O'Reilly Media       | 1     | Kubernetes Patterns         |

  Scenario Outline: The books can be sorted, and the order turned around
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I choose "<field>" in the "Sort by" list
    Then the first item of the list "Books" is "<first>"
    When I click the "Sort order: ascending" button
    Then the first item of the list "Books" is "<last>"

    Examples:
      | field  | first                       | last                        |
      | Title  | Event Sourcing in Practice  | Verteilte Systeme verstehen |
      | Year   | Verteilte Systeme verstehen | Event Sourcing in Practice  |
      | Author | Event Sourcing in Practice  | Verteilte Systeme verstehen |

  Scenario: The list view shows the details in a row
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "List" button
    Then the "List" button is pressed
    And the row "Kubernetes Patterns" of the list "Books" shows "2019"
    And the row "Kubernetes Patterns" of the list "Books" shows "Bilgin Ibryam"
    And the row "Kubernetes Patterns" of the list "Books" shows "epub"

  Scenario: The view that was chosen is handed to the browser to keep
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "List" button
    Then the browser is told to store "shelf.view" as "list"

  Scenario: The view that the browser kept is used when the address names none
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When the browser reports the stored view "list"
    Then the "List" button is pressed

  Scenario: The shelf is paged
    Given the app has no token
    And a library of three sample books
    When I open "/library?limit=2"
    Then the page shows the text "1–2 of 3"
    And the list "Books" has 2 items
    When I click the "Next page" button
    Then the page shows the text "3–3 of 3"
    And the list "Books" has 1 items
    And the first item of the list "Books" is "Verteilte Systeme verstehen"
    When I click the "Previous page" button
    Then the page shows the text "1–2 of 3"

  Scenario: The filters are in the address, so a reload and a link keep them
    Given the app has no token
    And a library of three sample books
    When I open "/library?q=lang%3Ade"
    Then the list "Books" has 1 items
    And the "Remove filter Language: de" button is shown

  Scenario: Nothing matches
    Given the app has no token
    And a library of three sample books
    And I opened "/library?q=lang%3Afr"
    Then the page shows the text "No books match these filters"
    When I click the "Clear filters" button
    Then the list "Books" has 3 items

  Scenario: Opening a book
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the link "Kubernetes Patterns" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: A query that shelf refuses is explained
    Given the app has no token
    And a library of three sample books
    When I open "/library?q=year%3Aabc"
    Then an alert says "year"

  Scenario: A library without books says how to add some
    Given the app has no token
    And an empty library
    When I open "/library"
    Then the page shows the text "Your library is empty"

  Scenario: When shelf is not reachable the page says so
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I open "/library"
    Then an alert says "not reachable"

  Scenario: The shelf starts with the page size of the config and shows the number of pages
    Given the app has no token
    And a library of 200 filler books
    And the config sets the page size 40
    When I open "/library"
    Then the page shows the text "1–40 of 200"
    And the page shows the text "Page 1 of 5"
    And the list "Books" has 40 items
    And the "Works per page" field has the value "40"

  Scenario: The sizes on offer come from the config
    Given the app has no token
    And a library of 200 filler books
    And the config sets the page sizes 10, 50 with the page size 50
    When I open "/library"
    Then the "Works per page" list offers "10, 50"

  Scenario: A page size in the address wins over the config and is offered too
    Given the app has no token
    And a library of 200 filler books
    And the config sets the page size 40
    When I open "/library?limit=30"
    Then the page shows the text "1–30 of 200"
    And the "Works per page" list offers "20, 30, 40, 60, 80, 100"

  Scenario: The page size can be chosen in the page
    Given the app has no token
    And a library of 200 filler books
    And I opened "/library"
    When I choose "60" in the "Works per page" list
    Then the page shows the text "1–60 of 200"
    And the browser address contains "limit=60"
    And the browser is told to store "shelf.pageSize" as "60"

  Scenario: A page size that the browser kept is used when the address names none
    Given the app has no token
    And a library of 200 filler books
    And I opened "/library"
    When the browser reports the stored page size "80"
    Then the page shows the text "1–80 of 200"

  Scenario: A page size beyond what shelf accepts is cut to 100
    Given the app has no token
    And a library of 200 filler books
    When I open "/library?limit=500"
    Then the page shows the text "1–100 of 200"

  Scenario: Jumping to a page
    Given the app has no token
    And a library of 200 filler books
    And I opened "/library"
    When I click the "Page 2" button
    Then the page shows the text "21–40 of 200"
    And the "Page 2" button is current
    When I click the "Page 10" button
    Then the page shows the text "181–200 of 200"

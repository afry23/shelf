@F-APP-26 @F-STA-3 @M29
Feature: The dashboard
  The library drawn as charts. Every bar narrows the whole dashboard to its works, and the works of the selection are
  listed below, so that a number always leads to the books behind it. The reading of the person is shown while nothing
  is filtered.

  Scenario: The whole library
    Given the app has no token
    And shelf has the numbers of a small library
    When I open "/stats"
    Then the heading "Dashboard" is shown
    And the page shows the text "12 works, 15 files, 1.0 MB"
    And the page shows the text "4 authors, 3 tags"
    And the chart "Formats" has the bar "PDF: 3 works"
    And the chart "Formats" has the bar "EPUB: 10 works"
    And the chart "Years" has the bar "2010s: 5 works"
    And the chart "Years" has the bar "1990s: 1 work"
    And the chart "Authors by number of works" has the bar "Authors with 1 work: 2 authors"
    And the chart "Authors by number of works" has the bar "Authors with 3–5 works: 1 author"
    And the chart "Authors with the most works" has the bar "John Smith: 6 works"
    And the chart "Tags" has the bar "cloud: 4 works"
    And the chart "Languages" has the bar "de: 2 works"
    And the chart "Publishers" has the bar "Manning: 7 works"
    And the chart "Reading status" has the bar "Unread: 9 works"
    And the chart "Types" has the bar "Paper: 1 work"
    And the page does not show the text "Works of the selection"
    And the page shows the text "Nothing read yet."

  Scenario Outline: A bar narrows the dashboard to its works and lists them
    Given the app has no token
    And shelf has the numbers of a small library
    And I opened "/stats"
    When I follow "<bar>"
    Then the dashboard is filtered by <q>
    And the page shows the text "<chip>"
    And the list "Works of the selection" has 1 items
    And the link "<title>" goes to "/works/01J9Z3K0000000000000000001"
    And the page does not show the text "Nothing read yet."

    Examples:
      | bar                         | q                       | chip                    | title            |
      | PDF: 3 works                | format:pdf              | Format: pdf             | A PDF            |
      | John Smith: 6 works         | author-is:"John Smith"  | Author: John Smith      | By John Smith    |
      | Manning: 7 works            | publisher-is:Manning    | Publisher: Manning      | From Manning     |
      | de: 2 works                 | lang:de                 | Language: de            | Auf Deutsch      |
      | Unread: 9 works             | status:unread           | Reading status: unread  | Not yet read     |
      | Paper: 1 work               | type:paper              | Type: paper             | A Paper          |
      | Without tags: 8 works       | -has:tags               | Untagged                | No Tags          |
      | Without year: 2 works       | -has:year               | Without year            | No Year          |
      | Without author: 1 work      | -has:author             | Without author          | No Author        |
      | Without language: 3 works   | -has:language           | Without language        | No Language      |
      | Without publisher: 4 works  | -has:publisher          | Without publisher       | No Publisher     |

  Scenario: The years are zoomed from the decade to the year
    Given the app has no token
    And shelf has the numbers of a small library
    And I opened "/stats"
    When I follow "2010s: 5 works"
    Then the dashboard is filtered by year:2010..2019
    And the chart "Years" has the bar "2012: 2 works"
    And the chart "Years" has the bar "2019: 3 works"
    When I follow "2019: 3 works"
    Then the dashboard is filtered by year:2019
    And the list "Works of the selection" has 1 items
    And the link "From 2019" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: The tags are zoomed folder by folder
    Given the app has no token
    And shelf has the numbers of a small library
    And I opened "/stats"
    When I follow "cloud: 4 works"
    Then the dashboard is filtered by tag:cloud
    And the chart "Tags" has the bar "azure: 2 works"
    And the chart "Tags" has 1 bars
    When I follow "azure: 2 works"
    Then the dashboard is filtered by tag:"cloud/azure"
    And the page shows the text "No folders below cloud/azure."
    And the link "Azure Book" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: A selection without tags says so and leads down to its works
    Given the app has no token
    And shelf has the numbers of a small library
    When I open "/stats?q=format:pdf"
    Then the page shows the text "No tags in this selection."
    And the link "Show the works" goes to "#works"

  Scenario: The authors are zoomed from the number of works to one author
    Given the app has no token
    And shelf has the numbers of a small library
    And I opened "/stats"
    When I follow "Authors with 1 work: 2 authors"
    Then the browser address contains "bucket=1"
    And the chart "Authors with 1 work" has the bar "Ann Able: 1 work"
    And the chart "Authors with 1 work" has the bar "Bo Best: 1 work"
    And the chart "Authors with 1 work" has 2 bars
    When I follow "Ann Able: 1 work" in the chart "Authors with 1 work"
    Then the dashboard is filtered by author-is:"Ann Able"
    And the link "By Ann Able" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: Filters add up and are taken off again
    Given the app has no token
    And shelf has the numbers of a small library
    And I opened "/stats?q=format:pdf"
    When I follow "2010s: 2 works"
    Then the dashboard is filtered by format:pdf year:2010..2019
    When I follow "Remove filter Year: 2010..2019"
    Then the dashboard is filtered by format:pdf
    When I follow "Clear all"
    Then the page shows the text "12 works, 15 files"

  Scenario: The selection opens in the library
    Given the app has no token
    And shelf has the numbers of a small library
    When I open "/stats?q=format:pdf"
    Then the link "Open in library" goes to "/library?q=format%3Apdf"
    And the page shows the text "3 works, 3 files"

  Scenario: The list of the selection has pages
    Given the app has no token
    And shelf has the numbers of a small library
    And I opened "/stats?q=status:unread"
    When I follow "Next page"
    Then the link "On page two" goes to "/works/01J9Z3K0000000000000000002"

  Scenario: An empty library
    Given the app has no token
    And shelf has the numbers of an empty library
    When I open "/stats"
    Then the page shows the text "No works yet."
    And the page does not show the text "Formats"

  Scenario: The reading of the library
    Given the app has no token
    And shelf has the statistics of a library that was read in
    When I open "/stats"
    Then the page shows the text "1 read, 1 reading, 1 unread"
    And the list "Finished by month" has 3 items
    And the month "2026-02" has 0 books
    And the page shows the text "2 books are marked as read without a date."
    And the link "Kubernetes Patterns" goes to "/works/01J9Z3K0000000000000000001"
    And the page shows the text "2026-03-05"

  Scenario: A query that shelf refuses
    Given the app has no token
    And shelf has the numbers of an empty library
    And shelf answers "stats.overview" with the error "Invalid" and the message "has: 'pizza' is not one of links"
    When I open "/stats?q=has:pizza"
    Then an alert says "has: 'pizza'"

  Scenario: Shelf cannot be reached
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I open "/stats"
    Then an alert says "shelf is not reachable"

  Scenario: The dashboard is in the main navigation
    Given the app has no token
    And shelf has the numbers of an empty library
    When I open "/stats"
    Then the main navigation has the link "Dashboard" to "/stats"

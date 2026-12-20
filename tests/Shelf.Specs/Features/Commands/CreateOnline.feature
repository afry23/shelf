@F-GRP-11 @M32
Feature: Creating a work that has no file, only an address
  As a user who reads a book online only, for example a Manning liveBook
  I want to create a work with shelf create --url
  So that the book is in my library with its title, tags and notes, and the address opens it

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"

  Scenario: A work with a title and an address has no file
    When I run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --author 'Aditya Bhargava' --year 2016 --library library"
    Then the exit code is 0
    And standard output matches the pattern "^Created 01[0-9A-HJKMNP-TV-Z]{24} for https://livebook\.manning\.com/book/grokking-algorithms$"
    And the sidecar "library/Bhargava, Aditya/Grokking Algorithms (2016)/book.json" has the title "Grokking Algorithms" and the authors "Aditya Bhargava"
    And the work "Grokking Algorithms" has the source URL "https://livebook.manning.com/book/grokking-algorithms"
    And the work "Grokking Algorithms" has the kind "book"
    And the table "works" of the index has 1 rows
    And the table "files" of the index has 0 rows

  Scenario: Without an author the author is unknown
    When I run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    Then the exit code is 0
    And the sidecar "library/Unknown Author/Grokking Algorithms/book.json" has the title "Grokking Algorithms" and the authors "Unknown Author"

  Scenario: The work can be found by its title
    Given I have run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    When I run shelf with arguments "search algorithms --library library"
    Then the exit code is 0
    And standard output contains "Grokking Algorithms"

  Scenario: Tracking parameters and the fragment are not kept
    When I run shelf with arguments "create --url 'https://livebook.manning.com/book/grokking-algorithms?utm_source=mail#chapter-1' --title 'Grokking Algorithms' --library library"
    Then the exit code is 0
    And the work "Grokking Algorithms" has the source URL "https://livebook.manning.com/book/grokking-algorithms"

  Scenario: The same address is in the library already
    Given I have run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    When I run shelf with arguments "create --url 'https://livebook.manning.com/book/grokking-algorithms?utm_medium=x' --title 'Another Title' --library library"
    Then the exit code is 1
    And standard error starts with "error: https://livebook.manning.com/book/grokking-algorithms is already in the library"
    And the table "works" of the index has 1 rows

  Scenario: The work survives reindex
    Given I have run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    When I run shelf with arguments "reindex --library library"
    Then the exit code is 0
    And the table "works" of the index has 1 rows
    And the work "Grokking Algorithms" has the source URL "https://livebook.manning.com/book/grokking-algorithms"

  Scenario: The doctor finds nothing wrong with a work without a file
    Given I have run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    When I run shelf with arguments "doctor --library library"
    Then the exit code is 0

  Scenario: Creating can be undone
    Given I have run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    When I run shelf with arguments "undo --library library"
    Then the exit code is 0
    And the file "library/Unknown Author/Grokking Algorithms/book.json" does not exist
    And the table "works" of the index has 0 rows

  Scenario: A file can be added to the work later
    Given the sidecar "library/Bhargava, Aditya/Grokking Algorithms/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K1000000000000000001", "title": "Grokking Algorithms", "authors": ["Aditya Bhargava"], "sourceUrl": "https://livebook.manning.com/book/grokking-algorithms", "files": [] }
      """
    And a sample EPUB "incoming/ga.epub" with the title "Grokking Algorithms", the authors "Aditya Bhargava" and the text seed 4
    And I have run shelf with arguments "reindex --library library"
    When I run shelf with arguments "add 01J9Z3K1 incoming/ga.epub --library library"
    Then the exit code is 0
    And the table "works" of the index has 1 rows
    And the table "files" of the index has 1 rows
    And the work "Grokking Algorithms" has the source URL "https://livebook.manning.com/book/grokking-algorithms"

  Scenario Outline: Creating that cannot work is an error and nothing is created
    Given a sample EPUB "incoming/draft.epub" with the title "Some Book", the authors "Jane Doe" and the text seed 7
    When I run shelf with arguments "create <arguments> --library library"
    Then the exit code is 1
    And standard error starts with "error: <message>"
    And the table "works" of the index has 0 rows

    Examples:
      | arguments                                                       | message                                       |
      | --url https://example.com/book                                  | a work without a file needs a title           |
      | --url ftp://example.com/book --title Book                       | ftp://example.com/book is not a web address   |
      | --url not-an-address --title Book                               | not-an-address is not a web address           |
      | --url https://example.com/book --title Book incoming/draft.epub | give a file or --url, not both                |
      | --url https://example.com/book --title Book --kind article      | an article needs a file                       |
      | --url https://example.com/book --title Book --move              | --move needs a file                           |

  Scenario: A file or an address is needed
    When I run shelf with arguments "create --library library"
    Then the exit code is 1
    And standard error starts with "error: give a file or --url"

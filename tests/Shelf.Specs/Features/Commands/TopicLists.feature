@F-LST-1 @F-LST-2 @F-LST-3 @F-LST-4 @F-LST-5 @F-LST-6 @M27
Feature: Reading lists for topics
  As a person who learns about several subjects at once
  I want a reading list for each topic, in the order I mean to read it
  So that I have a path through a subject and see how far I am

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample PDF "library/A/Go/go.pdf" with the title "The Go Programming Language", the author "Alan Donovan" and the pages:
      | text |
      | Text 1. |
    And the sidecar "library/A/Go/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "The Go Programming Language", "authors": ["Alan Donovan"], "language": "en", "files": [{ "name": "go.pdf" }] }
      """
    And a sample PDF "library/B/Concurrency/co.pdf" with the title "Concurrency in Go", the author "Katherine Cox-Buday" and the pages:
      | text |
      | Text 2. |
    And the sidecar "library/B/Concurrency/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Concurrency in Go", "authors": ["Katherine Cox-Buday"], "language": "en", "files": [{ "name": "co.pdf" }] }
      """
    And a sample PDF "library/C/Patterns/pa.pdf" with the title "Patterns of Enterprise Architecture", the author "Martin Fowler" and the pages:
      | text |
      | Text 3. |
    And the sidecar "library/C/Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000003", "title": "Patterns of Enterprise Architecture", "authors": ["Martin Fowler"], "language": "en", "readStatus": "read", "files": [{ "name": "pa.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  # ---- create, rename, delete (F-LST-1) ----

  Scenario: A list is created and shown among the lists
    When I run shelf with arguments "readlist create 'Go Programming' --library library"
    Then the exit code is 0
    And the file "library/.shelf/lists.json" contains "Go Programming"
    When I run shelf with arguments "readlist lists --library library"
    Then standard output contains "Go Programming"
    And standard output contains "0 of 0 read"

  Scenario Outline: A name that cannot be kept is refused
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    When I run shelf with arguments "readlist create '<name>' --library library"
    Then the exit code is 1
    And standard error contains "<reason>"

    Examples:
      | name                                                          | reason        |
      | go programming                                                | already       |
      | Reading List                                                  | reserved      |
      | A name that is far too long to be the name of a reading list x | 60 characters |

  Scenario: A list is renamed and keeps its works
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "readlist rename 'go programming' 'Go' --library library"
    Then the exit code is 0
    When I run shelf with arguments "readlist show --list Go --library library"
    Then standard output contains "The Go Programming Language"

  Scenario: Deleting a list leaves the works alone
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "readlist delete 'Go Programming' --library library"
    Then the exit code is 0
    And the file "library/.shelf/lists.json" does not contain "Go Programming"
    And the file "library/A/Go/book.json" contains "The Go Programming Language"

  Scenario: A list that does not exist is reported
    When I run shelf with arguments "readlist show --list Rust --library library"
    Then the exit code is 1
    And standard error contains "no reading list 'Rust'"

  # ---- add and remove (F-LST-2) ----

  Scenario: Works stand on a list in the order they were added
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "readlist show --list 'Go Programming' --library library"
    Then the exit code is 0
    And "The Go Programming Language" stands before "Concurrency in Go" in standard output

  Scenario: Adding a work twice changes nothing
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "readlist add 01J9Z3K0000000000000000001 --list 'Go Programming' --library library"
    Then the exit code is 0
    And standard output contains "Already on"
    When I run shelf with arguments "readlist show --json --list 'Go Programming' --library library"
    Then the JSON property "works" of standard output has 2 items

  Scenario: A work can be on several lists and on the reading list
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    And I have run shelf with arguments "readlist create Architecture --library library"
    When I run shelf with arguments "readlist add 01J9Z3K0000000000000000001 --list Architecture --library library"
    And I run shelf with arguments "readlist add 01J9Z3K0000000000000000001 --library library"
    Then the exit code is 0
    When I run shelf with arguments "readlist show --list Architecture --library library"
    Then standard output contains "The Go Programming Language"

  Scenario: A work is taken off a list
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "readlist rm 01J9Z3K0000000000000000001 --list 'Go Programming' --library library"
    Then the exit code is 0
    When I run shelf with arguments "readlist show --list 'Go Programming' --library library"
    Then standard output does not contain "The Go Programming Language"
    And standard output contains "Concurrency in Go"

  Scenario: An unknown work is reported
    Given I have run shelf with arguments "readlist create Go --library library"
    When I run shelf with arguments "readlist add 01J9Z3K0000000000000000099 --list Go --library library"
    Then the exit code is 1

  # ---- order (F-LST-3) ----

  Scenario Outline: A work is moved to a position
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000003 --list 'Go Programming' --library library"
    When I run shelf with arguments "readlist move <work> <position> --list 'Go Programming' --library library"
    Then the exit code is 0
    When I run shelf with arguments "readlist show --json --list 'Go Programming' --library library"
    Then the JSON of standard output has the string "works[0].id" equal to "<first>"
    And the JSON of standard output has the string "works[2].id" equal to "<last>"

    Examples:
      | work | position | first | last |
      | 01J9Z3K0000000000000000003 | 1        | 01J9Z3K0000000000000000003  | 01J9Z3K0000000000000000002 |
      | 01J9Z3K0000000000000000001 | 3        | 01J9Z3K0000000000000000002  | 01J9Z3K0000000000000000001 |
      | 01J9Z3K0000000000000000001 | 99       | 01J9Z3K0000000000000000002  | 01J9Z3K0000000000000000001 |

  Scenario: A position below one is refused
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "readlist move 01J9Z3K0000000000000000002 0 --list 'Go Programming' --library library"
    Then the exit code is 1
    And standard error contains "position"

  # ---- progress (F-LST-4) ----

  Scenario: A work that is read stays on the list and counts as done
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "edit 01J9Z3K0000000000000000001 --status read --library library"
    And I run shelf with arguments "readlist lists --library library"
    Then standard output contains "1 of 2 read"

  Scenario: A work that is read already can be added
    Given I have run shelf with arguments "readlist create Architecture --library library"
    When I run shelf with arguments "readlist add 01J9Z3K0000000000000000003 --list Architecture --library library"
    Then the exit code is 0

  Scenario: A reindex keeps the lists
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    When I run shelf with arguments "reindex --library library"
    And I run shelf with arguments "readlist show --list 'Go Programming' --library library"
    Then standard output contains "Concurrency in Go"

  Scenario: A damaged file is reported and left alone
    Given a config file "library/.shelf/lists.json" with content:
      """
      not json
      """
    When I run shelf with arguments "readlist create Go --library library"
    Then the exit code is 1
    And standard error contains "lists.json"
    And the file "library/.shelf/lists.json" contains "not json"

  Scenario: A file of a newer version is not touched
    Given a config file "library/.shelf/lists.json" with content:
      """
      { "schema": 2, "lists": [] }
      """
    When I run shelf with arguments "readlist lists --library library"
    Then the exit code is 1
    And standard error contains "newer"

  # ---- merge (F-LST-5) ----

  Scenario: A merge puts the remaining work in the place of the merged one
    Given I have run shelf with arguments "readlist create 'Go Programming' --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --list 'Go Programming' --library library"
    And I have run shelf with arguments "readlist create Architecture --library library"
    And I have run shelf with arguments "readlist add 01J9Z3K0000000000000000003 01J9Z3K0000000000000000002 --list Architecture --library library"
    When I run shelf with arguments "merge 01J9Z3K0000000000000000002 01J9Z3K0000000000000000003 --library library"
    Then the exit code is 0
    And the file "library/.shelf/lists.json" does not contain "01J9Z3K0000000000000000003"
    When I run shelf with arguments "readlist show --json --list Architecture --library library"
    Then the JSON property "works" of standard output has 1 items

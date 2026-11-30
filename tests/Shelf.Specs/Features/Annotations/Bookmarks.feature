@F-RDR-6 @F-ANN-3 @M10
Feature: Bookmarks of a file
  As a person who reads a book over several days
  I want to set a bookmark at a place in a file
  So that I can come back to places that matter without highlighting text

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Ibryam/Kubernetes Patterns/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the chapters:
      | title                 | text                                              |
      | Foundational Patterns | The sidecar container extends the main container. |
      | Behavioral Patterns   | A batch job runs to completion.                   |
    And the sidecar "library/Ibryam/Kubernetes Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "language": "en", "year": 2019, "citeKey": "ibryam2019kubernetes", "files": [{ "name": "kp.epub" }] }
      """
    And a sample PDF "library/Alander/Event Sourcing in Practice/es.pdf" with the title "Event Sourcing in Practice", the author "Jördis Ålander" and the pages:
      | text                                            |
      | Event sourcing stores every change as an event. |
      | A projection builds a read model.               |
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "language": "en", "year": 2021, "citeKey": "alander2021event", "files": [{ "name": "es.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  # ---- over rpc ----

  Scenario Outline: A bookmark is stored in annotations.json next to book.json
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "<file>", "kind": "bookmark", "locator": "<locator>", "note": "<label>" }
      """
    Then the rpc answer is a success
    And the rpc result field "kind" is "bookmark"
    And the rpc result field "locator" is "<locator>"
    And the rpc result field "note" is "<label>"
    And the rpc result field "quote" is null
    And the rpc result field "color" is null
    And the file "library/<folder>/annotations.json" contains "<locator>"
    When I call rpc "annotations.list" with:
      """
      { "file": "<file>" }
      """
    Then the rpc result array "" has 1 entries
    And the rpc result field "[0].kind" is "bookmark"

    Examples:
      | file                               | folder                             | locator                     | label          |
      | 01J9Z3K0000000000000000001~kp.epub | Ibryam/Kubernetes Patterns         | epubcfi(/6/4!/4/2/1:0)      | Sidecar        |
      | 01J9Z3K0000000000000000002~es.pdf  | Alander/Event Sourcing in Practice | page=2                      | Read model     |

  Scenario: A bookmark does not need a label
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=1" }
      """
    Then the rpc answer is a success
    And the rpc result field "note" is null

  Scenario: A second bookmark at the same place is the first one
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2" }
      """
    And I remember the rpc result field "id" as "entry"
    When I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2" }
      """
    Then the rpc answer is a success
    When I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc result array "" has 1 entries

  Scenario: The label of a bookmark can be changed and removed
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2", "note": "Read model" }
      """
    And I remember the rpc result field "id" as "entry"
    When I call rpc "annotations.update" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "annotation": "<entry>", "patch": { "note": "Projections" } }
      """
    Then the rpc answer is a success
    And the rpc result field "note" is "Projections"
    When I call rpc "annotations.update" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "annotation": "<entry>", "patch": { "note": null } }
      """
    Then the rpc answer is a success
    And the rpc result field "note" is null
    And the rpc result field "kind" is "bookmark"

  Scenario: A bookmark can be deleted
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2" }
      """
    And I remember the rpc result field "id" as "entry"
    When I call rpc "annotations.delete" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "annotation": "<entry>" }
      """
    Then the rpc answer is a success
    When I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc result array "" has 0 entries

  Scenario Outline: A bookmark that cannot be set is refused and nothing changes
    Given the rpc server is running on the library "library"
    And I take a snapshot of the folder "library"
    When I call rpc "annotations.add" with:
      """
      <body>
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the folder "library" equals the snapshot

    Examples:
      | body                                                                  |
      | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark" }                                                |
      | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "chapter 2" }                        |
      | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2", "color": "pink" }          |
      | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2", "quote": { "exact": "x" } } |

  Scenario: The label of a bookmark is searchable
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2", "note": "zebrastripe" }
      """
    When I run shelf with arguments "search zebrastripe --library library"
    Then the search results are, in any order: "Event Sourcing in Practice"

  Scenario: Reindex brings the bookmarks back
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "bookmark", "locator": "page=2", "note": "Read model" }
      """
    When I run shelf with arguments "reindex --library library"
    And I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc result array "" has 1 entries
    And the rpc result field "[0].note" is "Read model"

  # ---- on the command line ----

  Scenario: A bookmark is set on the command line and listed with its place
    When I run shelf with arguments "notes bookmark 01J9Z3K0000000000000000002 page=2 'Read model' --library library"
    Then the exit code is 0
    And the file "library/Alander/Event Sourcing in Practice/annotations.json" contains "bookmark"
    When I run shelf with arguments "notes list 01J9Z3K0000000000000000002 --library library"
    Then standard output contains "bookmark"
    And standard output contains "page 2"
    And standard output contains "Read model"

  Scenario: A work with several files needs the file for a new bookmark
    Given a sample EPUB "library/Alander/Event Sourcing in Practice/es.epub" with the title "Event Sourcing in Practice", the authors "Jördis Ålander" and the chapters:
      | title | text              |
      | One   | Events are facts. |
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "language": "en", "year": 2021, "files": [{ "name": "es.pdf" }, { "name": "es.epub" }] }
      """
    And I have run shelf with arguments "reindex --library library"
    When I run shelf with arguments "notes bookmark 01J9Z3K0000000000000000002 page=1 --library library"
    Then the exit code is 2
    And standard error contains "--file"
    When I run shelf with arguments "notes bookmark 01J9Z3K0000000000000000002 page=1 --file es.pdf --library library"
    Then the exit code is 0

  Scenario: A bookmark with a place that does not fit the format is refused
    When I run shelf with arguments "notes bookmark 01J9Z3K0000000000000000002 epubcfi(/6/4) --library library"
    Then the exit code is 2
    And the file "library/Alander/Event Sourcing in Practice/annotations.json" does not exist

  # ---- export ----

  Scenario: The export of a work lists its bookmarks
    When I run shelf with arguments "notes bookmark 01J9Z3K0000000000000000002 page=2 'Read model' --library library"
    And I run shelf with arguments "notes export 01J9Z3K0000000000000000002 --library library"
    Then the exit code is 0
    And standard output contains "## Bookmarks"
    And standard output contains "- page 2: Read model"

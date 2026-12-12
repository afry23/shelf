@F-RPC-2 @M25
Feature: Reading the library over rpc
  As the web app
  I want the list, the details, the search and the files of the library
  So that every view of the app can be drawn from rpc

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Ibryam/Kubernetes Patterns/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the chapters:
      | title                 | text                                                                                                    |
      | Foundational Patterns | The sidecar container extends the main container. Health probes tell the platform when a pod is alive. |
    And the sidecar "library/Ibryam/Kubernetes Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "subtitle": "Reusable Elements", "authors": ["Bilgin Ibryam"], "language": "en", "publisher": "O'Reilly Media", "year": 2019, "tags": ["cloud/kubernetes", "devops"], "readStatus": "read", "files": [{ "name": "kp.epub" }] }
      """
    And a sample PDF "library/Alander/Event Sourcing in Practice/es.pdf" with the title "Event Sourcing in Practice", the author "Jördis Ålander" and the pages:
      | text                                                                                              |
      | Event sourcing stores every change as an event. Aggregates replay events to rebuild their state.  |
      | A projection builds a read model from the event stream.                                           |
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "language": "en", "publisher": "Manning Publications", "year": 2021, "tags": ["architektur/ddd", "cloud/azure"], "files": [{ "name": "es.pdf" }] }
      """
    And a sample EPUB "library/Weiss/Verteilte Systeme/vs.epub" with the title "Verteilte Systeme verstehen", the authors "Lukas Weiß" and the chapters:
      | title   | text                                                                        |
      | Konsens | Ein Konsensprotokoll sorgt dafür, dass alle Knoten denselben Zustand sehen. |
    And the sidecar "library/Weiss/Verteilte Systeme/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000003", "title": "Verteilte Systeme verstehen", "authors": ["Lukas Weiß"], "language": "de", "publisher": "Manning Publications", "year": 2015, "tags": ["architektur/verteilte-systeme", "architektur/ddd"], "files": [{ "name": "vs.epub" }] }
      """
    And I have run shelf with arguments "reindex --library library"
    And the rpc server is running on the library "library"

  Scenario: works.browse lists the works ordered by title, with facets
    When I call rpc "works.browse"
    Then the rpc answer is a success
    And the rpc result field "total" is 3
    And the rpc result field "offset" is 0
    And the rpc result field "limit" is 50
    And the rpc result array "items" has 3 entries
    And the rpc result field "items[0].title" is "Event Sourcing in Practice"
    And the rpc result field "items[2].title" is "Verteilte Systeme verstehen"
    And the rpc result array "facets.publishers" has 2 entries

  Scenario: works.browse pages, with the numbers as numbers or as text
    When I call rpc "works.browse" with:
      """
      { "offset": 1, "limit": "1" }
      """
    Then the rpc result field "total" is 3
    And the rpc result field "offset" is 1
    And the rpc result field "limit" is 1
    And the rpc result array "items" has 1 entries
    And the rpc result field "items[0].title" is "Kubernetes Patterns"

  Scenario: works.browse sorts and filters
    When I call rpc "works.browse" with:
      """
      { "q": "lang:de", "sort": "year", "order": "desc" }
      """
    Then the rpc result field "total" is 1
    And the rpc result field "items[0].id" is "01J9Z3K0000000000000000003"

  Scenario: works.get answers the details with the files and their IDs
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result field "title" is "Kubernetes Patterns"
    And the rpc result field "subtitle" is "Reusable Elements"
    And the rpc result field "publisher" is "O'Reilly Media"
    And the rpc result field "files[0].name" is "kp.epub"
    And the rpc result field "files[0].format" is "epub"
    And the rpc result array "tags" has 2 entries

  Scenario: search finds a work by a word in its text, with the place of the passage
    When I call rpc "search" with:
      """
      { "q": "sidecar" }
      """
    Then the rpc result field "total" is 1
    And the rpc result field "results[0].title" is "Kubernetes Patterns"
    And the rpc result field "mode" is "fulltext"

  Scenario: search by title only
    When I call rpc "search" with:
      """
      { "q": "Systeme", "scope": "title", "limit": 5 }
      """
    Then the rpc result field "total" is 1

  Scenario Outline: search refuses a mode or a scope that does not exist
    When I call rpc "search" with:
      """
      <params>
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the rpc error message contains "<message>"

    Examples:
      | params                              | message |
      | { "q": "x", "mode": "magic" }       | mode    |
      | { "q": "x", "scope": "everywhere" } | scope   |

  Scenario: files.resolve names the path of the file, for the app to read
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    And I remember the rpc result field "files[0].id" as "file"
    And I call rpc "files.resolve" with:
      """
      { "id": "<file>" }
      """
    Then the rpc answer is a success
    And the rpc result field "path" contains "Kubernetes Patterns/kp.epub"
    And the rpc result field "contentType" is "application/epub+zip"
    And the rpc result field "name" is "kp.epub"
    And the rpc result field "lastWriteUtc" contains "T"

  Scenario: files.resolve of a file that does not exist is NotFound
    When I call rpc "files.resolve" with:
      """
      { "id": "nothing" }
      """
    Then the rpc answer is an error of the kind "NotFound"

  Scenario: stats counts the library
    When I call rpc "stats"
    Then the rpc result field "works" is 3
    And the rpc result field "files" is 3

  Scenario: doctor reports the integrity of the library
    When I call rpc "doctor"
    Then the rpc answer is a success
    And the rpc result field "works" is 3

  Scenario: tags.list answers the tag tree
    When I call rpc "tags.list"
    Then the rpc answer is a success
    And the rpc result contains "kubernetes"
    And the rpc result field "untagged" is 0

  Scenario: The list of the reading list is empty at first
    When I call rpc "readingList.list"
    Then the rpc result field "total" is 0

  Scenario: duplicates.list and review.list are empty for a clean library
    When I call rpc "duplicates.list"
    Then the rpc result field "total" is 0
    When I call rpc "review.list"
    Then the rpc answer is a success

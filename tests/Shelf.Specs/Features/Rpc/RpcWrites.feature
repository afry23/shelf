@F-RPC-3 @M25
Feature: Changing the library over rpc
  As the web app
  I want every change to go through shelf
  So that the rules of the library, the sidecars and the undo hold for the app as well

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

  Scenario: works.patch changes a field and writes the sidecar
    When I call rpc "works.patch" with:
      """
      { "id": "01J9Z3K0000000000000000001", "patch": { "language": "fr", "rating": 4 } }
      """
    Then the rpc answer is a success
    And the rpc result field "language" is "fr"
    And the file "library/Ibryam/Kubernetes Patterns/book.json" contains "fr"

  Scenario: works.patch refuses a field that cannot be changed
    When I call rpc "works.patch" with:
      """
      { "id": "01J9Z3K0000000000000000001", "patch": { "id": "other" } }
      """
    Then the rpc answer is an error of the kind "Invalid"

  Scenario: works.setTags replaces the tags
    When I call rpc "works.setTags" with:
      """
      { "id": "01J9Z3K0000000000000000001", "tags": ["devops", "cloud/aws"] }
      """
    Then the rpc result field "added" is 1
    And the rpc result field "removed" is 1

  Scenario: works.setTags refuses a list that is not text
    When I call rpc "works.setTags" with:
      """
      { "id": "01J9Z3K0000000000000000001", "tags": [1] }
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the rpc error message contains "tags"

  Scenario: The reading list takes a work and gives it back
    When I call rpc "readingList.add" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    And I call rpc "readingList.list"
    Then the rpc result field "total" is 1
    And the rpc result field "works[0].id" is "01J9Z3K0000000000000000002"
    When I call rpc "readingList.remove" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    And I call rpc "readingList.list"
    Then the rpc result field "total" is 0

  Scenario: works.create makes a work from a file at a path, and keeps the file
    Given a sample EPUB "upload/Brokers.epub" with the title "Message Brokers", the authors "Ada Broker" and the chapters:
      | title | text                                       |
      | One   | A broker routes messages between services. |
    When I call rpc "works.create" with:
      """
      { "path": "{dir}/upload/Brokers.epub", "kind": "book" }
      """
    Then the rpc answer is a success
    And the rpc result field "file" is "Brokers.epub"
    And the rpc result field "work" contains "01"
    When I call rpc "stats"
    Then the rpc result field "works" is 4

  Scenario: works.create takes the title, the authors and the year from the request
    Given a sample EPUB "upload/Brokers.epub" with the title "Message Brokers", the authors "Ada Broker" and the chapters:
      | title | text                                       |
      | One   | A broker routes messages between services. |
    When I call rpc "works.create" with:
      """
      { "path": "{dir}/upload/Brokers.epub", "title": "Brokers Explained", "authors": ["Ada Broker"], "year": 2024 }
      """
    And I remember the rpc result field "work" as "work"
    And I call rpc "works.get" with:
      """
      { "id": "<work>" }
      """
    Then the rpc result field "title" is "Brokers Explained"
    And the rpc result field "year" is 2024

  Scenario Outline: works.create refuses a path that is not a file the app can name
    When I call rpc "works.create" with:
      """
      { "path": "<path>" }
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the rpc error message contains "path"

    Examples:
      | path                  |
      | upload/relative.epub  |
      | {dir}/upload/gone.epub |

  Scenario: works.addFile adds a file to a work
    Given a sample PDF "upload/extra.pdf" with the title "Kubernetes Patterns", the author "Bilgin Ibryam" and the pages:
      | text                          |
      | The same book as a PDF.       |
    When I call rpc "works.addFile" with:
      """
      { "id": "01J9Z3K0000000000000000001", "path": "{dir}/upload/extra.pdf" }
      """
    Then the rpc answer is a success
    And the rpc result field "file" is "extra.pdf"
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result array "files" has 2 entries

  Scenario: works.delete moves the files to the trash
    When I call rpc "works.delete" with:
      """
      { "id": "01J9Z3K0000000000000000003" }
      """
    Then the rpc result field "workRemoved" is true
    When I call rpc "stats"
    Then the rpc result field "works" is 2

  Scenario: annotations are added, listed, changed and deleted
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    And I remember the rpc result field "files[0].id" as "file"
    And I call rpc "annotations.add" with:
      """
      { "file": "<file>", "kind": "highlight", "locator": "epubcfi(/6/2[chapter1]!/4/2)", "quote": { "exact": "The sidecar container" }, "color": "yellow" }
      """
    Then the rpc answer is a success
    And the rpc result field "created" is true
    And the rpc result field "quote.exact" is "The sidecar container"
    When I remember the rpc result field "id" as "annotation"
    And I call rpc "annotations.update" with:
      """
      { "file": "<file>", "annotation": "<annotation>", "patch": { "note": "Key idea" } }
      """
    Then the rpc result field "note" is "Key idea"
    When I call rpc "annotations.list" with:
      """
      { "work": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result array "" has 1 entries
    When I call rpc "annotations.delete" with:
      """
      { "file": "<file>", "annotation": "<annotation>" }
      """
    Then the rpc answer is a success
    When I call rpc "annotations.list" with:
      """
      { "file": "<file>" }
      """
    Then the rpc result array "" has 0 entries

  Scenario: files.progress saves the place in a file
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    And I remember the rpc result field "files[0].id" as "file"
    And I call rpc "files.progress" with:
      """
      { "id": "<file>", "locator": "epubcfi(/6/4[chapter2]!)" }
      """
    Then the rpc result field "locator" is "epubcfi(/6/4[chapter2]!)"

  Scenario: savedSearches are saved, listed and removed
    When I call rpc "savedSearches.save" with:
      """
      { "name": "german", "query": "language:de" }
      """
    And I call rpc "savedSearches.list"
    Then the rpc result array "searches" has 1 entries
    When I call rpc "savedSearches.remove" with:
      """
      { "name": "german" }
      """
    And I call rpc "savedSearches.list"
    Then the rpc result array "searches" has 0 entries

  Scenario: tags.rename renames a tag in every work
    When I call rpc "tags.rename" with:
      """
      { "from": "devops", "to": "ops" }
      """
    Then the rpc result field "changed" is 1
    And the file "library/Ibryam/Kubernetes Patterns/book.json" contains "ops"

  @F-TAG-7 @M26
  Scenario: tags.delete removes a tag and the tags below it from every work
    When I call rpc "tags.delete" with:
      """
      { "tag": "cloud" }
      """
    Then the rpc result field "tag" is "cloud"
    And the rpc result field "changed" is 2
    When I call rpc "tags.list"
    Then the rpc result does not contain "cloud"

  @F-TAG-7 @M26
  Scenario Outline: tags.delete refuses a tag that it cannot delete
    When I call rpc "tags.delete" with:
      """
      { "tag": "<tag>" }
      """
    Then the rpc error message contains "<message>"

    Examples:
      | tag  | message                |
      | nope | no work has the tag    |
      | a//b | has an empty part      |

  Scenario: Undo reverts the last change of the library
    When I call rpc "works.bulkEdit" with:
      """
      { "queries": ["publisher:Manning"], "set": { "language": "en" }, "apply": true }
      """
    Then the rpc result field "changed" is 1
    When I call rpc "undo"
    Then the rpc answer is a success
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000003" }
      """
    Then the rpc result field "language" is "de"

  Scenario: works.bulkEdit changes the works with the given IDs, and undo takes it back
    When I call rpc "works.bulkEdit" with:
      """
      { "ids": ["01J9Z3K0000000000000000001", "01J9Z3K0000000000000000003"], "set": { "language": "fr" }, "apply": true }
      """
    Then the rpc result field "applied" is true
    And the rpc result field "matched" is 2
    And the rpc result field "changed" is 2
    And the file "library/Ibryam/Kubernetes Patterns/book.json" contains "fr"
    When I call rpc "undo"
    And I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000003" }
      """
    Then the rpc result field "language" is "de"

  Scenario: works.bulkEdit without apply only shows the change
    When I call rpc "works.bulkEdit" with:
      """
      { "ids": ["01J9Z3K0000000000000000001"], "addTags": ["topic/new"] }
      """
    Then the rpc result field "applied" is false
    And the rpc result field "changed" is 1
    And the rpc result field "works[0].changes[0].field" is "tags"

  Scenario Outline: works.bulkEdit refuses what the CLI refuses
    When I call rpc "works.bulkEdit" with:
      """
      <params>
      """
    Then the rpc answer is an error of the kind "<kind>"

    Examples:
      | params                                                                     | kind     |
      | { "set": { "language": "en" } }                                            | Invalid  |
      | { "ids": [], "set": { "language": "en" } }                                 | Invalid  |
      | { "ids": ["x"], "set": { "language": "en" } }                              | Invalid  |
      | { "ids": ["01J9Z3K0000000000000000001"], "set": { "title": "Same" } }      | Invalid  |
      | { "ids": ["01J9Z3K0000000000000009999"], "set": { "language": "en" } }     | Invalid  |

  Scenario: One write at a time, in the order of the requests
    When I call rpc "works.patch" with:
      """
      { "id": "01J9Z3K0000000000000000001", "patch": { "year": 2001 } }
      """
    And I call rpc "works.patch" with:
      """
      { "id": "01J9Z3K0000000000000000001", "patch": { "year": 2002 } }
      """
    And I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result field "year" is 2002

  @F-DUP-8
  Scenario: trash.list shows a deletion and trash.restore takes it back
    When I call rpc "works.delete" with:
      """
      { "id": "01J9Z3K0000000000000000003" }
      """
    And I call rpc "trash.list"
    Then the rpc result array "runs" has 1 entries
    And the rpc result field "runs[0].label" is "delete"
    And the rpc result field "runs[0].restorable" is true
    When I remember the rpc result field "runs[0].id" as "run"
    And I call rpc "trash.restore" with:
      """
      { "id": "<run>" }
      """
    Then the rpc answer is a success
    When I call rpc "stats"
    Then the rpc result field "works" is 3
    When I call rpc "trash.list"
    Then the rpc result array "runs" has 0 entries

  @F-DUP-8
  Scenario: trash.restore of an unknown entry is a conflict
    When I call rpc "trash.restore" with:
      """
      { "id": "20200101T000000.000Z" }
      """
    Then the rpc answer is an error of the kind "NotFound"

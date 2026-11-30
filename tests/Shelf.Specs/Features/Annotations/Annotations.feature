@F-ANN-1 @F-ANN-2 @F-ANN-3 @M6
Feature: Highlights and Markdown notes of a file over rpc
  As the reader of the web app
  I want to keep highlights and notes for a file
  So that I find what I marked and wrote when I come back to the book

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Ibryam/Kubernetes Patterns/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the chapters:
      | title                 | text                                              |
      | Foundational Patterns | The sidecar container extends the main container. |
      | Behavioral Patterns   | A batch job runs to completion.                   |
    And the sidecar "library/Ibryam/Kubernetes Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "language": "en", "year": 2019, "files": [{ "name": "kp.epub" }] }
      """
    And a sample PDF "library/Alander/Event Sourcing in Practice/es.pdf" with the title "Event Sourcing in Practice", the author "Jördis Ålander" and the pages:
      | text                                            |
      | Event sourcing stores every change as an event. |
      | A projection builds a read model.               |
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "language": "en", "year": 2021, "files": [{ "name": "es.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  # ---- F-ANN-1 / F-ANN-2: creating ----

  Scenario: A file has no annotations until a reader creates one
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc answer is a success
    And the rpc result array "" has 0 entries

  Scenario Outline: A highlight is stored in annotations.json next to book.json
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "<file>", "kind": "highlight", "locator": "<locator>", "quote": { "exact": "<quote>", "prefix": "before ", "suffix": " after" }, "color": "<color>" }
      """
    Then the rpc answer is a success
    And the rpc result field "kind" is "highlight"
    And the rpc result field "locator" is "<locator>"
    And the rpc result field "quote.exact" is "<quote>"
    And the rpc result field "color" is "<color>"
    And the rpc result field "note" is null
    And the rpc result field "id" is not empty
    And the rpc result field "createdAt" is not empty
    And the file "library/<folder>/annotations.json" contains "<quote>"
    And the file "library/<folder>/book.json" does not contain "<quote>"
    When I call rpc "annotations.list" with:
      """
      { "file": "<file>" }
      """
    Then the rpc result array "" has 1 entries
    And the rpc result field "[0].quote.exact" is "<quote>"

    Examples:
      | file                               | folder                             | locator                      | quote                         | color  |
      | 01J9Z3K0000000000000000001~kp.epub | Ibryam/Kubernetes Patterns         | epubcfi(/6/2!/4/2/1:0,/1:7)  | The sidecar container extends | yellow |
      | 01J9Z3K0000000000000000002~es.pdf  | Alander/Event Sourcing in Practice | page=1                       | stores every change           | green  |

  Scenario: A highlight in a PDF keeps the rectangles that were marked on the page
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "stores every change" }, "rects": [[0.1, 0.2, 0.5, 0.02], [0.1, 0.22, 0.3, 0.02]] }
      """
    Then the rpc answer is a success
    And the rpc result array "rects" has 2 entries
    And the rpc result field "rects[0][2]" is the number 0.5
    And the file "library/Alander/Event Sourcing in Practice/annotations.json" contains "0.22"
    When I run shelf with arguments "reindex --library library"
    And I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc result array "[0].rects" has 2 entries

  Scenario: A highlight without rectangles has none
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "stores every change" } }
      """
    Then the rpc result field "rects" is null

  Scenario: A highlight without a color is yellow
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=2", "quote": { "exact": "A projection builds a read model." } }
      """
    Then the rpc answer is a success
    And the rpc result field "color" is "yellow"

  Scenario: A highlight can carry a note in Markdown
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "every change" }, "note": "# Key idea\n\n* an **event** is a fact" }
      """
    Then the rpc answer is a success
    And the rpc result field "note" contains "**event**"
    And the file "library/Alander/Event Sourcing in Practice/annotations.json" contains "Key idea"

  Scenario: A note without a place in the text belongs to the file
    Given the rpc server is running on the library "library"
    When I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000001~kp.epub", "kind": "note", "note": "Read again before the **workshop**." }
      """
    Then the rpc answer is a success
    And the rpc result field "kind" is "note"
    And the rpc result field "locator" is null
    And the rpc result field "quote" is null
    And the rpc result field "color" is null

  Scenario: The annotations of a work list the annotations of all its files
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000001~kp.epub", "kind": "note", "note": "first" }
      """
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "note", "note": "other work" }
      """
    When I call rpc "annotations.list" with:
      """
      { "work": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result array "" has 1 entries
    And the rpc result field "[0].file" is "01J9Z3K0000000000000000001~kp.epub"
    And the rpc result field "[0].note" is "first"

  # ---- editing and deleting ----

  Scenario: The note and the color of a highlight can be changed
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "every change" } }
      """
    And I remember the rpc result field "id" as "entry"
    When I call rpc "annotations.update" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "annotation": "<entry>", "patch": { "note": "An *event* is a fact.", "color": "pink" } }
      """
    Then the rpc answer is a success
    And the rpc result field "note" is "An *event* is a fact."
    And the rpc result field "color" is "pink"
    And the rpc result field "quote.exact" is "every change"
    When I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc result field "[0].color" is "pink"

  Scenario: A null note removes the note
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "every change" }, "note": "temporary" }
      """
    And I remember the rpc result field "id" as "entry"
    When I call rpc "annotations.update" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "annotation": "<entry>", "patch": { "note": null } }
      """
    Then the rpc answer is a success
    And the rpc result field "note" is null

  Scenario: A deleted annotation is gone from the file
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "note", "note": "delete me" }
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
    And the file "library/Alander/Event Sourcing in Practice/annotations.json" does not exist

  # ---- refused input ----

  Scenario Outline: Input that is not an annotation of this kind of file is refused and changes nothing
    Given the rpc server is running on the library "library"
    And I take a snapshot of the folder "library"
    When I call rpc "annotations.add" with:
      """
      <body>
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the rpc error message contains "<reason>"
    And the folder "library" equals the snapshot

    Examples:
      | file                               | body                                                                                         | reason  |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf" }                                                                                           | kind    |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "sticker" }                                                                        | kind    |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "quote": { "exact": "x" } }                                           | locator |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=0", "quote": { "exact": "x" } }                      | page    |
      | 01J9Z3K0000000000000000001~kp.epub | { "file": "01J9Z3K0000000000000000001~kp.epub", "kind": "highlight", "locator": "page=2", "quote": { "exact": "x" } }                      | epubcfi |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1" }                                                 | quote   |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "" } }                       | quote   |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "x" }, "color": "purple" }    | color   |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "x" }, "note": 3 }           | note    |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "x" }, "rects": [[0.1, 0.2, 0.5]] }          | rects   |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "x" }, "rects": [[0.1, 0.2, 1.5, 0.1]] }     | rects   |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "x" }, "rects": "all" }                      | rects   |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "note", "note": "x", "rects": [[0.1, 0.2, 0.5, 0.1]] }                                              | rects   |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "note" }                                                                           | note    |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "note", "note": "  " }                                                             | note    |
      | 01J9Z3K0000000000000000002~es.pdf  | { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "note", "note": "x", "locator": "page=1" }                                         | locator |

  Scenario Outline: A file or annotation that is not in the library has no annotations
    Given the rpc server is running on the library "library"
    When I call rpc "<method>" with:
      """
      <params>
      """
    Then the rpc answer is an error of the kind "NotFound"

    Examples:
      | method             | params                                                                                                          |
      | annotations.add    | { "file": "01J9Z3K0000000000000000002~gone.pdf", "kind": "note", "note": "x" }                                  |
      | annotations.list   | { "file": "01J9Z3K0000000000000000009~es.pdf" }                                                                 |
      | annotations.list   | { "work": "01J9Z3K0000000000000000009" }                                                                        |
      | annotations.update | { "file": "01J9Z3K0000000000000000002~es.pdf", "annotation": "01J9Z3K00000000000000000AA", "patch": { "note": "x" } } |
      | annotations.delete | { "file": "01J9Z3K0000000000000000002~es.pdf", "annotation": "01J9Z3K00000000000000000AA" }                      |

  # ---- F-ANN-3: the file is the source of truth ----

  Scenario: The annotations survive a reindex and are mirrored in the index
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "highlight", "locator": "page=1", "quote": { "exact": "every change" }, "note": "a fact" }
      """
    When I run shelf with arguments "reindex --library library"
    Then the table "annotations" of the index has 1 rows
    And the table "annotations_fts" of the index has 1 rows
    When I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc result field "[0].note" is "a fact"

  Scenario: An annotations.json that was written by hand is read by reindex
    Given the sidecar "library/Alander/Event Sourcing in Practice/annotations.json" is replaced by:
      """
      { "schema": 1, "annotations": [{ "id": "01J9Z3K00000000000000000A1", "file": "es.pdf", "kind": "note", "note": "written by hand", "createdAt": "2026-10-25T10:00:00Z", "updatedAt": "2026-10-25T10:00:00Z" }] }
      """
    When I run shelf with arguments "reindex --library library"
    Then the table "annotations" of the index has 1 rows
    When the rpc server is running on the library "library"
    And I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc result field "[0].note" is "written by hand"

  Scenario: The annotations follow their file when the library is organized
    Given the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000002~es.pdf", "kind": "note", "note": "moves along" }
      """
    When I run shelf with arguments "organize --apply --pattern '{author}/{title}.{ext}' --library library"
    Then the exit code is 0
    When I call rpc "annotations.list" with:
      """
      { "file": "01J9Z3K0000000000000000002~Event Sourcing in Practice.pdf" }
      """
    Then the rpc result field "[0].note" is "moves along"
    And the rpc result field "[0].file" is "01J9Z3K0000000000000000002~Event Sourcing in Practice.pdf"
    When I run shelf with arguments "reindex --library library"
    Then the table "annotations" of the index has 1 rows

  Scenario: The annotations of a file go with it when it is split off its work
    Given a sample PDF "library/Ibryam/Kubernetes Patterns/kp.pdf" with the title "Kubernetes Patterns", the author "Bilgin Ibryam" and the pages:
      | text                 |
      | The sidecar pattern. |
    And the sidecar "library/Ibryam/Kubernetes Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "language": "en", "year": 2019, "files": [{ "name": "kp.pdf" }, { "name": "kp.epub" }] }
      """
    And I have run shelf with arguments "reindex --library library"
    And the rpc server is running on the library "library"
    And I call rpc "annotations.add" with:
      """
      { "file": "01J9Z3K0000000000000000001~kp.epub", "kind": "note", "note": "about the epub" }
      """
    When I call rpc "files.split" with:
      """
      { "id": "01J9Z3K0000000000000000001~kp.epub" }
      """
    Then the rpc answer is a success
    When I call rpc "annotations.list" with:
      """
      { "work": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result array "" has 0 entries
    When I run shelf with arguments "reindex --library library"
    Then the table "annotations" of the index has 1 rows

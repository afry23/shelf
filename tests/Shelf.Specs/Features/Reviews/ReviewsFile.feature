@F-REV-1 @F-NOTEF-1 @M31
Feature: A Markdown file as a notes file
  As a person who writes reviews
  I want to attach a Markdown file to a work as a notes file
  So that the review stays with the book

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample PDF "library/Alander/Event Sourcing in Practice/es.pdf" with the title "Event Sourcing in Practice", the author "Jördis Ålander" and the pages:
      | text                                            |
      | Event sourcing stores every change as an event. |
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "language": "en", "year": 2021, "files": [{ "name": "es.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario: A Markdown file is attached with the role notes
    Given the file "incoming/review.md" has the content "A clear book about events."
    When I run shelf with arguments "add 01J9Z3K --notes incoming/review.md --library library"
    Then the exit code is 0
    And the file "library/Alander/Event Sourcing in Practice/review.md" exists
    And the file "review.md" in the index has the role "notes"
    And the table "works" of the index has 1 rows

  Scenario Outline: Only some files are notes files
    Given the file "incoming/<name>" has the content "data"
    When I run shelf with arguments "add 01J9Z3K --notes incoming/<name> --library library"
    Then the exit code is <code>

    Examples:
      | name       | code |
      | review.md  | 0    |
      | notes.txt  | 0    |
      | notes.docx | 1    |
      | notes.epub | 1    |

  Scenario: The same content twice is refused
    Given the file "incoming/review.md" has the content "A clear book about events."
    And I have run shelf with arguments "add 01J9Z3K --notes incoming/review.md --library library"
    And the file "incoming/copy.md" has the content "A clear book about events."
    When I run shelf with arguments "add 01J9Z3K --notes incoming/copy.md --library library"
    Then the exit code is 1
    And standard error contains "already"

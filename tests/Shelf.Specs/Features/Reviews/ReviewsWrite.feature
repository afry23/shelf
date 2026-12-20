@F-REV-2 @F-REV-3 @M31
Feature: Writing a review from the command line
  As a person who reviews a book
  I want to set and read the review of a work
  So that I can keep it as a Markdown file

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

  Scenario: A work without a review prints nothing
    When I run shelf with arguments "notes review 01J9Z3K --library library"
    Then the exit code is 0
    And standard output is empty

  Scenario: A review is created from a file
    Given the file "incoming/mine.md" has the content "A clear book about events."
    When I run shelf with arguments "notes review 01J9Z3K --set incoming/mine.md --library library"
    Then the exit code is 0
    And the file "library/Alander/Event Sourcing in Practice/review.md" contains "A clear book about events."
    And the file "review.md" in the index has the role "notes"

  Scenario: The review is printed
    Given the file "incoming/mine.md" has the content "A clear book about events."
    And I have run shelf with arguments "notes review 01J9Z3K --set incoming/mine.md --library library"
    When I run shelf with arguments "notes review 01J9Z3K --library library"
    Then the exit code is 0
    And standard output contains "A clear book about events."

  Scenario: A second review replaces the first and undo brings it back
    Given the file "incoming/one.md" has the content "First opinion."
    And I have run shelf with arguments "notes review 01J9Z3K --set incoming/one.md --library library"
    And the file "incoming/two.md" has the content "Second opinion."
    And I have run shelf with arguments "notes review 01J9Z3K --set incoming/two.md --library library"
    Then the file "library/Alander/Event Sourcing in Practice/review.md" contains "Second opinion."
    When I run shelf with arguments "undo --library library"
    Then the exit code is 0
    And the file "library/Alander/Event Sourcing in Practice/review.md" contains "First opinion."

  Scenario: An empty review removes it
    Given the file "incoming/one.md" has the content "First opinion."
    And I have run shelf with arguments "notes review 01J9Z3K --set incoming/one.md --library library"
    And the file "incoming/empty.md" has the content ""
    When I run shelf with arguments "notes review 01J9Z3K --set incoming/empty.md --library library"
    Then the exit code is 0
    And the file "library/Alander/Event Sourcing in Practice/review.md" does not exist

  Scenario: An unknown work exits with 1
    When I run shelf with arguments "notes review 01ZZZZZ --library library"
    Then the exit code is 1

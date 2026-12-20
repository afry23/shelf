@F-REV-1 @F-REV-4 @M31
Feature: Search finds the text of a review
  As a person who wrote a review
  I want the full text search to find its words
  So that I find the book by what I wrote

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
    And the file "incoming/mine.md" has the content:
      """
      ---
      rating: 5
      ---
      The saga chapter is the best part.
      """
    And I have run shelf with arguments "notes review 01J9Z3K --set incoming/mine.md --library library"

  Scenario: A word of the review finds the work
    When I run shelf with arguments "search saga --library library"
    Then the exit code is 0
    And the search results are, in any order: "Event Sourcing in Practice"
    And standard output contains "notes file"

  Scenario: The front matter is not searched
    When I run shelf with arguments "search rating --library library"
    Then the search results are, in any order: ""

  Scenario: The role comes back after the index is rebuilt
    When I run shelf with arguments "reindex --library library"
    Then the file "review.md" in the index has the role "notes"

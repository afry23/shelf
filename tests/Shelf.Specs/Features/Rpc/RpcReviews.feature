@F-REV-2 @F-REV-3 @M31
Feature: Reviews over rpc
  As the work page of the web app
  I want to read and save the review of a work
  So that the person writes it in the browser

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
    And the rpc server is running on the library "library"

  Scenario: A work without a review answers an empty text
    When I call rpc "reviews.get" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    Then the rpc answer is a success
    And the rpc result field "content" is ""

  Scenario: A saved review is read back
    Given I call rpc "reviews.save" with:
      """
      { "id": "01J9Z3K0000000000000000002", "content": "A clear book about events." }
      """
    When I call rpc "reviews.get" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    Then the rpc answer is a success
    And the rpc result field "content" is "A clear book about events."
    And the file "library/Alander/Event Sourcing in Practice/review.md" exists

  Scenario: An empty text removes the review
    Given I call rpc "reviews.save" with:
      """
      { "id": "01J9Z3K0000000000000000002", "content": "Text." }
      """
    When I call rpc "reviews.save" with:
      """
      { "id": "01J9Z3K0000000000000000002", "content": "" }
      """
    Then the rpc answer is a success
    And the file "library/Alander/Event Sourcing in Practice/review.md" does not exist

  Scenario: An unknown work is an error
    When I call rpc "reviews.get" with:
      """
      { "id": "01ZZZZZZZZZZZZZZZZZZZZZZZZ" }
      """
    Then the rpc answer is an error of the kind "NotFound"

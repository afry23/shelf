@F-LST-8 @M27
Feature: Reading lists for topics through MCP
  As an AI assistant
  I want to see the topic lists, to fill them and to order them
  So that I can help a person to plan what to read on a subject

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
    And the MCP server is running on the library "library"

  Scenario: A list is created and the lists show it
    Given I call the tool "create_reading_list" with the arguments:
      """
      { "name": "Go Programming" }
      """
    When I call the tool "get_reading_lists" with the arguments:
      """
      {}
      """
    Then the tool call succeeds
    And the result has the array "lists" with 1 items
    And the result has the string "lists[0].name" equal to "Go Programming"

  Scenario: Works are added to a topic list and shown in order
    Given I call the tool "create_reading_list" with the arguments:
      """
      { "name": "Go" }
      """
    And I call the tool "add_to_reading_list" with the arguments:
      """
      { "id": "01J9Z3K0000000000000000002", "list": "Go" }
      """
    And I call the tool "add_to_reading_list" with the arguments:
      """
      { "id": "01J9Z3K0000000000000000001", "list": "go" }
      """
    When I call the tool "get_reading_list" with the arguments:
      """
      { "list": "Go" }
      """
    Then the tool call succeeds
    And the result has the number "total" equal to 2
    And the result has the string "works[0].id" equal to "01J9Z3K0000000000000000002"
    And the file "library/A/Go/book.json" does not contain "readingList"

  Scenario: A work is moved
    Given I call the tool "create_reading_list" with the arguments:
      """
      { "name": "Go" }
      """
    And I call the tool "add_to_reading_list" with the arguments:
      """
      { "id": "01J9Z3K0000000000000000001", "list": "Go" }
      """
    And I call the tool "add_to_reading_list" with the arguments:
      """
      { "id": "01J9Z3K0000000000000000002", "list": "Go" }
      """
    When I call the tool "reorder_reading_list" with the arguments:
      """
      { "list": "Go", "id": "01J9Z3K0000000000000000002", "position": 1 }
      """
    Then the tool call succeeds
    And the result has the string "works[0].id" equal to "01J9Z3K0000000000000000002"

  Scenario: A work is taken off a topic list
    Given I call the tool "create_reading_list" with the arguments:
      """
      { "name": "Go" }
      """
    And I call the tool "add_to_reading_list" with the arguments:
      """
      { "id": "01J9Z3K0000000000000000001", "list": "Go" }
      """
    When I call the tool "remove_from_reading_list" with the arguments:
      """
      { "id": "01J9Z3K0000000000000000001", "list": "Go" }
      """
    Then the result has the boolean "onReadingList" equal to false
    And the result has the boolean "changed" equal to true

  Scenario: An unknown list is reported
    When I call the tool "get_reading_list" with the arguments:
      """
      { "list": "Rust" }
      """
    Then the tool call fails with the message containing "no reading list"

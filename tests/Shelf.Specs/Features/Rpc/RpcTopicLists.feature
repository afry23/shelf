@F-LST-7 @M27
Feature: Reading lists for topics over rpc
  As the web app
  I want to read and change the topic lists
  So that a person manages them in the browser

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
    And the rpc server is running on the library "library"

  Scenario: There are no lists at first
    When I call rpc "lists.list"
    Then the rpc result field "total" is 0

  Scenario: A list is created, filled, ordered and read
    Given I call rpc "lists.create" with:
      """
      { "name": "Go" }
      """
    And I remember the rpc result field "id" as "list"
    When I call rpc "lists.add" with:
      """
      { "list": "<list>", "ids": ["01J9Z3K0000000000000000001", "01J9Z3K0000000000000000003"] }
      """
    Then the rpc result field "changed" is 2
    And the rpc result field "total" is 2
    And the rpc result field "read" is 1
    When I call rpc "lists.move" with:
      """
      { "list": "<list>", "id": "01J9Z3K0000000000000000003", "position": 1 }
      """
    Then the rpc result field "works[0].id" is "01J9Z3K0000000000000000003"
    When I call rpc "lists.get" with:
      """
      { "list": "<list>" }
      """
    Then the rpc result field "name" is "Go"
    And the rpc result array "works" has 2 entries
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result array "lists" has 1 entries
    And the rpc result field "lists[0].name" is "Go"
    When I call rpc "lists.remove" with:
      """
      { "list": "<list>", "ids": ["01J9Z3K0000000000000000001"] }
      """
    Then the rpc result field "total" is 1

  Scenario: A list is renamed and deleted
    Given I call rpc "lists.create" with:
      """
      { "name": "Go" }
      """
    And I remember the rpc result field "id" as "list"
    When I call rpc "lists.rename" with:
      """
      { "list": "<list>", "name": "Golang" }
      """
    Then the rpc result field "name" is "Golang"
    When I call rpc "lists.delete" with:
      """
      { "list": "<list>" }
      """
    When I call rpc "lists.list"
    Then the rpc result field "total" is 0

  Scenario Outline: A request that cannot be done is an error
    Given I call rpc "lists.create" with:
      """
      { "name": "Go" }
      """
    When I call rpc "<method>" with:
      """
      <params>
      """
    Then the rpc answer is an error of the kind "<kind>"

    Examples:
      | method       | params                                | kind     |
      | lists.create | { "name": "go" }                      | Conflict |
      | lists.create | { "name": "  " }                      | Invalid  |
      | lists.get    | { "list": "Rust" }                    | NotFound |
      | lists.add    | { "list": "Go", "ids": ["01J9Z3K0000000000000000099"] } | NotFound |
      | lists.add    | { "list": "Go" }                      | Invalid  |

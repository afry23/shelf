@F-GRP-11 @M32
Feature: rpc works.create for a work that has no file
  The web app makes a work of an address when a person has no file, for example a book that is only online.

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And the rpc server is running on the library "library"

  Scenario: works.create makes a work of an address and a title
    When I call rpc "works.create" with:
      """
      { "url": "https://livebook.manning.com/book/grokking-algorithms", "title": "Grokking Algorithms", "authors": ["Aditya Bhargava"], "year": 2016 }
      """
    Then the rpc answer is a success
    And the rpc result field "work" contains "01"
    And the rpc result field "url" is "https://livebook.manning.com/book/grokking-algorithms"
    When I remember the rpc result field "work" as "work"
    And I call rpc "works.get" with:
      """
      { "id": "<work>" }
      """
    Then the rpc result field "title" is "Grokking Algorithms"
    And the rpc result field "year" is 2016
    And the rpc result field "sourceUrl" is "https://livebook.manning.com/book/grokking-algorithms"

  Scenario: A work without a file is in the lists of the app
    Given I have run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    When I call rpc "stats"
    Then the rpc result field "works" is 1
    And the rpc result field "files" is 0

  Scenario Outline: works.create refuses what cannot make a work
    When I call rpc "works.create" with:
      """
      <request>
      """
    Then the rpc answer is an error of the kind "<kind>"
    And the rpc error message contains "<message>"

    Examples:
      | request                                                                          | kind    | message              |
      | { "url": "https://example.com/book" }                                            | Invalid | title                |
      | { "url": "ftp://example.com/book", "title": "Book" }                             | Invalid | web address          |
      | { "url": "https://example.com/book", "title": "Book", "path": "{dir}/a.epub" }   | Invalid | not both             |
      | { "url": "https://example.com/book", "title": "Book", "kind": "article" }        | Invalid | article              |
      | { }                                                                              | Invalid | path                 |

  Scenario: The same address twice is a conflict
    Given I have run shelf with arguments "create --url https://livebook.manning.com/book/grokking-algorithms --title 'Grokking Algorithms' --library library"
    When I call rpc "works.create" with:
      """
      { "url": "https://livebook.manning.com/book/grokking-algorithms", "title": "Again" }
      """
    Then the rpc answer is an error of the kind "Conflict"

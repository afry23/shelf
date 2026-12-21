@F-LNK-10 @M33
Feature: rpc web links of a work
  The web app adds, changes and removes the addresses that belong to a work.

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample PDF "library/A/Kubernetes/kp.pdf" with the title "Kubernetes Patterns", the author "Bilgin Ibryam" and the pages:
      | text |
      | One. |
    And the sidecar "library/A/Kubernetes/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "language": "en", "files": [{ "name": "kp.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"
    And the rpc server is running on the library "library"

  Scenario: works.link with url adds a web link and answers with the links of the work
    When I call rpc "works.link" with:
      """
      { "id": "01J9Z3K0000000000000000001", "url": "https://k8spatterns.io/blog/sidecar", "note": "blog article from chapter 3" }
      """
    Then the rpc answer is a success
    And the rpc result array "links" has 0 entries
    And the rpc result array "webLinks" has 1 entries
    And the rpc result field "webLinks[0].url" is "https://k8spatterns.io/blog/sidecar"
    And the rpc result field "webLinks[0].note" is "blog article from chapter 3"

  Scenario: works.links answers with the web links in the order they were added
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://www.oreilly.com/kubernetes-patterns --note publisher --library library"
    And I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --library library"
    When I call rpc "works.links" with:
      """
      { "id": "01J9Z3K0000000000000000001" }
      """
    Then the rpc result array "webLinks" has 2 entries
    And the rpc result field "webLinks[0].url" is "https://www.oreilly.com/kubernetes-patterns"
    And the rpc result field "webLinks[1].url" is "https://k8spatterns.io/"
    And the rpc result field "webLinks[1].note" is null

  Scenario Outline: works.link with url changes the note
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --note first --library library"
    When I call rpc "works.link" with:
      """
      { "id": "01J9Z3K0000000000000000001", "url": "https://k8spatterns.io/", "note": "<note>" }
      """
    Then the rpc answer is a success
    And the rpc result array "webLinks" has 1 entries
    And the rpc result field "webLinks[0].note" <result>

    Examples:
      | note        | result            |
      | the website | is "the website"  |
      |             | is null           |

  Scenario: works.unlink with url removes a web link
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --library library"
    When I call rpc "works.unlink" with:
      """
      { "id": "01J9Z3K0000000000000000001", "url": "https://k8spatterns.io/" }
      """
    Then the rpc answer is a success
    And the rpc result array "webLinks" has 0 entries
    And the file "library/A/Kubernetes/book.json" does not contain "webLinks"

  Scenario Outline: A web link that cannot be added or removed is refused
    When I call rpc "<method>" with:
      """
      <request>
      """
    Then the rpc answer is an error of the kind "<kind>"
    And the rpc error message contains "<message>"
    And the file "library/A/Kubernetes/book.json" does not contain "webLinks"

    Examples:
      | method       | request                                                                                              | kind     | message                 |
      | works.link   | { "id": "01J9Z3K0000000000000000001", "url": "javascript:alert(1)" }                                 | Invalid  | not a web address       |
      | works.link   | { "id": "01J9Z3K0000000000000000001", "url": "https://k8spatterns.io/", "other": "01J9Z3K0000000000000000001" } | Invalid  | either other or url |
      | works.link   | { "id": "01J9Z3K0000000000000000001", "url": "https://k8spatterns.io/", "otherNote": "x" }          | Invalid  | only a work has the other note |
      | works.link   | { "id": "01J9Z3K0000000000000009999", "url": "https://k8spatterns.io/" }                             | NotFound | no work                 |
      | works.unlink | { "id": "01J9Z3K0000000000000000001", "url": "https://k8spatterns.io/" }                             | NotFound | has no web link         |

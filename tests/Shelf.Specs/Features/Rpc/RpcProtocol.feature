@F-RPC-1 @M25
Feature: shelf rpc speaks JSON-RPC over standard input and output
  As the web app
  I want one long-running shelf process that answers one JSON request per line
  So that I can call the library without starting a process for every call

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

  Scenario: status names the protocol, the version and the size of the library
    When I call rpc "status"
    Then the rpc answer is a success
    And the rpc answer has the id 1
    And the rpc result field "protocol" is 1
    And the rpc result field "works" is 3
    And the rpc result field "files" is 3
    And the rpc result field "version" contains "."

  Scenario: The answer carries the id of the request, a number or a text
    When I send the rpc line:
      """
      {"id":"req-7","method":"status"}
      """
    Then the rpc answer is a success
    And the rpc answer has the id "req-7"

  Scenario: The answer is one line of JSON, also for text with line breaks and umlauts
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K0000000000000000003" }
      """
    Then the rpc answer is one line of JSON
    And the rpc result field "title" is "Verteilte Systeme verstehen"
    And the rpc result field "authors[0]" is "Lukas Weiß"

  Scenario: Empty lines are ignored
    When I send an empty rpc line
    And I call rpc "status"
    Then the rpc answer is a success

  Scenario Outline: A request that cannot be understood is an error of the kind Invalid and the server goes on
    When I send the rpc line:
      """
      <line>
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the rpc error message contains "<message>"
    When I call rpc "status"
    Then the rpc answer is a success

    Examples:
      | line                                   | message                  |
      | this is not json                       | not JSON                 |
      | [1, 2]                                 | JSON object              |
      | {"id":1}                               | method is required       |
      | {"id":1,"method":7}                    | method is required       |
      | {"id":1,"method":"nothing.here"}       | unknown method           |
      | {"id":1,"method":"status","params":[]} | params must be an object |
      | {"id":[1],"method":"status"}           | id must be               |

  Scenario: A request without a valid id is answered with a null id
    When I send the rpc line:
      """
      not json
      """
    Then the rpc answer has no id

  Scenario Outline: The kind of an error says what went wrong
    When I call rpc "<method>" with:
      """
      <params>
      """
    Then the rpc answer is an error of the kind "<kind>"

    Examples:
      | method        | params                                      | kind     |
      | works.get     | { "id": "01J9Z3K0000000000000009999" }     | NotFound |
      | works.get     | { "id": "../../etc/passwd" }                | NotFound |
      | works.get     | {}                                          | Invalid  |
      | works.browse  | { "limit": "many" }                         | Invalid  |
      | search        | {}                                          | Invalid  |

  Scenario: The server ends with the exit code 0 when its input ends
    When I call rpc "status"
    And I close the rpc input
    Then the rpc server ends with the exit code 0

  Scenario: The server ends with the exit code 0 when it is stopped
    When I call rpc "status"
    And the rpc server is interrupted
    Then the rpc server ends with the exit code 0

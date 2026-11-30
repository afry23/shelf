@F-BLK-3 @M25
Feature: Changing the metadata of selected works at once
  As a person who ticked some works in the web app
  I want to change them by their IDs, without a search that happens to find them
  So that exactly the works I selected are changed, and undo takes the change back

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample PDF "library/Ibryam/Kubernetes Patterns/kp.pdf" with the title "Kubernetes Patterns", the author "Bilgin Ibryam" and the text seed 1
    And the sidecar "library/Ibryam/Kubernetes Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "publisher": "O'Reilly Media", "year": 2019, "tags": ["cloud/kubernetes"], "files": [{ "name": "kp.pdf" }] }
      """
    And a sample PDF "library/Mueller/Cloud Native/cn.pdf" with the title "Cloud Native", the author "Anna Müller" and the text seed 2
    And the sidecar "library/Mueller/Cloud Native/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000004", "title": "Cloud Native", "authors": ["Anna Müller"], "publisher": "O'Reilly Media", "year": 2017, "tags": ["cloud/aws"], "files": [{ "name": "cn.pdf" }] }
      """
    And a sample PDF "library/Alander/Event Sourcing in Practice/es.pdf" with the title "Event Sourcing in Practice", the author "Jördis Ålander" and the text seed 3
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "publisher": "Manning", "year": 2021, "language": "en", "tags": ["architektur/ddd"], "files": [{ "name": "es.pdf" }] }
      """
    And a sample PDF "library/Weiss/Verteilte Systeme/vs.pdf" with the title "Verteilte Systeme verstehen", the author "Lukas Weiß" and the text seed 4
    And the sidecar "library/Weiss/Verteilte Systeme/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000003", "title": "Verteilte Systeme verstehen", "authors": ["Lukas Weiß"], "publisher": "dpunkt", "year": 2015, "language": "de", "tags": ["architektur/ddd"], "files": [{ "name": "vs.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario: Without --apply nothing is written, and the changes are shown
    Given I take a snapshot of the folder "library"
    When I run shelf with arguments "edit --id 01J9Z3K0000000000000000001 --id 01J9Z3K0000000000000000003 --language fr --library library"
    Then the exit code is 0
    And standard output contains "Kubernetes Patterns"
    And standard output contains "Verteilte Systeme verstehen"
    And standard output contains "language: (none) -> fr"
    And standard output does not contain "Cloud Native"
    And standard output contains "--apply"
    And the folder "library" equals the snapshot

  Scenario: With --apply exactly the selected works change
    When I run shelf with arguments "edit --id 01J9Z3K0000000000000000001 --id 01J9Z3K0000000000000000004 --id 01J9Z3K0000000000000000002 --publisher Fachbuch --apply --library library"
    Then the exit code is 0
    And standard output contains "3 works"
    And the file "library/Ibryam/Kubernetes Patterns/book.json" contains '"publisher": "Fachbuch"'
    And the file "library/Mueller/Cloud Native/book.json" contains '"publisher": "Fachbuch"'
    And the file "library/Alander/Event Sourcing in Practice/book.json" contains '"publisher": "Fachbuch"'
    And the file "library/Weiss/Verteilte Systeme/book.json" contains "dpunkt"

  Scenario: Tags are added and removed for the selected works
    When I run shelf with arguments "edit --id 01J9Z3K0000000000000000001 --id 01J9Z3K0000000000000000004 --add-tag topic/cloud --remove-tag cloud/aws --apply --library library"
    Then the exit code is 0
    And the file "library/Ibryam/Kubernetes Patterns/book.json" contains "topic/cloud"
    And the file "library/Mueller/Cloud Native/book.json" contains "topic/cloud"
    And the file "library/Mueller/Cloud Native/book.json" does not contain "cloud/aws"

  Scenario: IDs and queries together select the union, and a work named twice changes once
    When I run shelf with arguments "edit --id 01J9Z3K0000000000000000001 --id 01J9Z3K0000000000000000001 --query 'publisher:dpunkt' --rating 4 --apply --library library"
    Then the exit code is 0
    And standard output contains "2 works"
    And the file "library/Ibryam/Kubernetes Patterns/book.json" contains '"rating": 4'
    And the file "library/Weiss/Verteilte Systeme/book.json" contains '"rating": 4'
    And the file "library/Mueller/Cloud Native/book.json" does not contain "rating"

  Scenario: One undo takes the whole change back
    Given I have run shelf with arguments "edit --id 01J9Z3K0000000000000000001 --id 01J9Z3K0000000000000000004 --language fr --apply --library library"
    When I run shelf with arguments "undo --library library"
    Then the exit code is 0
    And the file "library/Ibryam/Kubernetes Patterns/book.json" does not contain "fr"
    And the file "library/Mueller/Cloud Native/book.json" does not contain "fr"

  Scenario: The JSON output has the same shape as for a query
    When I run shelf with arguments "edit --id 01J9Z3K0000000000000000001 --language fr --json --library library"
    Then the exit code is 0
    And the JSON boolean property "applied" of standard output is false
    And the JSON integer property "matched" of standard output is 1
    And the JSON integer property "changed" of standard output is 1

  Scenario Outline: What cannot be done is refused and nothing is written
    Given I take a snapshot of the folder "library"
    When I run shelf with arguments "edit <arguments> --library library"
    Then the exit code is <code>
    And standard error contains "<message>"
    And the folder "library" equals the snapshot

    Examples:
      | arguments                                                                    | code | message                          |
      | --id 01J9Z3K0000000000000000001 --title Same --apply                          | 2    | same value                       |
      | --id 01J9Z3K0000000000000000001 --tag a --apply                               | 2    | --add-tag and --remove-tag       |
      | --id 01J9Z3K0000000000000000001 01J9Z3K0000000000000000004 --language en     | 2    | either a work or                 |
      | --id not-an-id --language en --apply                                          | 2    | not-an-id                        |
      | --id 01J9Z3K0000000000000009999 --language en --apply                         | 1    | no work                          |
      | --id 01J9Z3K0000000000000000001 --apply                                       | 2    | nothing to change                |

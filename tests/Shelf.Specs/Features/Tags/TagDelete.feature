@F-TAG-7 @M26
Feature: Deleting a tag library-wide
  As a user who no longer needs a topic
  I want to delete its tag from every work
  So that the tag tree stays clean while the books stay

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Evans, Eric/Domain-Driven Design (2003)/ddd.epub" with the title "Domain-Driven Design", the authors "Eric Evans" and the text seed 1
    And the sidecar "library/Evans, Eric/Domain-Driven Design (2003)/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K1000000000000000001", "title": "Domain-Driven Design", "authors": ["Eric Evans"], "year": 2003, "tags": ["architektur/ddd"], "files": [{ "name": "ddd.epub" }] }
      """
    And a sample EPUB "library/Davis, Cornelia/Cloud Native Patterns (2019)/cnp.epub" with the title "Cloud Native Patterns", the authors "Cornelia Davis" and the text seed 2
    And the sidecar "library/Davis, Cornelia/Cloud Native Patterns (2019)/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K2000000000000000002", "title": "Cloud Native Patterns", "authors": ["Cornelia Davis"], "year": 2019, "tags": ["cloud/azure", "devops"], "files": [{ "name": "cnp.epub" }] }
      """
    And a sample EPUB "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the text seed 3
    And the sidecar "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K3000000000000000003", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "year": 2019, "tags": ["devops"], "files": [{ "name": "kp.epub" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario: Deleting a tag removes it from every work
    When I run shelf with arguments "tag delete devops --library library"
    Then the exit code is 0
    And standard output is "Deleted 'devops' from 2 works"
    And the work "01J9Z3K2000000000000000002" in the index has the tags "cloud/azure"
    And the work "01J9Z3K3000000000000000003" in the index has the tags ""

  Scenario: Deleting a tag deletes the tags below it too
    Given I have run shelf with arguments "tag add cloud 01J9Z3K3 --library library"
    When I run shelf with arguments "tag delete cloud --library library"
    Then standard output is "Deleted 'cloud' from 2 works"
    And the work "01J9Z3K2000000000000000002" in the index has the tags "devops"
    And the work "01J9Z3K3000000000000000003" in the index has the tags "devops"

  Scenario: A tag that only shares the start of the name stays
    Given I have run shelf with arguments "tag add cloudy 01J9Z3K1 --library library"
    When I run shelf with arguments "tag delete cloud --library library"
    Then the work "01J9Z3K1000000000000000001" in the index has the tags "architektur/ddd, cloudy"

  Scenario: The name is found in any case
    When I run shelf with arguments "tag delete DevOps --library library"
    Then standard output is "Deleted 'DevOps' from 2 works"

  Scenario: A tag that no work has is an error
    When I run shelf with arguments "tag delete nope --library library"
    Then the exit code is 1
    And standard error contains "error: no work has the tag 'nope'"

  Scenario Outline: A name with an empty part is a usage error
    When I run shelf with arguments "tag delete '<tag>' --library library"
    Then the exit code is 2
    And standard error contains "error: tag '<tag>': has an empty part"

    Examples:
      | tag  |
      | a//b |
      | a/   |

  Scenario: The result as JSON
    When I run shelf with arguments "tag delete devops --library library --json"
    Then standard output is a JSON object with the integer properties "changed=2"

  Scenario: Deleting can be undone
    Given I have run shelf with arguments "tag delete devops --library library"
    When I run shelf with arguments "undo --library library"
    Then standard output contains "Reverted the last tag delete run"
    And the work "01J9Z3K3000000000000000003" in the index has the tags "devops"

@F-TAG-8 @M26
Feature: Tags ignore upper and lower case
  As a user who types tags by hand
  I want "Go" and "go" to be the same tag
  So that the tag tree never shows the same folder twice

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

  Scenario Outline: A new tag takes the spelling that the library already uses
    When I run shelf with arguments "tag add <typed> 01J9Z3K1 --library library"
    Then standard output is "Added '<stored>' to 1 work"
    And the work "01J9Z3K1000000000000000001" in the index has the tags "<tags>"

    Examples:
      | typed       | stored      | tags                         |
      | DevOps      | devops      | architektur/ddd, devops      |
      | Cloud/AWS   | cloud/AWS   | architektur/ddd, cloud/AWS   |
      | CLOUD/Azure | cloud/azure | architektur/ddd, cloud/azure |

  Scenario: Adding a tag that the work has in another case changes nothing
    When I run shelf with arguments "tag add DEVOPS 01J9Z3K2 --library library"
    Then standard output is "Added 'devops' to 0 works (1 already had it)"

  Scenario: A tag is removed whatever its case
    When I run shelf with arguments "tag rm Cloud/Azure 01J9Z3K2 --library library"
    Then the work "01J9Z3K2000000000000000002" in the index has the tags "devops"

  Scenario: The edit command takes the spelling of the library too
    When I run shelf with arguments "edit 01J9Z3K1 --add-tag Cloud/AWS --remove-tag ARCHITEKTUR/DDD --library library"
    Then the exit code is 0
    And the work "01J9Z3K1000000000000000001" in the index has the tags "cloud/AWS"

  Scenario: Renaming can change only the case
    When I run shelf with arguments "tag rename devops DevOps --library library"
    Then the exit code is 0
    And standard output is "Renamed 'devops' to 'DevOps' in 2 works"
    And the work "01J9Z3K3000000000000000003" in the index has the tags "DevOps"

  Scenario: The overview shows one entry for two spellings that are already there
    Given the sidecar "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K3000000000000000003", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "year": 2019, "tags": ["DevOps"], "files": [{ "name": "kp.epub" }] }
      """
    And I have run shelf with arguments "reindex --library library"
    When I run shelf with arguments "tag list --library library"
    Then standard output matches the pattern "(?m)^\s*2\s+DevOps$"
    And standard output does not contain "devops"

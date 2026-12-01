@F-DUP-8 @F-DUP-4 @M25
Feature: Looking into the trash and taking a deletion back
  As a user who deleted something by mistake, maybe a while ago
  I want to see what is in the trash and take one deletion back
  So that I do not depend on shelf undo, which only reverts the last run

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the text seed 1
    And a sample PDF "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kp.pdf" with the title "Kubernetes Patterns", the author "Bilgin Ibryam" and the text seed 2
    And the sidecar "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K1000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "year": 2019, "files": [{ "name": "kp.epub" }, { "name": "kp.pdf" }] }
      """
    And a sample EPUB "library/Davis, Cornelia/Cloud Native Patterns (2019)/cnp.epub" with the title "Cloud Native Patterns", the authors "Cornelia Davis" and the text seed 3
    And the sidecar "library/Davis, Cornelia/Cloud Native Patterns (2019)/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K2000000000000000002", "title": "Cloud Native Patterns", "authors": ["Cornelia Davis"], "year": 2019, "files": [{ "name": "cnp.epub" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario: An empty trash lists nothing
    When I run shelf with arguments "trash list --library library"
    Then the exit code is 0
    And standard output is "Trash is empty."

  Scenario: A deleted file is listed with its work
    Given I have run shelf with arguments "delete 01J9Z3K1 kp.pdf --yes --library library"
    When I run shelf with arguments "trash list --library library"
    Then the exit code is 0
    And standard output contains "delete"
    And standard output contains "kp.pdf"

  Scenario: The list as JSON
    Given I have run shelf with arguments "delete 01J9Z3K1 kp.pdf --yes --library library"
    When I run shelf with arguments "trash list --library library --json"
    Then the JSON property "runs" of standard output has 1 items

  Scenario: Restoring a deleted file brings it back into its work
    Given I have run shelf with arguments "delete 01J9Z3K1 kp.pdf --yes --library library"
    When I run shelf with arguments "trash restore 1 --library library"
    Then the exit code is 0
    And standard output contains "Restored"
    And the file "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kp.pdf" exists
    And the sidecar "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/book.json" lists the files "kp.epub, kp.pdf"
    And the table "files" of the index has 3 rows

  Scenario: Restoring a deleted work brings back the work with its sidecar
    Given I have run shelf with arguments "delete 01J9Z3K2 --yes --library library"
    When I run shelf with arguments "trash restore 1 --library library"
    Then the exit code is 0
    And the file "library/Davis, Cornelia/Cloud Native Patterns (2019)/cnp.epub" exists
    And the file "library/Davis, Cornelia/Cloud Native Patterns (2019)/book.json" exists
    And the table "works" of the index has 2 rows

  Scenario: A restored deletion leaves the trash
    Given I have run shelf with arguments "delete 01J9Z3K1 kp.pdf --yes --library library"
    And I have run shelf with arguments "trash restore 1 --library library"
    When I run shelf with arguments "trash list --library library"
    Then standard output is "Trash is empty."

  Scenario: An older deletion can be restored although a newer one came after it
    Given I have run shelf with arguments "delete 01J9Z3K1 kp.pdf --yes --library library"
    And I have run shelf with arguments "delete 01J9Z3K2 --yes --library library"
    When I run shelf with arguments "trash restore 2 --library library"
    Then the exit code is 0
    And the file "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kp.pdf" exists
    And the file "library/Davis, Cornelia/Cloud Native Patterns (2019)/cnp.epub" does not exist

  Scenario: A file whose place is taken is not overwritten
    Given I have run shelf with arguments "delete 01J9Z3K1 kp.pdf --yes --library library"
    And a sample PDF "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kp.pdf" with the title "Other", the author "Someone" and the pages:
      | text    |
      | Other.  |
    When I run shelf with arguments "trash restore 1 --library library"
    Then the exit code is 1
    And standard error contains "target taken"

  Scenario: Files deleted for good cannot be restored
    Given I have run shelf with arguments "delete 01J9Z3K1 kp.pdf --yes --library library"
    And I have run shelf with arguments "trash empty --yes --library library"
    When I run shelf with arguments "trash restore 1 --library library"
    Then the exit code is 1
    And standard error contains "no such entry"

  Scenario Outline: A number that is not in the list is refused
    When I run shelf with arguments "trash restore <entry> --library library"
    Then the exit code is 1
    And standard error contains "no such entry"

    Examples:
      | entry |
      | 1     |
      | 7     |
      | abc   |

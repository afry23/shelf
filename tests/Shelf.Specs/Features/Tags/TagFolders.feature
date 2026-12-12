@F-TAG-9 @M26
Feature: Tags are folders in a search
  As a user who sorts books into nested tags
  I want a tag filter to mean one folder with everything below it
  So that I see exactly the books of that folder

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Ibryam/Kubernetes Patterns/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the chapters:
      | title               | text                                                                                      |
      | Foundational Patterns | The sidecar container extends the main container. Health probes tell the platform when a pod is alive. |
      | Behavioral Patterns   | A batch job runs to completion. A daemon service runs on every node of the cluster.        |
    And the sidecar "library/Ibryam/Kubernetes Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "subtitle": "Reusable Elements for Designing Cloud Native Applications", "authors": ["Bilgin Ibryam"], "language": "en", "publisher": "O'Reilly Media", "year": 2019, "tags": ["cloud/kubernetes", "devops"], "readStatus": "read", "files": [{ "name": "kp.epub" }] }
      """
    And a sample PDF "library/Alander/Event Sourcing in Practice/es.pdf" with the title "Event Sourcing in Practice", the author "Jördis Ålander" and the pages:
      | text                                                                                          |
      | Event sourcing stores every change as an event. Aggregates replay events to rebuild their state. |
      | A projection builds a read model from the event stream. Kubernetes is only mentioned once here. |
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "language": "en", "publisher": "Manning Publications", "year": 2021, "tags": ["architektur/ddd", "cloud/azure"], "files": [{ "name": "es.pdf" }] }
      """
    And a sample EPUB "library/Weiss/Verteilte Systeme/vs.epub" with the title "Verteilte Systeme verstehen", the authors "Lukas Weiß" and the chapters:
      | title      | text                                                                                   |
      | Konsens    | Ein Konsensprotokoll sorgt dafür, dass alle Knoten denselben Zustand sehen.              |
    And the sidecar "library/Weiss/Verteilte Systeme/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000003", "title": "Verteilte Systeme verstehen", "authors": ["Lukas Weiß"], "language": "de", "publisher": "Verlag Zürich", "year": 2015, "tags": ["architektur/verteilte-systeme"], "readStatus": "reading", "files": [{ "name": "vs.epub" }] }
      """
    And a sample PDF "library/Mueller/Cloud Native/cn.pdf" with the title "Cloud Native", the author "Anna Müller" and the pages:
      | text                                             |
      | Serverless functions scale down to zero instances. |
    And the sidecar "library/Mueller/Cloud Native/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000004", "title": "Cloud Native", "authors": ["Anna Müller"], "language": "en", "publisher": "O'Reilly Media", "year": 2017, "tags": ["cloud/aws"], "files": [{ "name": "cn.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario Outline: A tag filter is a whole path and everything below it
    When I run shelf with arguments "search <query> --library library"
    Then the exit code is 0
    And the search results are, in any order: "<results>"

    Examples:
      | query                        | results                                                       | what                  |
      | tag:cloud                    | Kubernetes Patterns; Event Sourcing in Practice; Cloud Native | folder                |
      | tag:CLOUD/Azure              | Event Sourcing in Practice                                    | any case              |
      | tag:azure                    |                                                               | not a part of a path  |
      | tag:verteilte-systeme        |                                                               | not a part of a path  |
      | tag:architektur/verteilte    |                                                               | not a part of a level |
      | tag:architektur/verteilte*   | Verteilte Systeme verstehen                                   | start of a path       |
      | -tag:cloud/azure             | Kubernetes Patterns; Verteilte Systeme verstehen; Cloud Native | negated              |

  Scenario Outline: has:tags tells tagged works from untagged ones
    Given I have run shelf with arguments "tag delete architektur --library library"
    When I run shelf with arguments "search <query> --library library"
    Then the search results are, in any order: "<results>"

    Examples:
      | query     | results                                                       |
      | -has:tags | Verteilte Systeme verstehen                                   |
      | has:tags  | Kubernetes Patterns; Event Sourcing in Practice; Cloud Native |

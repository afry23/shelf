@F-LNK-8 @F-LNK-9 @M33
Feature: Web links of a work
  As a reader whose books point to the web
  I want to keep addresses with a work and write why
  So that the page of the publisher, the online version or a blog article the book refers to is one click away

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
    And a sample PDF "library/B/Attention/at.pdf" with the title "Attention Is All You Need", the author "Ashish Vaswani" and the pages:
      | text |
      | Two. |
    And the sidecar "library/B/Attention/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "kind": "paper", "title": "Attention Is All You Need", "authors": ["Ashish Vaswani"], "language": "en", "files": [{ "name": "at.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario: A web link is written to the work only, with its note
    When I run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/blog/sidecar#history --note 'blog article from chapter 3' --library library"
    Then the exit code is 0
    And standard output is "Added the web link https://k8spatterns.io/blog/sidecar#history to Kubernetes Patterns"
    And the file "library/A/Kubernetes/book.json" contains "webLinks"
    And the file "library/A/Kubernetes/book.json" contains "https://k8spatterns.io/blog/sidecar#history"
    And the file "library/A/Kubernetes/book.json" contains "blog article from chapter 3"
    And the file "library/B/Attention/book.json" does not contain "webLinks"

  Scenario: A web link needs no note
    When I run shelf with arguments "link 01J9Z3K0000000000000000001 https://www.oreilly.com/library/view/kubernetes-patterns/9781492050278/ --library library"
    Then the exit code is 0
    And the file "library/A/Kubernetes/book.json" contains "oreilly.com"
    And the file "library/A/Kubernetes/book.json" does not contain "note"

  Scenario: Links lists the web links after the linked works, in the order they were added
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --note 'background reading' --library library"
    And I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://www.oreilly.com/kubernetes-patterns --note 'publisher' --library library"
    And I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --library library"
    When I run shelf with arguments "links 01J9Z3K0000000000000000001 --library library"
    Then the exit code is 0
    And standard output matches the pattern "(?m)^Attention Is All You Need\s+01J9Z3K0000000000000000002\s+background reading$"
    And standard output matches the pattern "(?s)Web links\s*\nhttps://www\.oreilly\.com/kubernetes-patterns\s+publisher\s*\nhttps://k8spatterns\.io/\s*$"

  Scenario: A work with web links only lists them
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --library library"
    When I run shelf with arguments "links 01J9Z3K0000000000000000001 --library library"
    Then standard output does not contain "No links"
    And standard output contains "https://k8spatterns.io/"

  Scenario: Web links as JSON
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --note 'the website' --library library"
    When I run shelf with arguments "links 01J9Z3K0000000000000000001 --json --library library"
    Then the exit code is 0
    And the JSON property "links" of standard output has 0 items
    And the JSON property "webLinks" of standard output has 1 items
    And the JSON of standard output has the string "webLinks[0].url" equal to "https://k8spatterns.io/"
    And the JSON of standard output has the string "webLinks[0].note" equal to "the website"

  Scenario: Show has a section Web links
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --note 'the website' --library library"
    When I run shelf with arguments "show 01J9Z3K0000000000000000001 --library library"
    Then standard output matches the pattern "(?m)^Web links\s+https://k8spatterns\.io/\s+the website$"

  Scenario: Adding an address again replaces the note and keeps one web link
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --note 'first' --library library"
    When I run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --note 'second' --json --library library"
    Then the exit code is 0
    And the JSON of standard output has the boolean "changed" equal to "true"
    And the file "library/A/Kubernetes/book.json" contains "second"
    And the file "library/A/Kubernetes/book.json" does not contain "first"
    When I run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --json --library library"
    Then the JSON of standard output has the boolean "changed" equal to "false"
    And the file "library/A/Kubernetes/book.json" contains "second"

  Scenario: Unlink removes a web link
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --library library"
    When I run shelf with arguments "unlink 01J9Z3K0000000000000000001 https://k8spatterns.io/ --library library"
    Then the exit code is 0
    And standard output is "Removed the web link https://k8spatterns.io/ from Kubernetes Patterns"
    And the file "library/A/Kubernetes/book.json" does not contain "webLinks"

  Scenario Outline: A web link that cannot be added or removed is refused and nothing is written
    When I run shelf with arguments "<command> 01J9Z3K0000000000000000001 <address> <options> --library library"
    Then the exit code is 1
    And standard error contains "<message>"
    And the file "library/A/Kubernetes/book.json" does not contain "webLinks"

    Examples:
      | command | address                   | options                 | message                     |
      | link    | ftp://example.org/book    |                         | not a web address           |
      | link    | https://                  |                         | not a web address           |
      | link    | https://k8spatterns.io/   | --other-note 'x'        | only a work has the other note |
      | link    | https://k8spatterns.io/   | --note 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx' | at most 200 characters |
      | unlink  | https://k8spatterns.io/   |                         | has no web link             |

  Scenario: Merging moves the web links of the source to the target without duplicates
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --note 'target note' --library library"
    And I have run shelf with arguments "link 01J9Z3K0000000000000000002 https://k8spatterns.io/ --note 'source note' --library library"
    And I have run shelf with arguments "link 01J9Z3K0000000000000000002 https://arxiv.org/abs/1706.03762 --note 'the paper' --library library"
    When I run shelf with arguments "merge 01J9Z3K0000000000000000001 01J9Z3K0000000000000000002 --library library"
    Then the exit code is 0
    And the file "library/A/Kubernetes/book.json" contains "target note"
    And the file "library/A/Kubernetes/book.json" does not contain "source note"
    And the file "library/A/Kubernetes/book.json" contains "https://arxiv.org/abs/1706.03762"
    And the file "library/A/Kubernetes/book.json" contains "the paper"

  Scenario: Reindex keeps the web links
    Given I have run shelf with arguments "link 01J9Z3K0000000000000000001 https://k8spatterns.io/ --note 'the website' --library library"
    When I delete the file "library/.shelf/index.db"
    And I run shelf with arguments "reindex --library library"
    And I run shelf with arguments "links 01J9Z3K0000000000000000001 --library library"
    Then standard output contains "https://k8spatterns.io/  the website"

  Scenario Outline: A sidecar with a broken web link is reported
    Given the sidecar "library/A/Kubernetes/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "files": [{ "name": "kp.pdf" }], "webLinks": [<links>] }
      """
    When I run shelf with arguments "doctor --library library"
    Then standard output contains "<message>"

    Examples:
      | links                                                            | message                    |
      | { "url": "mailto:me@example.org" }                               | webLinks[1].url            |
      | { "url": "https://k8spatterns.io/" }, { "url": "https://k8spatterns.io/" } | webLinks[2].url |

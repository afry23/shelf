@F-CNV-4 @F-CNV-1 @M24 @M25
Feature: Converting a PDF into an EPUB over rpc
  As the work page of the web app
  I want to ask shelf to turn the PDF of a work into a reflowable EPUB
  So that I do not need the command line to read a book on my Kindle

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample PDF "library/Alander/Event Sourcing in Practice/es.pdf" with the title "Event Sourcing in Practice", the author "Jördis Ålander" and the pages:
      | text                                            |
      | Event sourcing stores every change as an event. |
    And the sidecar "library/Alander/Event Sourcing in Practice/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Event Sourcing in Practice", "authors": ["Jördis Ålander"], "language": "en", "year": 2021, "files": [{ "name": "es.pdf" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario: The EPUB becomes a file of the work
    Given the converter is configured as "fakeconv {input} {output}"
    And the converter writes an EPUB with the chapter text "Event sourcing stores every change as an event."
    And the rpc server is running on the library "library"
    When I call rpc "works.convert" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    Then the rpc answer is a success
    And the rpc result field "file" is "es.epub"
    And the rpc result field "source" is "es.pdf"
    And the file "library/Alander/Event Sourcing in Practice/es.epub" exists
    And the file "es.epub" in the index has the role "book"

  Scenario: A work with an EPUB is a conflict without replace and converted again with it
    Given the converter is configured as "fakeconv {input} {output}"
    And the converter writes an EPUB with the chapter text "First run."
    And I have run shelf with arguments "convert 01J9Z3K --library library"
    And the converter writes an EPUB with the chapter text "Second run."
    And the rpc server is running on the library "library"
    When I call rpc "works.convert" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    Then the rpc answer is an error of the kind "Conflict"
    And the rpc error message contains "already has an EPUB"
    When I call rpc "works.convert" with:
      """
      { "id": "01J9Z3K0000000000000000002", "replace": true }
      """
    Then the rpc answer is a success
    And the rpc result field "replaced" is "es.epub"

  Scenario: The PDF can be named by its file ID
    Given the converter is configured as "fakeconv {input} {output}"
    And the converter writes an EPUB with the chapter text "Event sourcing stores every change as an event."
    And the rpc server is running on the library "library"
    When I call rpc "works.convert" with:
      """
      { "id": "01J9Z3K0000000000000000002", "file": "01J9Z3K0000000000000000002~es.pdf" }
      """
    Then the rpc answer is a success
    And the rpc result field "source" is "es.pdf"

  Scenario: No converter is configured
    Given the rpc server is running on the library "library"
    When I call rpc "works.convert" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the rpc error message contains "convert.command"

  Scenario: The converter fails
    Given the converter is configured as "fakeconv {input} {output}"
    And the converter fails with "pdftohtml: cannot open input"
    And the rpc server is running on the library "library"
    When I call rpc "works.convert" with:
      """
      { "id": "01J9Z3K0000000000000000002" }
      """
    Then the rpc answer is an error of the kind "Failed"
    And the rpc error message contains "pdftohtml: cannot open input"
    And the table "files" of the index has 1 rows

  Scenario Outline: A request that cannot be met is refused
    Given the converter is configured as "fakeconv {input} {output}"
    And the rpc server is running on the library "library"
    When I call rpc "works.convert" with:
      """
      <params>
      """
    Then the rpc answer is an error of the kind "<kind>"
    And the converter was not called

    Examples:
      | params                                                                      | kind     |
      | { "id": "01J9Z3K0000000000000000099" }                                      | NotFound |
      | { "id": "not-an-id" }                                                       | NotFound |
      | { "id": "01J9Z3K0000000000000000002", "replace": "yes" }                    | Invalid  |
      | { "id": "01J9Z3K0000000000000000002", "file": 5 }                           | Invalid  |
      | { "id": "01J9Z3K0000000000000000002", "file": "nowhere~es.pdf" }            | NotFound |

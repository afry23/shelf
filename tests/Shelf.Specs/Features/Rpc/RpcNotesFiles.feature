@F-NOTEF-1 @F-NOTEF-6 @M15 @M25
Feature: Adding a notes file over rpc
  As the work page of the web app
  I want to add the notes of an e-reader to a work
  So that I do not need the command line to keep my notes with the book

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the text seed 1
    And the sidecar "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K1000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "year": 2019, "files": [{ "name": "kp.epub" }] }
      """
    And the file "upload/kindle.txt" has the content "Highlight: the sidecar container extends the main container."
    And the file "upload/notes.epub" has the content "data"
    And I have run shelf with arguments "reindex --library library"
    And the rpc server is running on the library "library"

  Scenario: A TXT file becomes a notes file of the work
    When I call rpc "works.addFile" with:
      """
      { "id": "01J9Z3K1000000000000000001", "path": "{dir}/upload/kindle.txt", "role": "notes" }
      """
    Then the rpc answer is a success
    And the rpc result field "file" is "kindle.txt"
    And the file "library/Ibryam, Bilgin/Kubernetes Patterns (2019)/kindle.txt" exists
    And the file "kindle.txt" in the index has the role "notes"

  Scenario: The details of the work show the role of each file
    Given I have run shelf with arguments "add 01J9Z3K1 --notes upload/kindle.txt --library library"
    When I call rpc "works.get" with:
      """
      { "id": "01J9Z3K1000000000000000001" }
      """
    Then the rpc answer is a success
    And the rpc result contains "notes"

  Scenario Outline: A file that is no notes file is refused
    When I call rpc "works.addFile" with:
      """
      { "id": "01J9Z3K1000000000000000001", "path": "{dir}/upload/<file>", "role": "<role>" }
      """
    Then the rpc answer is an error of the kind "Invalid"

    Examples:
      | file       | role    |
      | notes.epub | notes   |
      | kindle.txt | unknown |
      | kindle.txt | book    |

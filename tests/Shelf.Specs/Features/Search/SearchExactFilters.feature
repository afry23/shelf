@F-SRC-3 @M29
Feature: Filters for a whole name and for a missing detail
  As a user who drills into the numbers of the library
  I want a filter to mean exactly the works that were counted
  So that a list never holds more or fewer works than its number says

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/a/a.epub" with the title "Networks", the authors "John Smith" and the chapters:
      | title | text                        |
      | One   | A short chapter about work. |
    And the sidecar "library/a/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Networks", "authors": ["John Smith"], "language": "en-GB", "publisher": "Manning", "year": 2019, "tags": ["cloud/azure", "cloud/aws"], "files": [{ "name": "a.epub" }] }
      """
    And a sample EPUB "library/b/b.epub" with the title "Compilers", the authors "John Smith Jr" and the chapters:
      | title | text                        |
      | One   | A short chapter about work. |
    And the sidecar "library/b/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Compilers", "authors": ["John Smith Jr"], "language": "en", "publisher": "Manning Publications", "year": 2012, "tags": ["cloud"], "readStatus": "read", "files": [{ "name": "b.epub" }] }
      """
    And a sample EPUB "library/c/c.epub" with the title "Konsens", the authors "Jördis Ålander" and the chapters:
      | title | text                        |
      | One   | A short chapter about work. |
    And the sidecar "library/c/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000003", "title": "Konsens", "authors": ["Jördis Ålander", "John Smith"], "language": "de", "publisher": "manning", "year": 2015, "files": [{ "name": "c.epub" }] }
      """
    And a sample EPUB "library/d/d.epub" with the title "Loose Notes", the authors "Unknown Author" and the chapters:
      | title | text                        |
      | One   | A short chapter about work. |
    And the sidecar "library/d/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000004", "title": "Loose Notes", "authors": ["Unknown Author"], "files": [{ "name": "d.epub" }] }
      """
    And I have run shelf with arguments "reindex --library library"

  Scenario Outline: author-is and publisher-is are the whole name, without regard to case
    When I run shelf with arguments 'search "<query>" --library library'
    Then the exit code is 0
    And the search results are, in any order: "<results>"

    Examples:
      | query                              | results                  | what                       |
      | author-is:\"John Smith\"           | Networks; Konsens        | not "John Smith Jr"        |
      | author-is:\"JOHN SMITH JR\"        | Compilers                | any case                   |
      | author-is:\"jördis ålander\"       | Konsens                  | letters beyond ASCII       |
      | author-is:Smith                    |                          | not a part of a name       |
      | publisher-is:Manning              | Networks; Konsens        | not "Manning Publications"       |
      | -publisher-is:Manning             | Compilers; Loose Notes   | negated                    |

  Scenario Outline: has: tells works with a detail from works without it
    When I run shelf with arguments "search <query> --library library"
    Then the exit code is 0
    And the search results are, in any order: "<results>"

    Examples:
      | query          | results                               |
      | -has:year      | Loose Notes                           |
      | has:year       | Networks; Compilers; Konsens          |
      | -has:author    | Loose Notes                           |
      | -has:language  | Loose Notes                           |
      | -has:publisher | Loose Notes                           |
      | has:publisher  | Networks; Compilers; Konsens          |

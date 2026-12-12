@F-STA-4 @M29
Feature: Counts over a selection of the library over rpc
  As the web app
  I want the works of a selection counted by format, year, author, tag and more
  So that the dashboard can draw them and every number leads to its works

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
    And the rpc server is running on the library "library"

  Scenario: stats.overview counts the whole library
    When I call rpc "stats.overview"
    Then the rpc answer is a success
    And the rpc result field "total" is 4
    And the rpc result field "files" is 4
    And the rpc result array "authors" has 3 entries
    And the rpc result field "authors[0].value" is "John Smith"
    And the rpc result field "authors[0].count" is 2
    And the rpc result array "formats" has 1 entries
    And the rpc result field "formats[0].value" is "epub"
    And the rpc result field "formats[0].count" is 4
    And the rpc result array "years" has 3 entries
    And the rpc result field "years[0].value" is "2012"
    And the rpc result array "publishers" has 2 entries
    And the rpc result field "publishers[0].count" is 2
    And the rpc result array "languages" has 2 entries
    And the rpc result field "languages[0].value" is "en"
    And the rpc result field "languages[0].count" is 2
    And the rpc result array "tags" has 3 entries
    And the rpc result field "tags[0].value" is "cloud"
    And the rpc result field "tags[0].count" is 2
    And the rpc result field "without.tags" is 2
    And the rpc result field "without.year" is 1
    And the rpc result field "without.author" is 1
    And the rpc result field "without.language" is 1
    And the rpc result field "without.publisher" is 1

  Scenario Outline: a number of the overview is the number of works of its filter
    When I call rpc "stats.overview" with:
      """
      { "q": "<q>" }
      """
    Then the rpc result field "total" is <total>
    When I call rpc "works.browse" with:
      """
      { "q": "<q>" }
      """
    Then the rpc result field "total" is <total>

    Examples:
      | q                          | total |
      | author-is:\"John Smith\"   | 2     |
      | publisher-is:Manning      | 2     |
      | lang:en                    | 2     |
      | tag:cloud                  | 2     |
      | year:2010..2019            | 3     |
      | -has:tags                  | 2     |
      | format:epub year:2015      | 1     |

  Scenario Outline: stats.overview refuses what a list refuses
    When I call rpc "stats.overview" with:
      """
      { "q": "<q>" }
      """
    Then the rpc answer is an error of the kind "Invalid"
    And the rpc error message contains "<message>"

    Examples:
      | q         | message      |
      | patterns  | filters only |
      | has:pizza | has: 'pizza' |

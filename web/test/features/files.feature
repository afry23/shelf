@F-APP-3 @M25
Feature: Serving files and covers
  The app serves book files, covers and article images from the library. It never takes a path from the browser:
  the path comes from the rpc call that names the file. Files support HTTP ranges and an ETag.

  Scenario: The whole file
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    When I request "/files/F1"
    Then the answer status is 200
    And the answer header "content-type" starts with "application/pdf"
    And the answer header "accept-ranges" is "bytes"
    And the answer has an ETag
    And the answer body has 1000 bytes

  Scenario Outline: A byte range
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    When I request "/files/F1" with the range "<range>"
    Then the answer status is 206
    And the answer header "content-range" is "<content_range>"
    And the answer body has <length> bytes
    And the answer body is the file from byte <first> to byte <last>

    Examples:
      | range     | content_range    | length | first | last |
      | bytes=0-99 | bytes 0-99/1000  | 100    | 0     | 99   |
      | bytes=900- | bytes 900-999/1000 | 100  | 900   | 999  |
      | bytes=-50 | bytes 950-999/1000 | 50    | 950   | 999  |
      | bytes=990-5000 | bytes 990-999/1000 | 10 | 990   | 999  |

  Scenario Outline: A range that cannot be met
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    When I request "/files/F1" with the range "<range>"
    Then the answer status is 416
    And the answer header "content-range" is "bytes */1000"

    Examples:
      | range          |
      | bytes=1000-    |
      | bytes=2000-3000 |

  Scenario Outline: A range the app does not understand is ignored
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    When I request "/files/F1" with the range "<range>"
    Then the answer status is 200
    And the answer body has 1000 bytes

    Examples:
      | range             |
      | items=0-5         |
      | bytes=500-100     |
      | bytes=0-5,10-20   |
      | bytes=abc         |

  Scenario: A download is an attachment
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    When I request "/files/F1?download=true"
    Then the answer status is 200
    And the answer header "content-disposition" starts with "attachment; filename="

  Scenario: The ETag makes a repeat request cheap
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And I requested "/files/F1" and kept its ETag
    When I request "/files/F1" with the kept ETag
    Then the answer status is 304
    And the answer body has 0 bytes

  Scenario: A changed file has another ETag
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And I requested "/files/F1" and kept its ETag
    And the file "F1" changed, now 1200 bytes
    When I request "/files/F1" with the kept ETag
    Then the answer status is 200
    And the answer body has 1200 bytes

  Scenario: An unknown file is not found
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And shelf does not know the file "NOPE"
    When I request "/files/NOPE"
    Then the answer status is 404

  Scenario: A path outside the library is refused
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And shelf resolves the file "F2" to the path "/etc/hosts"
    When I request "/files/F2"
    Then the answer status is 404

  Scenario: A file that is gone from the disk is not found
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And shelf resolves the file "F3" to the path "missing.pdf" in the library
    When I request "/files/F3"
    Then the answer status is 404

  Scenario: A cover with a repeat request
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And a cover for the work "W1" of 300 bytes
    When I request "/works/W1/cover"
    Then the answer status is 200
    And the answer header "content-type" starts with "image/jpeg"
    And the answer has an ETag
    When I request "/works/W1/cover" with the kept ETag
    Then the answer status is 304

  Scenario: A work without a cover
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And shelf has no cover for the work "W2"
    When I request "/works/W2/cover"
    Then the answer status is 404

  Scenario: An image of an article
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    And an article image "fig/a.png" of 200 bytes for the file "F1"
    When I request "/files/F1/assets/fig/a.png"
    Then the answer status is 200
    And the answer header "content-type" starts with "image/png"
    And the answer body has 200 bytes

  Scenario: A name with .. is never passed on
    Given the app has no token
    And a library with the file "F1" of 1000 bytes, "book.pdf" of type "application/pdf"
    When I request "/files/F1/assets/..%2F..%2Fetc%2Fhosts"
    Then the answer status is 404

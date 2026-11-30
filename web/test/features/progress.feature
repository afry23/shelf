@F-APP-18 @F-RDR-4 @M25
Feature: The reading position when the page is left
  The reader hands the place to the server over the socket while a person reads. When the page is closed, the socket
  may be gone before the last place is sent, so the script posts it with a request that survives the page. The
  request needs the CSRF token of the page and, with a token set, the token.

  Scenario: The place is kept
    Given the app has no token
    And the sample works
    And shelf keeps the place "page=40" of the file "01J9Z3K0000000000000000002~es.pdf"
    When I post the place "page=40" of the file "01J9Z3K0000000000000000002~es.pdf"
    Then the answer status is 204

  Scenario: A place without text is refused
    Given the app has no token
    And the sample works
    When I post the place "" of the file "01J9Z3K0000000000000000002~es.pdf"
    Then the answer status is 400

  Scenario: Shelf does not know the file
    Given the app has no token
    And the sample works
    And shelf answers "files.progress" with the error "NotFound" and the message "no file matches 'x'"
    When I post the place "page=1" of the file "x"
    Then the answer status is 404

  Scenario: Shelf cannot be reached
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I post the place "page=1" of the file "x"
    Then the answer status is 503

  Scenario: A post without the CSRF token is refused
    Given the app has no token
    And the sample works
    When I post the place "page=40" of the file "01J9Z3K0000000000000000002~es.pdf" without the CSRF token
    Then the answer status is 403

  Scenario: A post needs the token of the app
    Given the app has the token "secret"
    And the sample works
    When I post the place "page=40" of the file "01J9Z3K0000000000000000002~es.pdf"
    Then the answer status is 401

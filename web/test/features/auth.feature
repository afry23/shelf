@F-APP-2 @M25
Feature: Access token
  With a token set, every page needs it. The token comes as ?token=, as a bearer header or through the login form,
  and a cookie keeps the session. Without a token (loopback only) the app is open.

  Scenario: A page without the token goes to the login form
    Given the app has the token "s3cret"
    When I open "/"
    Then I am sent to "/login"

  Scenario: The login form accepts the token
    Given the app has the token "s3cret"
    When I open "/login"
    And I sign in with the token "s3cret"
    Then I see the library page
    And a later visit of "/" needs no token

  Scenario: The login form refuses a wrong token
    Given the app has the token "s3cret"
    When I open "/login"
    And I sign in with the token "wrong"
    Then I see the text "Wrong token"
    And I am not signed in

  Scenario: ?token= signs in and the token leaves the address
    Given the app has the token "s3cret"
    When I open "/?token=s3cret"
    Then I am sent to "/"
    And a later visit of "/" needs no token

  Scenario: ?token= with a wrong value does not sign in
    Given the app has the token "s3cret"
    When I open "/?token=nope"
    Then I am sent to "/login"

  Scenario: A bearer header is accepted for a file request
    Given the app has the token "s3cret"
    When I request "/healthz" with the bearer token "s3cret"
    Then the answer status is 200

  Scenario Outline: A file request needs the token too
    Given the app has the token "s3cret"
    When I request "<path>" without a token
    Then the answer status is 401

    Examples:
      | path                  |
      | /files/F1             |
      | /works/W1/cover       |
      | /files/F1/assets/a.png |

  Scenario: The health check is open
    Given the app has the token "s3cret"
    When I request "/healthz" without a token
    Then the answer status is 200
    And the answer body is "ok"

  Scenario: Tokens are compared whatever their length
    Given the app has the token "s3cret"
    When I open "/login"
    And I sign in with the token "s3"
    Then I am not signed in

  Scenario: No token configured means no login
    Given the app has no token
    When I open "/"
    Then I see the library page

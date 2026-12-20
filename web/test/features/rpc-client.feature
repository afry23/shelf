@F-APP-4 @M25
Feature: Talking to shelf rpc
  The app keeps a pool of `shelf rpc` processes. A call goes to a free process, the answer is matched by its id,
  and a process that dies or hangs is replaced.

  Scenario: A call returns the result
    Given a pool of 1 rpc process
    And shelf answers "status" with {"protocol": 1, "version": "0.9.0", "works": 12, "files": 15}
    When I call "status"
    Then the call returns ok with "works" equal to 12

  Scenario Outline: An error answer keeps its kind
    Given a pool of 1 rpc process
    And shelf answers "works.get" with the error "<kind>" and the message "<message>"
    When I call "works.get" with {"id": "x"}
    Then the call returns the error <atom> with the message "<message>"

    Examples:
      | kind     | atom      | message         |
      | NotFound | not_found | no work matches |
      | Conflict | conflict  | already there   |
      | Failed   | failed    | catalog down    |
      | Invalid  | invalid   | bad parameter   |
      | Index    | index     | index locked    |

  Scenario: The parameters reach shelf
    Given a pool of 1 rpc process
    And shelf echoes the parameters of "works.get"
    When I call "works.get" with {"id": "01J9", "full": true}
    Then the call returns ok with "id" equal to "01J9"

  Scenario: A slow call times out and the process is replaced
    Given a pool of 1 rpc process with a timeout of 300 ms
    And shelf answers "search" after 2000 ms
    And shelf answers "status" with {"protocol": 1, "works": 1, "files": 1}
    When I call "search"
    Then the call returns the error timeout
    And a later call of "status" returns ok

  Scenario: A process that crashes is restarted
    Given a pool of 1 rpc process
    And shelf crashes on "works.patch"
    And shelf answers "status" with {"protocol": 1, "works": 1, "files": 1}
    When I call "works.patch"
    Then the call returns the error unavailable
    And a later call of "status" returns ok

  Scenario: A missing binary is an error and not a crash
    Given a pool of 1 rpc process with the binary "/no/such/shelf"
    When I call "status"
    Then the call returns the error unavailable

  Scenario: A protocol other than 1 is refused at the start
    Given a pool of 1 rpc process
    And shelf answers "status" with {"protocol": 2, "works": 1, "files": 1}
    When I call "works.browse"
    Then the call returns the error unavailable with a message containing "protocol"

  Scenario: Calls wait for a free process
    Given a pool of 1 rpc process
    And shelf answers "search" after 400 ms
    When I call "search" 3 times at once
    Then all 3 calls return ok

  Scenario: A big answer on one line
    Given a pool of 1 rpc process
    And shelf answers "works.browse" with a result of 2000000 characters
    When I call "works.browse"
    Then the call returns ok with a result of 2000000 characters

  @real_shelf
  Scenario: The real shelf answers (runs when SHELF_BINARY names a shelf binary)
    Given a pool of 1 rpc process on a new library made by the real shelf
    When I call "status"
    Then the call returns ok with "protocol" equal to 1
    When I call "works.browse" with {"limit": "5"}
    Then the call returns ok with "total" equal to 0
    When I call "stats.overview"
    Then the call returns ok with "total" equal to 0

  @real_shelf @F-REV-2
  Scenario: The real shelf knows the review methods (runs when SHELF_BINARY names a shelf binary)
    Given a pool of 1 rpc process on a new library made by the real shelf
    When I call "reviews.get" with {"id": "01J9Z3K0000000000000000099"}
    Then the call returns the error not_found

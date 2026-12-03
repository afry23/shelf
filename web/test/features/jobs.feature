@F-JOB-2 @M25
Feature: Long runs as jobs
  A reindex, a scan, an import, the embeddings, the covers or the install of the model takes minutes. The app starts
  such a run as a process of shelf, shows its progress, lets a person stop it, and keeps a short history. A reindex,
  a scan and an import change the whole index: while one runs, nothing else that writes is started.

  Scenario: A reindex reports its progress to the end
    Given shelf reindexes in the phases "discover" and "index" with 2 works
    When I start the job "reindex"
    Then the job ends as "done"
    And the job is in the phase "index" with 2 of 2 done
    And the result of the job has the number 2 as "works"
    And the progress was published in order "discover 0/2, discover 2/2, index 0/2, index 2/2"

  Scenario Outline: Every kind of job starts the command that belongs to it
    Given shelf answers every run with a line of its arguments
    When I start the job "<kind>"
    Then the job ends as "done"
    And the job has the message "args: <command> --json --progress ndjson --library"

    Examples:
      | kind             | command                    |
      | reindex          | reindex                    |
      | reindex_metadata | reindex --metadata-only    |
      | embeddings       | reindex --embeddings       |
      | scan             | scan                       |
      | covers           | covers                     |
      | model_install    | model install              |

  Scenario: An import needs a path on the server
    Given shelf answers every run with a line of its arguments
    When I start the job "import" without a path
    Then the job is refused as "invalid" with "import needs a path on the server"

  Scenario: An import takes the path and the options
    Given shelf answers every run with a line of its arguments
    When I start the job "import" for the path "/books/new" that moves the files as a "paper"
    Then the job ends as "done"
    And the job has the message "args: import --move --paper /books/new --json"

  Scenario: A run that fails
    Given shelf fails with the message "warning: cannot read x.pdf" and the exit code 1
    When I start the job "scan"
    Then the job ends as "failed"
    And the job has the message "warning: cannot read x.pdf"

  Scenario: A run that was interrupted is no success
    Given shelf answers an interrupted run
    When I start the job "scan"
    Then the job ends as "cancelled"

  Scenario: A running job is stopped
    Given shelf reindexes slowly and does not end by itself
    When I start the job "reindex"
    And the job runs
    And I cancel the job
    Then the job ends as "cancelled"

  Scenario: A job that ignores the stop is killed
    Given shelf reindexes slowly and does not end by itself, and ignores the stop
    And jobs are killed after 300 ms
    When I start the job "reindex"
    And the job runs
    And I cancel the job
    Then the job ends as "cancelled"

  Scenario: A job is stopped where no program "kill" is installed
    Given shelf reindexes slowly and does not end by itself
    When I start the job "reindex"
    And the job runs
    And I cancel the job while no program "kill" is on the PATH
    Then the job ends as "cancelled"

  Scenario: A job whose process dies is no longer running
    Given shelf reindexes slowly and does not end by itself
    When I start the job "reindex"
    And the job runs
    And the process of the job dies
    Then the job ends as "failed"
    And the job has the message "the job ended unexpectedly"
    And cancelling the job is refused as "not_found"

  Scenario: The time left is estimated
    Given shelf reindexes slowly and does not end by itself
    When I start the job "reindex"
    And the job is in the phase "index" with 5 of 10 done
    Then the job has an estimate of the time left

  Scenario: A reindex locks the others that change the index
    Given shelf reindexes slowly and does not end by itself
    And the sample works
    When I start the job "reindex"
    And the job runs
    Then starting the job "scan" is refused as "conflict" with "Reindex running"
    And starting the job "reindex" is refused as "conflict" with "Reindex is already running"
    And starting the job "import" with the path "/books" is refused as "conflict" with "Reindex running"
    And the rpc call "works.patch" is refused with "Reindex running"
    And the rpc call "works.get" is answered

  Scenario: The embeddings may run next to a reindex
    Given shelf reindexes slowly and does not end by itself
    When I start the job "reindex"
    And the job runs
    Then the job "embeddings" can be started

  Scenario: The lock ends with the job
    Given shelf reindexes slowly and does not end by itself
    And the sample works
    When I start the job "reindex"
    And the job runs
    And I cancel the job
    And the job ends as "cancelled"
    Then the rpc call "works.patch" is answered

  Scenario: The history keeps the newest jobs
    Given shelf answers every run with a line of its arguments
    And the history keeps 2 jobs
    When I start the job "scan"
    And the job ends as "done"
    And I start the job "covers"
    And the job ends as "done"
    And I start the job "reindex"
    And the job ends as "done"
    Then the history has the jobs "Reindex, Covers"

  @real_shelf
  Scenario: The real shelf reindexes an empty library (runs when SHELF_BINARY names a shelf binary)
    Given a new library made by the real shelf
    When I start the job "reindex"
    Then the job ends as "done"
    And the result of the job has the number 0 as "works"

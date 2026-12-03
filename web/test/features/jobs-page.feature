@F-JOB-3 @M25
Feature: The jobs page
  The jobs page lists the long runs of shelf, the running ones first: the phase, a progress bar, the time left and a
  button to stop. A run that ended shows its result or what went wrong. The header shows how many jobs run.

  Scenario: No jobs yet
    Given the app has no token
    And fake jobs
    When I open "/jobs"
    Then the heading "Jobs" is shown
    And the page shows the text "No jobs yet"

  Scenario: A running job shows its progress
    Given the app has no token
    And fake jobs
    And shelf reindexes slowly and does not end by itself
    And I opened "/jobs"
    When I start the job "reindex"
    Then soon the page shows the text "Reindex"
    And soon the page shows the text "index: 5 of 10"
    And soon the page shows the text "Running"
    And the "Cancel Reindex" button is shown
    And the progress bar "Progress of Reindex" is at 5 of 10

  Scenario: The time left is shown
    Given the app has no token
    And fake jobs
    And shelf reindexes slowly and does not end by itself
    And I opened "/jobs"
    When I start the job "reindex"
    Then soon the page shows the text "left"

  Scenario: A job is cancelled from the page
    Given the app has no token
    And fake jobs
    And shelf reindexes slowly and does not end by itself
    And I opened "/jobs"
    When I start the job "reindex"
    And soon the page shows the text "index: 5 of 10"
    And I click the "Cancel Reindex" button
    Then soon the page shows the text "Cancelled"
    And the "Cancel Reindex" button is not shown

  Scenario: A job whose process died shows as failed
    Given the app has no token
    And fake jobs
    And shelf reindexes slowly and does not end by itself
    And I opened "/jobs"
    When I start the job "reindex"
    And soon the page shows the text "index: 5 of 10"
    And the process of the job dies
    Then soon the page shows the text "Failed"
    And the page shows the text "the job ended unexpectedly"
    And the "Cancel Reindex" button is not shown

  Scenario: A job that is done shows its result
    Given the app has no token
    And fake jobs
    And shelf reindexes in the phases "discover" and "index" with 2 works
    And I opened "/jobs"
    When I start the job "reindex"
    Then soon the page shows the text "Done"
    And the page shows the text "files 2, problems 0, works 2"
    And the "Cancel Reindex" button is not shown

  Scenario: A job that failed shows what shelf said
    Given the app has no token
    And fake jobs
    And shelf fails with the message "warning: cannot read x.pdf" and the exit code 1
    And I opened "/jobs"
    When I start the job "scan"
    Then soon the page shows the text "Failed (exit 1)"
    And the page shows the text "warning: cannot read x.pdf"

  Scenario: The jobs that ran are listed, the newest first
    Given the app has no token
    And fake jobs
    And shelf reindexes in the phases "discover" and "index" with 2 works
    And shelf answers every run with a line of its arguments
    And I opened "/jobs"
    When I start the job "scan"
    And soon the page shows the text "Done"
    And I start the job "reindex"
    Then soon the page lists 2 jobs
    And the first job is "Reindex"

  Scenario: The header shows how many jobs run
    Given the app has no token
    And fake jobs
    And shelf reindexes slowly and does not end by itself
    And I opened "/library"
    When I start the job "reindex"
    Then soon the page shows the text "1 running"
    When I cancel the running jobs
    Then soon the page does not show the text "1 running"

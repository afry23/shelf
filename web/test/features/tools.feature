@F-APP-15 @M25
Feature: Tools
  The tools page starts what the command line does: the long runs as jobs (reindex, scan, import, embeddings, covers,
  the install of the model), and the short ones at once (the trash, the cite keys, a BibTeX file). The notes of all
  works can be downloaded.

  Scenario Outline: A long run is started as a job
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    When I click the "<button>" button
    Then the page shows the text "Started <label>."
    And the job "<label>" was started

    Examples:
      | button                         | label                   |
      | Start Reindex                  | Reindex                 |
      | Start Reindex (metadata only)  | Reindex (metadata only) |
      | Start Embeddings               | Embeddings              |
      | Start Scan                     | Scan                    |
      | Start Covers                   | Covers                  |
      | Start Model install            | Model install           |

  Scenario: The jobs page is one click away
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    When I click the "Start Scan" button
    Then the link "Open the jobs" goes to "/jobs"

  Scenario: A job cannot start while another one locks the index
    Given the app has no token
    And fake jobs
    And shelf reindexes slowly and does not end by itself
    And I start the job "reindex"
    And I opened "/tools"
    When I click the "Start Scan" button
    Then an alert says "Reindex running"

  Scenario: An import takes a path on the server
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    When I import "/books/new" as a "paper" and move the files
    Then the page shows the text "Started Import."
    And the job "Import" was started with the arguments "import --move --paper /books/new"

  Scenario: An import without a path is refused
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    When I import "" as a "book" and keep the files
    Then an alert says "import needs a path on the server"

  Scenario: The model is installed from a folder
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    When I install the model from "/models/e5"
    Then the job "Model install" was started with the arguments "model install /models/e5"

  Scenario: The trash is measured
    Given the app has no token
    And fake jobs
    And shelf measures a trash of 3 files and 1048576 bytes
    When I open "/tools"
    Then the page shows the text "The trash holds 3 files (1.0 MB)."

  Scenario: An empty trash
    Given the app has no token
    And fake jobs
    And shelf measures a trash of 0 files and 0 bytes
    When I open "/tools"
    Then the page shows the text "The trash is empty."
    And the "Empty the trash" button is not shown

  Scenario: The trash is emptied after a second click
    Given the app has no token
    And fake jobs
    And shelf measures a trash of 3 files and 1048576 bytes
    And shelf empties a trash of 3 files and 1048576 bytes
    And I opened "/tools"
    When I click the "Empty the trash" button
    Then the "Confirm emptying the trash" button is shown
    When I click the "Confirm emptying the trash" button
    Then the page shows the text "Deleted 3 files (1.0 MB) for good."

  Scenario: Emptying the trash can be called off
    Given the app has no token
    And fake jobs
    And shelf measures a trash of 3 files and 1048576 bytes
    And I opened "/tools"
    When I click the "Empty the trash" button
    And I click the "Cancel emptying the trash" button
    Then the "Empty the trash" button is shown

  Scenario: Cite keys are made for the works that have none
    Given the app has no token
    And fake jobs
    And shelf generates 2 cite keys
    And I opened "/tools"
    When I click the "Generate cite keys" button
    Then the page shows the text "Generated 2 cite keys."

  Scenario: No work lacks a cite key
    Given the app has no token
    And fake jobs
    And shelf generates 0 cite keys
    And I opened "/tools"
    When I click the "Generate cite keys" button
    Then the page shows the text "No works without a cite key."

  Scenario: A BibTeX file is shown before it is applied
    Given the app has no token
    And fake jobs
    And shelf matches 1 of 2 entries of a BibTeX file
    And I opened "/tools"
    When I choose the BibTeX file "refs.bib" with the content "@book{kp2019}"
    And I preview the BibTeX file
    Then the page shows the text "1 of 2 entries matched"
    And the page shows the text "+ doi: 10.1000/kp"
    And the page shows the text "no work matches the title"
    And the link "Kubernetes Patterns" goes to "/works/01J9Z3K0000000000000000001"
    And the "Apply the BibTeX file" button is shown

  Scenario: A BibTeX file is applied
    Given the app has no token
    And fake jobs
    And shelf matches 1 of 2 entries of a BibTeX file
    And I opened "/tools"
    When I choose the BibTeX file "refs.bib" with the content "@book{kp2019}"
    And I preview the BibTeX file
    And I click the "Apply the BibTeX file" button
    Then the page shows the text "Changed 1 work."

  Scenario: Without a file there is nothing to preview
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    When I preview the BibTeX file
    Then an alert says "Choose a file first."

  Scenario: Only a BibTeX file is taken
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    When I choose the BibTeX file "notes.txt" with the content "x"
    And I preview the BibTeX file
    Then an alert says "notes.txt is not a BibTeX file"

  Scenario: Shelf cannot read the BibTeX file
    Given the app has no token
    And fake jobs
    And shelf refuses the BibTeX file with "no BibTeX entries found in refs.bib"
    And I opened "/tools"
    When I choose the BibTeX file "refs.bib" with the content "nothing"
    And I preview the BibTeX file
    Then an alert says "no BibTeX entries found in refs.bib"

  Scenario: The notes of all works are one download
    Given the app has no token
    And the sample works
    And shelf exports the notes of 1 work as "notes.md" with the text "# Notes"
    When I request "/tools/notes-export?format=markdown"
    Then the answer status is 200
    And the answer header "content-disposition" starts with "attachment; filename="
    And the answer body is "# Notes"

  Scenario: The notes of several works are a zip
    Given the app has no token
    And the sample works
    And shelf exports the notes of 2 works as "notes.md" with the text "# Notes"
    When I request "/tools/notes-export?format=markdown"
    Then the answer status is 200
    And the answer header "content-type" starts with "application/zip"
    And the answer body starts with "PK"

  Scenario: There are no notes to export
    Given the app has no token
    And the sample works
    And shelf exports the notes of 0 works as "notes.md" with the text "x"
    When I request "/tools/notes-export?format=markdown"
    Then the answer status is 404

  Scenario: The notes page links to the download
    Given the app has no token
    And fake jobs
    And I opened "/tools"
    Then the link "Download notes (Markdown)" goes to "/tools/notes-export?format=markdown"
    And the link "Download notes (Readwise CSV)" goes to "/tools/notes-export?format=readwise-csv"

  @real_shelf
  Scenario: The real shelf in an empty library (runs when SHELF_BINARY names a shelf binary)
    Given the app has no token
    And fake jobs
    And a new library made by the real shelf
    When I open "/tools"
    Then the page shows the text "The trash is empty."
    When I click the "Generate cite keys" button
    Then the page shows the text "No works without a cite key."

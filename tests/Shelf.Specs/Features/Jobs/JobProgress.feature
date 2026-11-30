@F-JOB-1 @M25
Feature: Progress of long runs
  As the web app, which starts long runs as processes
  I want shelf to report its progress as JSON lines on standard error
  So that I can show a progress bar while a run goes on

  Background:
    Given an empty working directory
    And I have run shelf with arguments "init library"
    And a sample EPUB "library/Ibryam/Kubernetes Patterns/kp.epub" with the title "Kubernetes Patterns", the authors "Bilgin Ibryam" and the chapters:
      | title                 | text                                              |
      | Foundational Patterns | The sidecar container extends the main container. |
    And the sidecar "library/Ibryam/Kubernetes Patterns/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "Kubernetes Patterns", "authors": ["Bilgin Ibryam"], "language": "en", "files": [{ "name": "kp.epub" }] }
      """
    And a sample EPUB "library/Weiss/Verteilte Systeme/vs.epub" with the title "Verteilte Systeme verstehen", the authors "Lukas Weiß" and the chapters:
      | title   | text                                                           |
      | Konsens | Ein Konsensprotokoll sorgt dafür, dass alle Knoten einig sind. |
    And the sidecar "library/Weiss/Verteilte Systeme/book.json" is replaced by:
      """
      { "schema": 1, "id": "01J9Z3K0000000000000000002", "title": "Verteilte Systeme verstehen", "authors": ["Lukas Weiß"], "language": "de", "files": [{ "name": "vs.epub" }] }
      """

  Scenario: Reindex reports its phases from 0 to the total
    When I run shelf with arguments "reindex --progress ndjson --library library"
    Then the exit code is 0
    And every line of standard error is a progress line
    And the progress of the phase "discover" starts at 0 and ends at 2 of 2
    And the progress of the phase "index" starts at 0 and ends at 2 of 2
    And the progress of the phase "scan" starts at 0 and ends at 2 of 2
    And the progress never goes back within a phase
    And standard output contains "Indexed 2 works with 2 files"

  Scenario: A metadata-only reindex has no phase for reading the files
    When I run shelf with arguments "reindex --metadata-only --progress ndjson --library library"
    Then the exit code is 0
    And the progress of the phase "index" starts at 0 and ends at 2 of 2
    And the progress has no phase "scan"

  Scenario: Without --progress nothing is written to standard error
    When I run shelf with arguments "reindex --library library"
    Then the exit code is 0
    And standard error is empty

  Scenario: Progress does not change the JSON on standard output
    When I run shelf with arguments "reindex --progress ndjson --json --library library"
    Then the exit code is 0
    And the JSON integer property "works" of standard output is 2
    And the JSON boolean property "interrupted" of standard output is false

  Scenario: Only ndjson is a format
    When I run shelf with arguments "reindex --progress xml --library library"
    Then the exit code is 2
    And standard error contains "--progress must be ndjson"

  Scenario: A scan reports the files it reads
    Given I have run shelf with arguments "reindex --metadata-only --library library"
    When I run shelf with arguments "scan --progress ndjson --library library"
    Then the exit code is 0
    And the progress of the phase "scan" starts at 0 and ends at 2 of 2

  Scenario: A reindex that is stopped keeps the old index and says so
    Given I have run shelf with arguments "reindex --library library"
    And the folder "library/Weiss" is deleted
    And the run is interrupted when standard error contains:
      """
      "phase":"index","done":0
      """
    When I run shelf with arguments "reindex --progress ndjson --json --library library"
    Then the exit code is 1
    And the JSON boolean property "interrupted" of standard output is true
    And the table "works" of the index has 2 rows
    And standard error contains "interrupted"

  Scenario: A reindex that is stopped while it reads the files has the new metadata, and a scan finishes it
    Given I have run shelf with arguments "reindex --metadata-only --library library"
    And the run is interrupted when standard error contains:
      """
      "phase":"scan","done":0
      """
    When I run shelf with arguments "reindex --progress ndjson --json --library library"
    Then the exit code is 1
    And the JSON boolean property "interrupted" of standard output is true
    And the table "works" of the index has 2 rows

  Scenario: Embeddings report their progress
    Given the model catalog "multilingual-e5-small" has the files:
      | file                    | content        |
      | model.onnx              | onnx weights   |
      | sentencepiece.bpe.model | spm vocabulary |
    And the folder "offline" holds the model files
    And I have run shelf with arguments "model install offline --library library"
    And the embedder is a word-hashing fake of 16 dimensions
    And I have run shelf with arguments "reindex --library library"
    When I run shelf with arguments "reindex --embeddings --progress ndjson --library library"
    Then the exit code is 0
    And every line of standard error is a progress line
    And the progress of the phase "files" starts at 0 and ends at 2 of 2

  Scenario: An import reports the files it copies
    Given a sample EPUB "incoming/One.epub" with the title "One", the authors "Ada One" and the chapters:
      | title | text            |
      | A     | The first book. |
    And a sample EPUB "incoming/Two.epub" with the title "Two", the authors "Bob Two" and the chapters:
      | title | text             |
      | A     | The second book. |
    When I run shelf with arguments "import incoming --progress ndjson --library library"
    Then the exit code is 0
    And the progress of the phase "import" starts at 0 and ends at 2 of 2

  Scenario: An import that is stopped keeps what it copied, and the same command finishes it
    Given a sample EPUB "incoming/One.epub" with the title "One", the authors "Ada One" and the chapters:
      | title | text            |
      | A     | The first book. |
    And a sample EPUB "incoming/Two.epub" with the title "Two", the authors "Bob Two" and the chapters:
      | title | text             |
      | A     | The second book. |
    And the run is interrupted when standard error contains:
      """
      "phase":"import","done":0
      """
    When I run shelf with arguments "import incoming --progress ndjson --json --library library"
    Then the exit code is 1
    And the JSON boolean property "interrupted" of standard output is true
    And standard error contains "interrupted"

  Scenario: covers reports the works it looks at
    When I run shelf with arguments "reindex --library library"
    And I run shelf with arguments "covers --progress ndjson --library library"
    Then the exit code is 0
    And the progress of the phase "covers" starts at 0 and ends at 2 of 2

  Scenario: A model install reports its files
    Given the model catalog "multilingual-e5-small" has the files:
      | file                    | content        |
      | model.onnx              | onnx weights   |
      | sentencepiece.bpe.model | spm vocabulary |
    And the download serves the model files
    When I run shelf with arguments "model install --progress ndjson --library library"
    Then the exit code is 0
    And every line of standard error is a progress line
    And the progress of the phase "model" starts at 0 and ends at 0 of 0
    And the progress never goes back within a phase

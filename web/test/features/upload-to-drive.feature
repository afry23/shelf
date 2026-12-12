@F-APP-27 @M30
Feature: Upload a file to Google Drive
  A person copies a file of a work into a folder of their Google Drive (or another cloud) with their own rclone.
  The buttons are only there when the app is set up for it.

  Scenario: Without the setup there is no button
    Given the app has no token
    And the sample works
    And Drive is not set up
    When I open "/works/01J9Z3K0000000000000000001?tab=files"
    Then the "Upload to Drive" button is not shown
    And the "Upload kp.epub to Drive" button is not shown

  Scenario Outline: The preferred book file is the EPUB, then the PDF, then any other
    Given the app has no token
    And the sample works
    And Drive is set up with the remote "gdrive:Books"
    And the work "01J9Z3K0000000000000000001" has only the files "<files>"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And I opened "/works/01J9Z3K0000000000000000001"
    When I upload with the "Upload to Drive" button
    Then the page shows the text "Uploaded <uploaded> to gdrive:Books/<uploaded>."

    Examples:
      | files          | uploaded |
      | a.pdf, b.epub  | b.epub   |
      | a.mobi, b.pdf  | b.pdf    |
      | a.mobi, b.azw3 | a.mobi   |

  Scenario Outline: Every file of a work can be uploaded from the files tab
    Given the app has no token
    And the sample works
    And Drive is set up with the remote "gdrive:Books"
    And the work "01J9Z3K0000000000000000001" has only the files "kp.epub, <file>"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I upload with the "Upload <file> to Drive" button
    Then the page shows the text "Uploaded <file> to gdrive:Books/<file>."

    Examples:
      | file    |
      | kp.pdf  |
      | kp.mobi |
      | kp.md   |

  Scenario Outline: The file keeps its place in the library under the folder of the remote
    Given the app has no token
    And the sample works
    And Drive is set up with the remote "<remote>"
    And the file of the work "01J9Z3K0000000000000000001" lies at "Ibryam, Bilgin/Kubernetes Patterns/kp.epub" in the library
    And I opened "/works/01J9Z3K0000000000000000001"
    When I upload with the "Upload to Drive" button
    Then rclone copies that file to "<destination>"

    Examples:
      | remote        | destination                                              |
      | gdrive:       | gdrive:Ibryam, Bilgin/Kubernetes Patterns/kp.epub        |
      | gdrive:Books  | gdrive:Books/Ibryam, Bilgin/Kubernetes Patterns/kp.epub  |
      | gdrive:Books/ | gdrive:Books/Ibryam, Bilgin/Kubernetes Patterns/kp.epub  |

  Scenario: A file outside the library is not uploaded
    Given the app has no token
    And the sample works
    And Drive is set up with the remote "gdrive:Books"
    And shelf resolves the file of the work "01J9Z3K0000000000000000001" to a path outside the library
    And I opened "/works/01J9Z3K0000000000000000001"
    When I upload with the "Upload to Drive" button
    Then an alert says "the file is outside the library"
    And rclone is not called

  Scenario: rclone is not installed
    Given the app has no token
    And the sample works
    And Drive is set up with the remote "gdrive:Books"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And rclone is not installed
    And I opened "/works/01J9Z3K0000000000000000001"
    When I upload with the "Upload to Drive" button
    Then an alert says "rclone was not found"

  Scenario: A failure of rclone is reported with its last line
    Given the app has no token
    And the sample works
    And Drive is set up with the remote "gdrive:Books"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And rclone fails with "didn't find section in config file"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I upload with the "Upload to Drive" button
    Then an alert says "The upload failed: didn't find section in config file"

  Scenario: The button waits while the file goes out
    Given the app has no token
    And the sample works
    And Drive is set up with the remote "gdrive:Books"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And rclone is slow
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Upload to Drive" button
    Then the "Upload to Drive" button is disabled
    And the page shows the text "Uploading…"

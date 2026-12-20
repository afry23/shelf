@F-APP-7 @M25
Feature: A book and its details
  The page of a book shows its details, lets a person set the reading status, rate it, tag it and edit the details,
  and holds the contents and the files in tabs. Every change goes through shelf. The open tab is in the address.

  Scenario: The details of a book
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000001"
    Then the heading "Kubernetes Patterns" is shown
    And the page shows the text "Reusable Elements"
    And the page shows the text "Bilgin Ibryam"
    And the page shows the text "Work ID"
    And the page shows the text "01J9Z3K0000000000000000001"
    And the page shows the text "2019"
    And the page shows the text "O'Reilly Media"
    And the page shows the text "Design patterns for containers"
    And the page shows the text "cloud/kubernetes"
    And the page shows the text "devops"

  Scenario: The cover is shown
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000002"
    Then the cover of the work shows "/works/01J9Z3K0000000000000000002/cover"

  Scenario: A book that is not in the library
    Given the app has no token
    And the sample works
    When I open "/works/NOPE"
    Then the page shows the text "This book is not in the library"

  Scenario Outline: Read opens the book in the format that suits a reader best
    Given the app has no token
    And the sample works
    When I open "/works/<id>"
    Then the link "<label>" goes to "<address>"
    And the page shows the text "<resume>"

    Examples:
      | id                         | label            | address                                        | resume  |
      | 01J9Z3K0000000000000000001 | Read             | /read/01J9Z3K0000000000000000001~kp.epub       | Read    |
      | 01J9Z3K0000000000000000002 | Continue reading | /read/01J9Z3K0000000000000000002~es.pdf        | Page 12 |

  Scenario: The reading status is set and kept
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000002"
    And the "Unread" button is pressed
    When I click the "Reading" button
    Then the "Reading" button is pressed
    And the "Unread" button is not pressed
    When I open "/works/01J9Z3K0000000000000000002"
    Then the "Reading" button is pressed

  Scenario: A rating is given, changed and kept
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000002"
    When I click the "4 stars" button
    Then the "4 stars" button is pressed
    When I open "/works/01J9Z3K0000000000000000002"
    Then the "4 stars" button is pressed
    When I click the "2 stars" button
    Then the "2 stars" button is pressed
    And the "4 stars" button is not pressed
    When I click the "2 stars" button
    Then the "2 stars" button is not pressed

  Scenario: A book is put on the reading list and taken off
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000002"
    When I click the "Add to reading list" button
    Then the "On the reading list" button is pressed
    When I click the "On the reading list" button
    Then the "Add to reading list" button is not pressed

  Scenario: A finished book cannot be put on the reading list
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000003"
    Then the "Add to reading list" button is disabled

  Scenario: A tag is added and removed
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I add the tag "to-read"
    Then the "Remove tag to-read" button is shown
    When I open "/works/01J9Z3K0000000000000000001"
    Then the "Remove tag to-read" button is shown
    When I click the "Remove tag to-read" button
    Then the "Remove tag to-read" button is not shown

  Scenario: A tag that is not valid is explained
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I add the tag "a//b"
    Then an alert says "tag 'a//b'"
    And the "Remove tag a//b" button is not shown

  Scenario: Tags of similar books are suggested
    Given the app has no token
    And the sample works
    And shelf suggests the tag "architektur/ddd" for the work "01J9Z3K0000000000000000001"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Add tag architektur/ddd" button
    Then the "Remove tag architektur/ddd" button is shown
    And the "Add tag architektur/ddd" button is not shown

  Scenario Outline: The tags of the library are offered while a tag is typed
    Given the app has no token
    And the sample works
    And the library has the tags "<known>"
    When I open "/works/01J9Z3K0000000000000000001"
    Then the field "Add a tag" offers the tags "<offered>"

    Examples:
      | known                                      | offered                |
      | cloud/kubernetes, devops, architektur/ddd  | architektur/ddd        |
      | cloud, cloud/kubernetes, cloud/azure       | cloud, cloud/azure     |
      | cloud/kubernetes, devops                   |                        |

  Scenario: A tag that was added is no longer offered
    Given the app has no token
    And the sample works
    And the library has the tags "cloud/kubernetes, devops, architektur/ddd"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I add the tag "architektur/ddd"
    Then the "Remove tag architektur/ddd" button is shown
    And the field "Add a tag" offers the tags ""

  Scenario Outline: A tag picked from the offered list is set at once
    Given the app has no token
    And the sample works
    And the library has the tags "cloud/kubernetes, devops, architektur/ddd"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I pick the tag "<tag>" from the list of the field "Add a tag"
    Then the "Remove tag <tag>" button is shown
    And the field "Add a tag" offers the tags ""

    Examples:
      | tag             |
      | architektur/ddd |

  Scenario: The details are edited
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Title" field with "Kubernetes in Depth"
    And I fill the "Year" field with "2024"
    And I save the details
    Then the heading "Kubernetes in Depth" is shown
    And the page shows the text "2024"
    When I open "/works/01J9Z3K0000000000000000001"
    Then the heading "Kubernetes in Depth" is shown

  Scenario: The cite key is edited with the other details
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Cite key" field with "ibryam2019"
    And I save the details
    Then the page shows the text "Cite key"
    And the page shows the text "ibryam2019"

  Scenario: A cite key is generated from author, year and title
    Given the app has no token
    And the sample works
    And shelf suggests the cite key "ibryam2019kubernetes" for the work "01J9Z3K0000000000000000001"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Title" field with "Changed"
    And I click the "Generate cite key" button
    Then the "Cite key" field has the value "ibryam2019kubernetes"
    And the "Title" field has the value "Changed"
    When I save the details
    Then the page shows the text "ibryam2019kubernetes"

  Scenario: A cite key that BibTeX cannot use is explained and nothing is lost
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Cite key" field with "ibryam 2019"
    And I save the details
    Then an alert says "cite key 'ibryam 2019' cannot be used by BibTeX"
    And the "Cite key" field has the value "ibryam 2019"

  Scenario: The authors are edited one to a line
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Authors (one to a line)" field with "Bilgin Ibryam\nRoland Huß"
    And I save the details
    Then the page shows the text "Bilgin Ibryam, Roland Huß"

  Scenario: A detail can be removed
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Subtitle" field with ""
    And I save the details
    Then the page does not show the text "Reusable Elements"

  Scenario: Editing can be cancelled
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Title" field with "Something else"
    And I click the "Cancel" button
    Then the heading "Kubernetes Patterns" is shown
    And the page does not show the text "Something else"

  Scenario: A value that shelf refuses is explained and nothing is lost
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Edit details" button
    And I fill the "Title" field with "Changed"
    And I fill the "Year" field with "abc"
    And I save the details
    Then an alert says "year 'abc' is not a number"
    And the "Title" field has the value "Changed"

  Scenario: The book opens on its description
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000001"
    Then the tab "Description" is selected
    And the page shows the text "Design patterns for containers"

  Scenario: The tabs are named after what they hold
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000001"
    Then the tabs are "Description, Contents, Files (1), Review, Links, Manage"

  Scenario: A book without a description or contents opens on its files
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000002"
    Then the tabs are "Files (1), Review, Links, Manage"
    And the tab "Files" is selected

  Scenario: The contents lead into the book
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Contents" tab
    Then the link "Foundational Patterns" goes to "/read/01J9Z3K0000000000000000001~kp.epub#cfi=epubcfi(/6/2!/4)"
    And the browser address contains "tab=contents"

  Scenario: Every file can be downloaded
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Files" tab
    Then the link "Download kp.epub" goes to "/files/01J9Z3K0000000000000000001~kp.epub?download=true"
    And the page shows the text "epub"

  Scenario: An address with a tab opens that tab
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000001?tab=files"
    Then the tab "Files" is selected

  Scenario: The facts of the book stay in view whichever tab is open
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Files" tab
    Then the page shows the text "Work ID"
    And the "Edit details" button is shown

  Scenario: The tab stays when the details change
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Reading" button
    Then the tab "Files" is selected

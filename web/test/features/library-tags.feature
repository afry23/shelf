@F-APP-23 @M26
Feature: The tags as folders beside the library
  A person who sorts books into nested tags sees them as folders, as in the notes app Bear. A folder shows the books
  in it and below it. Folders are opened, renamed and deleted where they are.

  Scenario: Only the top folders are shown at first
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the "Tag: architektur" button is shown
    And the "Tag: cloud" button is shown
    And the "Tag: devops" button is shown
    And the "Tag: cloud/azure" button is not shown

  Scenario Outline: A folder counts the books in it and below it
    Given the app has no token
    And a library of three sample books
    When I open "/library"
    Then the folder "<folder>" counts <count> books

    Examples:
      | folder      | count |
      | architektur | 2     |
      | cloud       | 2     |
      | devops      | 1     |

  Scenario: An opened folder shows its folders and is kept by the browser
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Open folder cloud" button
    Then the browser is told to store "shelf.openTags" as "cloud"
    And the "Tag: cloud/azure" button is shown
    And the "Tag: cloud/kubernetes" button is shown

  Scenario: A closed folder hides its folders
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Open folder cloud" button
    And I click the "Close folder cloud" button
    Then the "Tag: cloud/azure" button is not shown

  Scenario: The browser brings back the folders that were open
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When the browser kept the open folders "cloud"
    Then the "Tag: cloud/azure" button is shown

  Scenario Outline: A click on a folder shows its books
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Tag: <folder>" button
    Then the list "Books" has <count> items
    And the "Tag: <folder>" button is pressed

    Examples:
      | folder      | count |
      | architektur | 2     |
      | cloud       | 2     |
      | devops      | 1     |

  Scenario: Another folder takes the place of the first one
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Tag: cloud" button
    And I click the "Tag: devops" button
    Then the list "Books" has 1 items
    And the "Tag: cloud" button is not pressed

  Scenario: A second click on a folder shows every book again
    Given the app has no token
    And a library of three sample books
    And I opened "/library"
    When I click the "Tag: devops" button
    And I click the "Tag: devops" button
    Then the list "Books" has 3 items

  Scenario: The folders above the chosen one are open
    Given the app has no token
    And a library of three sample books
    When I open "/library?q=tag%3A%22cloud%2Fazure%22"
    Then the "Tag: cloud/azure" button is pressed
    And the list "Books" has 1 items

  Scenario: Untagged shows the books without a tag
    Given the app has no token
    And a library of the sample books and one without a tag
    And I opened "/library"
    When I click the "Untagged" button
    Then the list "Books" has 1 items
    And the first item of the list "Books" is "Filler Book 001"
    And the "Remove filter Untagged" button is shown

  Scenario: All books leaves the folder
    Given the app has no token
    And a library of three sample books
    And I opened "/library?q=tag%3Adevops"
    When I click the "All books" button
    Then the list "Books" has 3 items

  Scenario: A library without tags has no tree
    Given the app has no token
    And a library of 3 filler books
    When I open "/library"
    Then the "Untagged" button is not shown

  Scenario: Renaming a folder
    Given the app has no token
    And a library of three sample books
    And shelf renames "devops" to "ops" on 1 works
    And I opened "/library"
    When I click the "Actions for devops" button
    And I click the "Rename devops" button
    And I rename the folder to "ops"
    Then the page shows the text "Renamed devops to ops on 1 book."

  Scenario: Renaming onto a folder that exists offers to merge
    Given the app has no token
    And a library of three sample books
    And shelf answers "tags.rename" with the error "Conflict" and the message "the tag 'cloud' already exists; merge into it instead"
    And shelf merges "devops" into "cloud" on 1 works
    And I opened "/library"
    When I click the "Actions for devops" button
    And I click the "Rename devops" button
    And I rename the folder to "cloud"
    And I click the "Merge into cloud" button
    Then the page shows the text "Merged devops into cloud on 1 book."

  Scenario: A folder is deleted only after a second click
    Given the app has no token
    And a library of three sample books
    And shelf deletes "devops" on 1 works
    And I opened "/library"
    When I click the "Actions for devops" button
    And I click the "Delete devops" button
    Then the page shows the text "The books stay"
    When I click the "Confirm delete devops" button
    Then the page shows the text "Deleted devops from 1 book."

  Scenario: Deleting the chosen folder removes the filter
    Given the app has no token
    And a library of three sample books
    And shelf deletes "devops" on 1 works
    And I opened "/library?q=tag%3Adevops"
    When I click the "Actions for devops" button
    And I click the "Delete devops" button
    And I click the "Confirm delete devops" button
    Then the list "Books" has 3 items

@F-APP-10 @M25
Feature: The reading list and the tags
  The reading list shows the works to read, the oldest first. A work leaves it when a person marks it as read or
  takes it off. The tags page shows the tag tree and renames, merges or deletes a tag. Every change goes through shelf.

  Scenario: An empty reading list
    Given the app has no token
    And the sample works
    When I open "/reading-list"
    Then the heading "Reading list" is shown
    And the page shows the text "Your reading list is empty"

  Scenario: The reading list shows the works on it
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" is on the reading list
    And the work "01J9Z3K0000000000000000002" is on the reading list
    When I open "/reading-list"
    Then the list "Reading list" has 2 items
    And the page shows the text "2 works to read"
    And the link "Kubernetes Patterns" goes to "/works/01J9Z3K0000000000000000001"

  Scenario: Marking a work as read takes it off the list
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" is on the reading list
    And the work "01J9Z3K0000000000000000002" is on the reading list
    And I opened "/reading-list"
    When I click the "Mark as read: Kubernetes Patterns" button
    Then the list "Reading list" has 1 items
    And the page does not show the text "Mark as read: Kubernetes Patterns"

  Scenario: Removing a work takes it off the list
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" is on the reading list
    And I opened "/reading-list"
    When I click the "Remove from the reading list: Kubernetes Patterns" button
    Then the page shows the text "Your reading list is empty"

  Scenario: Shelf cannot be reached
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I open "/reading-list"
    Then an alert says "shelf is not reachable"

  Scenario: No tags yet
    Given the app has no token
    And an empty library
    And shelf answers "tags.list" with {"tags": 0, "roots": []}
    When I open "/tags"
    Then the heading "Tags" is shown
    And the page shows the text "No tags yet"

  Scenario: The tag tree
    Given the app has no token
    And the tag tree "cloud" with the child "cloud/kubernetes" and the tag "devops"
    When I open "/tags"
    Then the page shows the text "3 tags"
    And the link "kubernetes" goes to "/library?q=tag%3Acloud%2Fkubernetes"
    And the link "devops" goes to "/library?q=tag%3Adevops"

  Scenario: Renaming a tag
    Given the app has no token
    And the tag tree "cloud" with the child "cloud/kubernetes" and the tag "devops"
    And shelf renames "devops" to "ops" on 4 works
    And I opened "/tags"
    When I click the "Rename devops" button
    And I rename the tag to "ops"
    Then the page shows the text "Renamed devops to ops on 4 works."

  Scenario: Merging a tag
    Given the app has no token
    And the tag tree "cloud" with the child "cloud/kubernetes" and the tag "devops"
    And shelf merges "devops" into "cloud" on 2 works
    And I opened "/tags"
    When I click the "Merge devops" button
    And I merge the tag into "cloud"
    Then the page shows the text "Merged devops into cloud on 2 works."

  Scenario: A tag cannot be renamed to something shelf refuses
    Given the app has no token
    And the tag tree "cloud" with the child "cloud/kubernetes" and the tag "devops"
    And shelf answers "tags.rename" with the error "Invalid" and the message "tag 'a//b' is not valid"
    And I opened "/tags"
    When I click the "Rename devops" button
    And I rename the tag to "a//b"
    Then an alert says "tag 'a//b' is not valid"

  Scenario: Cancel closes the form
    Given the app has no token
    And the tag tree "cloud" with the child "cloud/kubernetes" and the tag "devops"
    And I opened "/tags"
    When I click the "Rename devops" button
    And I click the "Cancel" button
    Then the page does not show the text "New name"

  Scenario: A tag is deleted only after a second click
    Given the app has no token
    And the tag tree "cloud" with the child "cloud/kubernetes" and the tag "devops"
    And shelf deletes "devops" on 4 works
    And I opened "/tags"
    When I click the "Delete devops" button
    Then the page shows the text "The books stay"
    When I click the "Confirm delete devops" button
    Then the page shows the text "Deleted devops from 4 works."

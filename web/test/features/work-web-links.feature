@F-APP-30 @M33
Feature: Web links on the page of a work
  A person keeps the addresses that belong to a work in the tab "Links": the page of the publisher,
  the online version, a blog article the book refers to. An address opens in a new tab.

  Scenario: A work without web links says so
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    Then the page shows the text "No web links yet"

  Scenario: The web links of a work are shown with their notes and open in a new tab
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the web link "https://k8spatterns.io/blog/sidecar" with the note "blog article from chapter 3"
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    Then the list "Web links" has 1 items
    And the first item of the list "Web links" is "https://k8spatterns.io/blog/sidecar"
    And the link "https://k8spatterns.io/blog/sidecar" goes to "https://k8spatterns.io/blog/sidecar"
    And the link "https://k8spatterns.io/blog/sidecar" opens in a new tab
    And the note of the web link "https://k8spatterns.io/blog/sidecar" is "blog article from chapter 3"

  Scenario Outline: A web link is added, with or without a note
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    When I add the web link "<address>" with the note "<note>"
    Then the list "Web links" has 1 items
    And the first item of the list "Web links" is "<address>"
    And the note of the web link "<address>" is "<note>"

    Examples:
      | address                                      | note      |
      | https://www.oreilly.com/kubernetes-patterns  | publisher |
      | https://k8spatterns.io/                      |           |

  Scenario: Web links count in the name of the tab
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the web link "https://k8spatterns.io/" with the note ""
    And the work "01J9Z3K0000000000000000001" has the web link "https://www.oreilly.com/kubernetes-patterns" with the note ""
    When I open "/works/01J9Z3K0000000000000000001"
    Then the tabs are "Description, Contents, Files (1), Review, Links (2), Manage"

  Scenario: The note of a web link is changed and the web link is removed
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the web link "https://k8spatterns.io/" with the note "first"
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    When I change the note of the web link "https://k8spatterns.io/" to "the website"
    Then the note of the web link "https://k8spatterns.io/" is "the website"
    When I click the "Remove web link https://k8spatterns.io/" button
    Then the page shows the text "No web links yet"

  Scenario: An address that shelf refuses is not added and the reason is shown
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=links"
    When I add the web link "ftp://example.org/book" with the note ""
    Then an alert says "ftp://example.org/book is not a web address (http or https)"
    And the page shows the text "No web links yet"

@F-APP-28 @M31
Feature: A review of a book on its page
  The page of a book has the tab "Review": a field for Markdown text with a preview. "Save" stores the text through
  shelf; an empty text removes the review.

  Scenario: A book without a review shows an empty field
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has no review
    When I open "/works/01J9Z3K0000000000000000001?tab=review"
    Then the tab "Review" is selected
    And the review field is empty

  Scenario: The review is shown in the field and the preview
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the review "## Verdict\n\nA **clear** book."
    When I open "/works/01J9Z3K0000000000000000001?tab=review"
    Then the review field contains "A **clear** book."
    And the review preview has a "h2" element with the text "Verdict"
    And the review preview has a "strong" element with the text "clear"

  Scenario Outline: The preview follows the text while it is typed
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has no review
    And I opened "/works/01J9Z3K0000000000000000001?tab=review"
    When I type the review "<text>"
    Then the review preview has a "<element>" element with the text "<shown>"

    Examples:
      | text           | element | shown   |
      | # Title        | h1      | Title   |
      | some *slanted* | em      | slanted |
      | a **loud** one | strong  | loud    |

  Scenario: Raw HTML in the text is not put in the page
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has no review
    And I opened "/works/01J9Z3K0000000000000000001?tab=review"
    When I type the review "<script>alert(1)</script>"
    Then the review preview has no "script" element

  Scenario: A review is saved
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has no review
    And I opened "/works/01J9Z3K0000000000000000001?tab=review"
    When I type the review "A clear book."
    And I save the review
    Then the page shows the text "Review saved"
    And shelf holds the review "A clear book." for the work "01J9Z3K0000000000000000001"

  Scenario: An empty text removes the review
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the review "A clear book."
    And I opened "/works/01J9Z3K0000000000000000001?tab=review"
    When I type the review ""
    And I save the review
    Then the page shows the text "Review removed"
    And shelf holds no review for the work "01J9Z3K0000000000000000001"

  Scenario: A refusal of shelf is shown
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has no review
    And shelf answers "reviews.save" with the error "Conflict" and the message "the file is in the library already"
    And I opened "/works/01J9Z3K0000000000000000001?tab=review"
    When I type the review "A clear book."
    And I save the review
    Then an alert says "the file is in the library already"

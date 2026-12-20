@F-APP-9 @M25
Feature: Files of a work, conversion and details from the internet
  A person adds a file to a book, replaces one, moves a file to another book or makes it a book of its own,
  deletes a file, makes an EPUB from a PDF, and loads details from the internet. Everything that removes
  something asks first, and shelf undo brings it back.

  Scenario: The files tab offers what can be done with a file
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000001?tab=files"
    Then the "Move kp.epub" button is shown
    And the "Delete kp.epub" button is shown
    And the link "Read kp.epub" goes to "/read/01J9Z3K0000000000000000001~kp.epub"

  Scenario: Deleting a file asks first
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the extra file "kp.pdf"
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Delete kp.pdf" button
    Then the page shows the text "Move kp.pdf to the trash?"
    When I click the "Cancel delete file" button
    Then the "Delete kp.pdf" button is shown

  Scenario: A deleted file goes to the trash
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the extra file "kp.pdf"
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Delete kp.pdf" button
    And I click the "Confirm delete file" button
    Then the page shows the text "Moved kp.pdf to the trash."
    And the tabs are "Description, Contents, Files (1), Review, Links, Manage"

  Scenario: Deleting the last file takes the book along and opens the library
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Delete kp.epub" button
    Then the page shows the text "It is the last file, so the book goes too"
    When I click the "Confirm delete file" button
    Then I am sent to "/library"

  Scenario: A file moves to another work
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And the work "01J9Z3K0000000000000000001" has the extra file "kp.pdf"
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Move kp.pdf" button
    And I search a work to move the file to for "event"
    And I click the "Move here Event Sourcing in Practice" button
    Then the page shows the text "Moved kp.pdf to Event Sourcing in Practice."
    And the tabs are "Description, Contents, Files (1), Review, Links, Manage"

  Scenario: The last file moves and the page follows it
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Move kp.epub" button
    And I search a work to move the file to for "event"
    And I click the "Move here Event Sourcing in Practice" button
    Then I am sent to "/works/01J9Z3K0000000000000000002"

  Scenario: A file becomes a work of its own
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the extra file "kp.pdf"
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Move kp.pdf" button
    And I click the "Make it a work of its own" button
    Then the page shows the text "Made kp.pdf a work of its own."

  Scenario: Nothing moves when the person cancels
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000001" has the extra file "kp.pdf"
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I click the "Move kp.pdf" button
    And I click the "Cancel move" button
    Then the "Move here" button is not shown
    And the "Delete kp.pdf" button is shown

  Scenario: A file is added to the work
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I choose the file "kp-2e.epub" with the content "second edition"
    And I add the file
    Then the page shows the text "Added kp-2e.epub."
    And the tabs are "Description, Contents, Files (2), Review, Links, Manage"

  Scenario: A new version replaces the old file
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I choose the file "kp-2e.epub" with the content "second edition"
    And I let it replace "kp.epub"
    And I add the file
    Then the page shows the text "Added kp-2e.epub and moved kp.epub to the trash."
    And the tabs are "Description, Contents, Files (1), Review, Links, Manage"

  Scenario: Adding without a file says so
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I add the file
    Then an alert says "Choose a file first."

  Scenario: A chosen file can be removed before it is added
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I choose the file "kp-2e.epub" with the content "second edition"
    And I click the "Remove kp-2e.epub" button
    And I add the file
    Then an alert says "Choose a file first."

  Scenario: A notes file joins the work as notes
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I choose the file "notes.txt" with the content "my notes"
    And I tick "This is a notes file"
    And I add the file
    Then the page shows the text "Added notes.txt."
    And the page shows the text "(notes file)"

  Scenario: An EPUB is made from a PDF
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000002?tab=files"
    When I click the "Convert to EPUB" button
    Then the page shows the text "Converted es.pdf to es.epub."
    And the "Convert to EPUB again" button is shown

  Scenario: Converting again replaces the EPUB
    Given the app has no token
    And the sample works
    And I opened "/works/01J9Z3K0000000000000000002?tab=files"
    When I click the "Convert to EPUB" button
    And I click the "Convert to EPUB again" button
    Then the page shows the text "Converted es.pdf to es.epub and moved the old es.epub to the trash."

  Scenario: A work without a PDF cannot be converted
    Given the app has no token
    And the sample works
    When I open "/works/01J9Z3K0000000000000000001?tab=files"
    Then the "Convert to EPUB" button is not shown

  Scenario: Details from the internet are previewed and taken over
    Given the app has no token
    And the sample works
    And shelf knows online details for the work "01J9Z3K0000000000000000001" that add the publisher "Example Press"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Load details from the internet" button
    Then the page shows the text "Details from openlibrary (matched by isbn)"
    And the page shows the text "Example Press"
    When I click the "Take over" button
    Then the page shows the text "Updated: publisher"

  Scenario: Several matching books ask which one is meant
    Given the app has no token
    And the sample works
    And shelf knows two online candidates for the work "01J9Z3K0000000000000000001"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Load details from the internet" button
    Then the page shows the text "2 books match. Which one is this?"
    When I click the "Use candidate 2" button
    Then the page shows the text "Details from openlibrary (matched by pick)"

  Scenario: Details that are already set can be overwritten
    Given the app has no token
    And the sample works
    And shelf knows online details for the work "01J9Z3K0000000000000000001" that add the publisher "Example Press"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Load details from the internet" button
    And I click the "Overwrite details that are already set" button
    Then the "Overwrite details that are already set" button is pressed
    And the page shows the text "Overwritten Press"

  Scenario: Loading details can be cancelled
    Given the app has no token
    And the sample works
    And shelf knows online details for the work "01J9Z3K0000000000000000001" that add the publisher "Example Press"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Load details from the internet" button
    And I click the "Cancel online details" button
    Then the "Load details from the internet" button is shown

  Scenario: A source that fails is explained
    Given the app has no token
    And the sample works
    And shelf answers "works.enrich" with the error "Failed" and the message "no source answered"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Load details from the internet" button
    Then an alert says "no source answered"

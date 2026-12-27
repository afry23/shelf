@F-APP-16 @M25
Feature: The reader and the notes
  A book opens in the reader at the place where the person stopped. The page of the reader holds the notes of the
  file: highlights, notes and bookmarks. The script in the browser draws the book and reports what a person does
  (the place, a new highlight, a bookmark, a passage to quote); the server keeps it through shelf.

  Scenario: An EPUB is handed to the script
    Given the app has no token
    And the sample works
    When I open "/read/01J9Z3K0000000000000000001~kp.epub"
    Then the heading "Kubernetes Patterns" is shown
    And the link "Back to the book" goes to "/works/01J9Z3K0000000000000000001"
    And the reader shows the format "epub" of the file "01J9Z3K0000000000000000001~kp.epub"
    And the reader loads "/files/01J9Z3K0000000000000000001~kp.epub"

  Scenario: The place where the person stopped is handed to the script
    Given the app has no token
    And the sample works
    When I open "/read/01J9Z3K0000000000000000002~es.pdf"
    Then the reader shows the format "pdf" of the file "01J9Z3K0000000000000000002~es.pdf"
    And the reader starts at "page=12"

  Scenario Outline: The reader takes the width of the window
    Given the app has no token
    And the sample works
    When I open "<address>"
    Then the page is as wide as the window

    Examples:
      | address                                 |
      | /read/01J9Z3K0000000000000000001~kp.epub |
      | /read/01J9Z3K0000000000000000002~es.pdf  |

  Scenario Outline: A file that is not in the library
    Given the app has no token
    And the sample works
    When I open "<address>"
    Then the page shows the text "This file is not in the library"

    Examples:
      | address                                 |
      | /read/01J9Z3K0000000000000000001~x.epub |
      | /read/NOPE~x.epub                       |
      | /read/nothing                           |

  Scenario: A format that has no reader
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000003" has the file "old.mobi"
    When I open "/read/01J9Z3K0000000000000000003~old.mobi"
    Then the page shows the text "This format has no reader"
    And the link "Download old.mobi" goes to "/files/01J9Z3K0000000000000000003~old.mobi?download=true"

  Scenario: An article is shown as a page
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000003" has the article "post.md" with the text:
      """
      Why queues
      ==========

      A **queue** smooths the load. ![chart](images/chart.png) ![tracker](https://evil.example/t.png)

      <script>alert(1)</script>
      """
    When I open "/read/01J9Z3K0000000000000000003~post.md"
    Then the article has the heading "Why queues"
    And the article shows "queue" in bold
    And the article shows the image "/files/01J9Z3K0000000000000000003~post.md/assets/chart.png"
    And the article has no image from "evil.example"
    And the article has no script

  @F-ART-8
  Scenario Outline: The Markdown of an article becomes the elements of a page
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000003" has the article "post.md" with the text:
      """
      Measured results
      ----------------
      (blank)
      - Unordered point
      (blank)
      1. Ordered point
      (blank)
      | Broker | Latency |
      |--------|---------|
      | Rabbit | 4 ms    |
      (blank)
      ```
      queue.publish(message)
      ```
      (blank)
      > Queues hide overload
      (blank)
      ![chart](images/chart.png)
      (blank)
      The icon ![icon](images/icon.png) stands in a sentence.
      """
    When I open "/read/01J9Z3K0000000000000000003~post.md"
    Then the article shows "<text>" as "<element>"

    Examples:
      | text                   | element    |
      | Measured results       | h2         |
      | Unordered point        | ul > li    |
      | Ordered point          | ol > li    |
      | Rabbit                 | table td   |
      | queue.publish(message) | pre > code |
      | Queues hide overload   | blockquote |

  @F-ART-8
  Scenario: The text of an article has a comfortable line, its page the width of the window
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000003" has the article "post.md" with the text:
      """
      Measured results
      ----------------
      (blank)
      - Unordered point
      (blank)
      1. Ordered point
      (blank)
      | Broker | Latency |
      |--------|---------|
      | Rabbit | 4 ms    |
      (blank)
      ```
      queue.publish(message)
      ```
      (blank)
      > Queues hide overload
      (blank)
      ![chart](images/chart.png)
      (blank)
      The icon ![icon](images/icon.png) stands in a sentence.
      """
    When I open "/read/01J9Z3K0000000000000000003~post.md"
    Then the page is as wide as the window
    And the article is set with the typography for long texts
    And the lines of the article are limited to the reading width

  @F-ART-8
  Scenario Outline: Tables, code and images use the whole width, an image in a sentence stays in the text
    Given the app has no token
    And the sample works
    And the work "01J9Z3K0000000000000000003" has the article "post.md" with the text:
      """
      Measured results
      ----------------
      (blank)
      - Unordered point
      (blank)
      1. Ordered point
      (blank)
      | Broker | Latency |
      |--------|---------|
      | Rabbit | 4 ms    |
      (blank)
      ```
      queue.publish(message)
      ```
      (blank)
      > Queues hide overload
      (blank)
      ![chart](images/chart.png)
      (blank)
      The icon ![icon](images/icon.png) stands in a sentence.
      """
    When I open "/read/01J9Z3K0000000000000000003~post.md"
    Then the article has <count> wide "<element>"

    Examples:
      | element                               | count |
      | div.article-table > table             | 1     |
      | pre                                   | 1     |
      | p.article-image > img[alt='chart']    | 1     |
      | p.article-image > img[alt='icon']     | 0     |

  Scenario: No notes yet
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has no notes
    When I open "/read/01J9Z3K0000000000000000001~kp.epub"
    Then the page shows the text "No highlights, notes or bookmarks yet."

  Scenario: The notes of the file
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "**Key** idea"
    And the file "01J9Z3K0000000000000000001~kp.epub" has a bookmark at "epubcfi(/6/6!/4/2)"
    And the file "01J9Z3K0000000000000000001~kp.epub" has the note "A note for the whole file"
    When I open "/read/01J9Z3K0000000000000000001~kp.epub"
    Then the list "Notes" has 3 items
    And the page shows the text "Sidecars extend containers"
    And the page shows the text "Section 3"
    And the page shows the text "A note for the whole file"
    And the note "Sidecars extend containers" shows "Key" in bold
    And the notes of the reader hold 3 annotations

  Scenario: A note for the file is added
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has no notes
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When I click the "Add a note for this file" button
    And I write the new note "Read again in spring"
    Then the page shows the text "Read again in spring"
    And the "Add a note for this file" button is shown

  Scenario: A note is edited
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When I click the "Edit note: Sidecars extend containers" button
    And I save the note "second"
    Then the page shows the text "second"
    And the page does not show the text "first"

  Scenario: A note can be taken away by saving it empty
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When I click the "Edit note: Sidecars extend containers" button
    And I save the note ""
    Then the "Add note: Sidecars extend containers" button is shown

  Scenario: Editing can be called off
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When I click the "Edit note: Sidecars extend containers" button
    And I click the "Cancel the note" button
    Then the "Edit note: Sidecars extend containers" button is shown

  Scenario: The color of a highlight is changed
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When I click the "Color pink: Sidecars extend containers" button
    Then the "Color pink: Sidecars extend containers" button is pressed
    And the "Color blue: Sidecars extend containers" button is not pressed

  Scenario Outline: Highlights, bookmarks and notes are deleted
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And the file "01J9Z3K0000000000000000001~kp.epub" has a bookmark at "epubcfi(/6/6!/4/2)"
    And the file "01J9Z3K0000000000000000001~kp.epub" has the note "A note for the whole file"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When I click the "<button>" button
    Then the list "Notes" has 2 items

    Examples:
      | button                                           |
      | Delete highlight: Sidecars extend containers     |
      | Delete bookmark: Section 3                       |
      | Delete note: A3                                  |

  Scenario: A highlight made in the script is kept
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has no notes
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When the script reports a highlight of "Pods share a network" at "epubcfi(/6/4!/4/2)" in "green"
    Then the page shows the text "Pods share a network"
    And the notes of the reader hold 1 annotations
    And the list "Notes" has 1 items

  Scenario: The same highlight twice is one
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has no notes
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When the script reports a highlight of "Pods share a network" at "epubcfi(/6/4!/4/2)" in "green"
    And the script reports a highlight of "Pods share a network" at "epubcfi(/6/4!/4/2)" in "green"
    Then the list "Notes" has 1 items

  Scenario: A bookmark is set and taken away
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has no notes
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When the script reports a bookmark at "epubcfi(/6/8!/4/2)"
    Then the page shows the text "Section 4"
    When the script reports a bookmark at "epubcfi(/6/8!/4/2)"
    Then the page does not show the text "Section 4"

  Scenario: Shelf refuses a highlight
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has no notes
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When the script reports a highlight of "Pods" at "epubcfi(/6/4!/4/2)" in "red"
    Then an alert says "color 'red' is not a color"

  Scenario: The place is kept
    Given the app has no token
    And the sample works
    And shelf keeps the place "page=40" of the file "01J9Z3K0000000000000000002~es.pdf"
    And I opened "/read/01J9Z3K0000000000000000002~es.pdf"
    When the script reports the place "page=40"
    Then the reader has kept the place "page=40"

  Scenario: A place that shelf does not keep is not claimed
    Given the app has no token
    And the sample works
    And I opened "/read/01J9Z3K0000000000000000002~es.pdf"
    When the script reports the place "page=41"
    Then the reader has not kept the place "page=41"

  Scenario: A passage is quoted
    Given the app has no token
    And the sample works
    And shelf quotes "Pods share a network" of the file "01J9Z3K0000000000000000001~kp.epub" as "> Pods share a network\n> (ibryam2019)"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When the script asks to quote "Pods share a network" at "epubcfi(/6/4!/4/2)"
    Then the script is told the quote "> Pods share a network\n> (ibryam2019)"

  Scenario: A passage cannot be quoted without a cite key
    Given the app has no token
    And the sample works
    And shelf answers "files.quote" with the error "Invalid" and the message "the work has no cite key"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When the script asks to quote "Pods" at "epubcfi(/6/4!/4/2)"
    Then the script is told the quote error "the work has no cite key"

  Scenario: A note leads the script to its place
    Given the app has no token
    And the sample works
    And the file "01J9Z3K0000000000000000001~kp.epub" has the highlight "Sidecars extend containers" at "epubcfi(/6/4!/4/2)" in "blue" with the note "first"
    And I opened "/read/01J9Z3K0000000000000000001~kp.epub"
    When I click the place of the note "Sidecars extend containers"
    Then the script is told to go to "epubcfi(/6/4!/4/2)"

  Scenario: Shelf cannot be reached
    Given the app has no token
    And a pool of rpc processes that cannot start
    When I open "/read/01J9Z3K0000000000000000001~kp.epub"
    Then an alert says "shelf is not reachable"

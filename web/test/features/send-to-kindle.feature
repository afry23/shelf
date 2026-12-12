@F-APP-25 @M28
Feature: Send a book to the Kindle
  A person sends the EPUB or PDF of a work by e-mail to their Kindle. The buttons are only there when the app is
  set up for it and the work has a file that Amazon takes.

  Scenario: Without the setup there is no button
    Given the app has no token
    And the sample works
    And Kindle is not set up
    When I open "/works/01J9Z3K0000000000000000001?tab=files"
    Then the "Send to Kindle" button is not shown
    And the "Send kp.epub to Kindle" button is not shown

  Scenario: The EPUB of a work is sent
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And I opened "/works/01J9Z3K0000000000000000001"
    When I send with the "Send to Kindle" button
    Then the mail is sent from "me@example.org" to "me@kindle.com"
    And the mail has the attachment "Kubernetes Patterns.epub" of type "application/epub+zip"
    And the page shows the text "Sent kp.epub to me@kindle.com."

  Scenario Outline: The preferred file of a work is the EPUB, then the PDF
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the work "01J9Z3K0000000000000000001" has only the files "<files>"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And I opened "/works/01J9Z3K0000000000000000001"
    When I send with the "Send to Kindle" button
    Then the page shows the text "Sent <sent> to me@kindle.com."

    Examples:
      | files              | sent   |
      | a.pdf, b.epub      | b.epub |
      | a.pdf              | a.pdf  |
      | a.mobi, b.pdf      | b.pdf  |

  Scenario: A certain file is sent from the files tab
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the work "01J9Z3K0000000000000000001" has only the files "kp.epub, kp.pdf"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And I opened "/works/01J9Z3K0000000000000000001?tab=files"
    When I send with the "Send kp.pdf to Kindle" button
    Then the mail has the attachment "Kubernetes Patterns.pdf" of type "application/pdf"
    And the page shows the text "Sent kp.pdf to me@kindle.com."

  Scenario Outline: A file that Amazon does not take has no button
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the work "01J9Z3K0000000000000000001" has only the files "<file>"
    When I open "/works/01J9Z3K0000000000000000001?tab=files"
    Then the "Send to Kindle" button is not shown
    And the "Send <file> to Kindle" button is not shown

    Examples:
      | file    |
      | kp.mobi |
      | kp.azw3 |
      | kp.md   |

  Scenario: A file over 50 MB is not sent
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And the library file "kp.epub" has 50000001 bytes
    And I opened "/works/01J9Z3K0000000000000000001"
    When I send with the "Send to Kindle" button
    Then an alert says "kp.epub is too large for Send to Kindle (50 MB at most)."
    And no mail is sent

  Scenario: A file outside the library is not sent
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And shelf resolves the file of the work "01J9Z3K0000000000000000001" to a path outside the library
    And I opened "/works/01J9Z3K0000000000000000001"
    When I send with the "Send to Kindle" button
    Then an alert says "the file is outside the library"
    And no mail is sent

  Scenario: The button waits while the mail goes out
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And the mail server is slow
    And I opened "/works/01J9Z3K0000000000000000001"
    When I click the "Send to Kindle" button
    Then the "Send to Kindle" button is disabled
    And the page shows the text "Sending…"

  Scenario: A mail server that refuses is reported
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And the mail server refuses with "552 message too big"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I send with the "Send to Kindle" button
    Then an alert says "The mail server did not take the message: 552 message too big"

  Scenario Outline: A connection that fails is reported in words
    Given the app has no token
    And the sample works
    And Kindle is set up with the address "me@kindle.com" and the sender "me@example.org"
    And the files of the work "01J9Z3K0000000000000000001" are in the library
    And the mail server fails with "<failure>"
    And I opened "/works/01J9Z3K0000000000000000001"
    When I send with the "Send to Kindle" button
    Then an alert says "The mail server did not take the message: <words>"

    Examples:
      | failure     | words                                                     |
      | login       | the login failed                                          |
      | certificate | the certificate of the server was not accepted            |
      | starttls    | the server does not offer what the settings ask for (tls) |
      | handshake   | the TLS connection failed                                 |
      | refused     | the server is not reachable (econnrefused)                |

  Scenario Outline: The connection to the mail server follows the security setting
    Given the app has no token
    And Kindle is set up with the security "<security>" on port <port>
    Then the mail connection uses ssl "<ssl>" and STARTTLS "<tls>"
    And the certificate of the mail server is <checked>

    Examples:
      | security | port | ssl   | tls    | checked     |
      | starttls | 587  | false | always | checked     |
      | tls      | 465  | true  | never  | checked     |
      | none     | 25   | false | never  | not checked |

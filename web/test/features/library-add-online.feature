@F-GRP-11 @F-APP-29 @M32
Feature: New works that are only online
  A person has books that exist only online, for example a Manning liveBook. They make a work of the web address and a
  title, without a file. The page of the work offers the address instead of a reader.

  Scenario: A work is made of a web address and a title
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I give the new work the web address "https://livebook.manning.com/book/grokking-algorithms"
    And I fill the new work with the title "Grokking Algorithms" and the author "Aditya Bhargava"
    And I create the work
    Then I am sent to "/works/NEW-grokking-algorithms"

  Scenario: The page of the work opens the address and has nothing to read
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I give the new work the web address "https://livebook.manning.com/book/grokking-algorithms"
    And I fill the new work with the title "Grokking Algorithms" and the author "Aditya Bhargava"
    And I create the work
    And I open "/works/NEW-grokking-algorithms"
    Then the heading "Grokking Algorithms" is shown
    And the link "Open online" goes to "https://livebook.manning.com/book/grokking-algorithms"
    And the page does not show the text "Continue reading"

  Scenario: A web address needs a title
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I give the new work the web address "https://livebook.manning.com/book/grokking-algorithms"
    And I create the work
    Then an alert says "a work without a file needs a title"

  Scenario: A file and a web address together are refused
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I choose the file for the new work "notes.pdf" with the content "%PDF-1.4"
    And I give the new work the web address "https://livebook.manning.com/book/grokking-algorithms"
    And I create the work
    Then an alert says "give a path or a url, not both"

  Scenario: Shelf refuses an address that is not a web address
    Given the app has no token
    And the sample works
    And the library lists the sample books
    And I opened "/library"
    When I click the "New work" button
    And I give the new work the web address "ftp://example.com/book"
    And I fill the new work with the title "Book" and the author ""
    And I create the work
    Then an alert says "ftp://example.com/book is not a web address"

@F-RDR-8 @M34
Feature: Turning the pages of an EPUB with keys and the mouse wheel
  A person turns the pages with Space, the arrow keys and the wheel. The rules are a module of the reader script
  without a page (assets/js/reader/turning.mjs), which these scenarios run in Node.js. A turn is "forward", "back"
  or "none"; with "none" the browser does what it always does.

  Scenario Outline: A key turns the page
    Given a book that runs "<direction>" and is read "<flow>"
    When I press "<key>" on the "text"
    Then the page turn is "<turn>"

    Examples:
      | key        | flow      | direction | turn    |
      | Space      | paginated | ltr       | forward |
      | ArrowRight | paginated | ltr       | forward |
      | ArrowDown  | paginated | ltr       | forward |
      | ArrowLeft  | paginated | ltr       | back    |
      | ArrowUp    | paginated | ltr       | back    |
      | Space      | paginated | rtl       | forward |
      | ArrowRight | paginated | rtl       | back    |
      | ArrowLeft  | paginated | rtl       | forward |
      | ArrowDown  | paginated | rtl       | forward |
      | Space      | scrolled  | ltr       | forward |
      | ArrowRight | scrolled  | ltr       | forward |
      | ArrowLeft  | scrolled  | ltr       | back    |
      | ArrowDown  | scrolled  | ltr       | none    |
      | ArrowUp    | scrolled  | ltr       | none    |
      | a          | paginated | ltr       | none    |
      | Enter      | paginated | ltr       | none    |

  Scenario Outline: A key that has another meaning does not turn the page
    Given a book that runs "ltr" and is read "paginated"
    When I press "<key>" on the "<target>"
    Then the page turn is "<turn>"

    Examples:
      | key              | target | turn    |
      | Space            | field  | none    |
      | ArrowLeft        | field  | none    |
      | Space            | button | none    |
      | ArrowRight       | button | forward |
      | Shift+ArrowRight | text   | none    |
      | Shift+Space      | text   | none    |
      | Ctrl+ArrowRight  | text   | none    |
      | Alt+ArrowLeft    | text   | none    |
      | Meta+ArrowLeft   | text   | none    |

  # An event is "deltaX,deltaY@milliseconds".
  Scenario Outline: A gesture of the wheel turns one page
    Given a book that runs "<direction>" and is read "<flow>"
    When the wheel reports "<events>" in "<unit>"
    Then the page turns are "<turns>"

    Examples:
      | events                              | unit   | flow      | direction | turns           |
      | 0,100@0                             | pixels | paginated | ltr       | forward         |
      | 0,-100@0                            | pixels | paginated | ltr       | back            |
      | 0,3@0                               | lines  | paginated | ltr       | forward         |
      | 0,1@0                               | pages  | paginated | ltr       | forward         |
      | 0,4@0                               | pixels | paginated | ltr       | none            |
      | 0,10@0 0,10@16 0,10@32 0,10@48      | pixels | paginated | ltr       | forward         |
      | 0,80@0 0,60@50 0,40@100 0,30@200    | pixels | paginated | ltr       | forward         |
      | 0,100@0 0,100@400                   | pixels | paginated | ltr       | forward forward |
      | 0,100@0 0,-100@400                  | pixels | paginated | ltr       | forward back    |
      | 0,20@0 0,20@400                     | pixels | paginated | ltr       | none            |
      | 100,5@0                             | pixels | paginated | ltr       | forward         |
      | -100,5@0                            | pixels | paginated | ltr       | back            |
      | 100,5@0                             | pixels | paginated | rtl       | back            |
      | 0,100@0                             | pixels | paginated | rtl       | forward         |
      | 0,100@0 0,100@400                   | pixels | scrolled  | ltr       | none            |

  Scenario: The wheel with Ctrl zooms and does not turn the page
    Given a book that runs "ltr" and is read "paginated"
    When the wheel reports "0,100@0 0,100@400" in "pixels" with Ctrl
    Then the page turns are "none"

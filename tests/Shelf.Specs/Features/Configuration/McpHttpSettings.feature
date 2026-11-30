@PRD-7.2 @M25
Feature: Settings of the MCP server over HTTP
  As a user of shelf
  I want to set the port, the address and the token of the MCP server over HTTP in the global config
  So that I do not have to repeat them on every start

  Scenario Outline: The MCP HTTP settings come from the global config
    Given the global config contains the line "<line>"
    When shelf resolves the settings
    Then the setting "<key>" is "<value>"

    Examples:
      | line                     | key       | value       |
      | # nothing                | mcp.port  | 8421        |
      | mcp.port = 9000          | mcp.port  | 9000        |
      | mcp.port = 0             | mcp.port  | 0           |
      | # nothing                | mcp.bind  | 127.0.0.1   |
      | mcp.bind = '192.168.1.5' | mcp.bind  | 192.168.1.5 |
      | # nothing                | mcp.token |             |
      | mcp.token = 'abc'        | mcp.token | abc         |
      | mcp.token = ''           | mcp.token |             |

  Scenario Outline: Invalid MCP HTTP settings are rejected with the key and the file
    Given the global config contains the line "<line>"
    When shelf resolves the settings
    Then resolving the settings fails with an error containing "<message>"

    Examples:
      | line             | message                                               |
      | mcp.port = -1    | global.toml: mcp.port: must be between 0 and 65535    |
      | mcp.port = 65536 | global.toml: mcp.port: must be between 0 and 65535    |
      | mcp.port = 'x'   | global.toml: mcp.port: expected integer, found string |
      | mcp.bind = ''    | global.toml: mcp.bind: must not be empty              |
      | mcp.bind = 3     | global.toml: mcp.bind: expected string, found integer |
      | mcp.token = 3    | global.toml: mcp.token: expected string, found integer |

  Scenario Outline: The per-library config cannot set the server, so that a token does not travel with a library folder
    Given the library config contains the line "<line>"
    When shelf resolves the settings
    Then there is the warning "library.toml: unknown key '<key>'"
    And the setting "<key>" is "<value>"

    Examples:
      | line              | key       | value     |
      | mcp.token = 'abc' | mcp.token |           |
      | mcp.port = 9000   | mcp.port  | 8421      |
      | mcp.bind = '::'   | mcp.bind  | 127.0.0.1 |

  Scenario Outline: The keys of the old web server have moved to the web app
    Given the global config contains the line "<line>"
    When shelf resolves the settings
    Then there is the warning "global.toml: '<key>' moved to the web app config (shelf serve is gone)"

    Examples:
      | line                | key           |
      | web.port = 9000     | web.port      |
      | web.bind = '::'     | web.bind      |
      | web.token = 'abc'   | web.token     |
      | web.page_size = 50  | web.page_size |

  Scenario: A web key in the per-library config gets the same warning
    Given the library config contains the line "web.token = 'abc'"
    When shelf resolves the settings
    Then there is the warning "library.toml: 'web.token' moved to the web app config (shelf serve is gone)"

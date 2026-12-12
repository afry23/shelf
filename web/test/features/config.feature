@F-APP-1 @M25
Feature: Web app configuration
  The web app reads its settings from a config.toml. Environment variables win over the file.
  A missing default file is fine; a wrong value stops the start with a message that names the key.

  Scenario: Defaults without a config file
    Given there is no config file
    When the config is loaded
    Then the config value "server.port" is "4000"
    And the config value "server.bind" is "127.0.0.1"
    And the config value "shelf.binary" is "/app/shelf"
    And the config value "shelf.library" is "/library"
    And the config value "rpc.pool_size" is "2"
    And the config value "rpc.timeout_ms" is "30000"
    And the config value "ui.page_size" is "20"
    And the config value "ui.page_sizes" is "[20, 40, 60, 80, 100]"
    And the config value "jobs.history" is "50"

  Scenario: Values from the config file
    Given a config file:
      """
      [server]
      port = 5000

      [ui]
      page_size = 40
      page_sizes = [10, 40, 80]

      [rpc]
      pool_size = 4
      """
    When the config is loaded
    Then the config value "server.port" is "5000"
    And the config value "ui.page_size" is "40"
    And the config value "ui.page_sizes" is "[10, 40, 80]"
    And the config value "rpc.pool_size" is "4"
    And the config value "rpc.timeout_ms" is "30000"

  Scenario Outline: An environment variable wins over the file
    Given a config file:
      """
      [server]
      port = 5000

      [ui]
      page_size = 40
      """
    And the environment variable "<variable>" is "<value>"
    When the config is loaded
    Then the config value "<key>" is "<expected>"

    Examples:
      | variable             | value       | key             | expected    |
      | SHELF_WEB_PORT       | 4100        | server.port     | 4100        |
      | SHELF_WEB_PAGE_SIZE  | 60          | ui.page_size    | 60          |
      | SHELF_BINARY         | /opt/shelf  | shelf.binary    | /opt/shelf  |
      | SHELF_LIBRARY        | /data/books | shelf.library   | /data/books |
      | SHELF_WEB_POOL_SIZE  | 3           | rpc.pool_size   | 3           |
      | SHELF_WEB_JOBS_HISTORY | 10        | jobs.history    | 10          |

  Scenario Outline: A wrong value is refused with the key in the message
    Given a config file:
      """
      [ui]
      page_size = 40
      page_sizes = [20, 40]

      [rpc]
      pool_size = 2
      """
    And the environment variable "<variable>" is "<value>"
    When the config is loaded
    Then loading fails with a message containing "<message>"

    Examples:
      | variable            | value | message                              |
      | SHELF_WEB_PAGE_SIZE | 30    | ui.page_size must be one of          |
      | SHELF_WEB_PAGE_SIZE | many  | ui.page_size must be a positive integer |
      | SHELF_WEB_POOL_SIZE | 0     | rpc.pool_size must be a positive integer |
      | SHELF_WEB_PORT      | 70000 | server.port must be between 1 and 65535 |

  Scenario: A file that is not TOML is refused
    Given a config file:
      """
      [server
      port = 
      """
    When the config is loaded
    Then loading fails with a message containing "config.toml"

  Scenario: A file named by SHELF_WEB_CONFIG must exist
    Given the environment variable "SHELF_WEB_CONFIG" names a file that does not exist
    When the config is loaded
    Then loading fails with a message containing "does not exist"

  Scenario Outline: A token is required unless the app listens on loopback only
    Given there is no config file
    And the environment variable "SHELF_WEB_BIND" is "<bind>"
    When the config is loaded
    Then <outcome>

    Examples:
      | bind        | outcome                                                  |
      | 127.0.0.1   | the config value "server.token" is ""                    |
      | ::1         | the config value "server.token" is ""                    |
      | localhost   | the config value "server.token" is ""                    |
      | 0.0.0.0     | loading fails with a message containing "server.token"   |
      | 192.168.1.5 | loading fails with a message containing "server.token"   |
      | not-an-ip   | loading fails with a message containing "server.bind"    |

  Scenario: A token makes a public bind valid
    Given a config file:
      """
      [server]
      bind = "0.0.0.0"
      token = "s3cret"
      """
    When the config is loaded
    Then the config value "server.bind" is "0.0.0.0"
    And the config value "server.token" is "s3cret"

  Scenario: The token can come from the environment
    Given a config file:
      """
      [server]
      bind = "0.0.0.0"
      """
    And the environment variable "SHELF_WEB_TOKEN" is "from-env"
    When the config is loaded
    Then the config value "server.token" is "from-env"

  Scenario: A production start needs a secret key base
    Given there is no config file
    When the config is loaded for production
    Then loading fails with a message containing "server.secret_key_base"

  Scenario: The secret key base can come from SECRET_KEY_BASE
    Given there is no config file
    And the environment variable "SECRET_KEY_BASE" is a text of 64 characters
    When the config is loaded for production
    Then the config has a secret key base

  Scenario: The public address of the app comes from the config file
    Given a config file:
      """
      [server]
      public_url = "https://shelf.home.lindien.de"
      """
    When the config is loaded
    Then the config value "server.public_url" is "https://shelf.home.lindien.de"

  Scenario: The public address can come from the environment
    Given there is no config file
    And the environment variable "SHELF_WEB_PUBLIC_URL" is "https://shelf.home.lindien.de"
    When the config is loaded
    Then the config value "server.public_url" is "https://shelf.home.lindien.de"

  Scenario: Without a public address there is none
    Given there is no config file
    When the config is loaded
    Then the config value "server.public_url" is ""

  Scenario Outline: A public address that is no address of a site is refused
    Given there is no config file
    And the environment variable "SHELF_WEB_PUBLIC_URL" is "<value>"
    When the config is loaded
    Then loading fails with a message containing "server.public_url"

    Examples:
      | value                        |
      | shelf.home.lindien.de        |
      | ftp://shelf.home.lindien.de  |
      | https://                     |
      | https://shelf.home/path      |
      | https://shelf.home/?q=1      |

  Scenario Outline: The public address gives the address of the endpoint and the origins that a socket may come from
    Given there is no config file
    And the environment variable "SHELF_WEB_PUBLIC_URL" is "<url>"
    When the config is loaded
    Then the endpoint address is the host "<host>", the scheme "<scheme>" and the port <port>
    And the origin that a socket may come from is "<origin>"

    Examples:
      | url                                | host                  | scheme | port | origin                              |
      | https://shelf.home.lindien.de      | shelf.home.lindien.de | https  | 443  | https://shelf.home.lindien.de       |
      | http://shelf.home.lindien.de       | shelf.home.lindien.de | http   | 80   | http://shelf.home.lindien.de        |
      | https://shelf.home.lindien.de:8443 | shelf.home.lindien.de | https  | 8443 | https://shelf.home.lindien.de:8443  |

  @F-APP-25 @M28
  Scenario: Send to Kindle is off until it is set up
    Given there is no config file
    When the config is loaded
    Then the config value "kindle.address" is ""
    And the config value "kindle.smtp_port" is "587"
    And the config value "kindle.smtp_security" is "starttls"

  @F-APP-25 @M28
  Scenario: Send to Kindle from the file and the environment
    Given a config file:
      """
      [kindle]
      address = "me@kindle.com"
      from = "me@example.org"
      smtp_host = "smtp.example.org"
      smtp_username = "me"
      """
    And the environment variable "SHELF_WEB_SMTP_PASSWORD" is "s3cret"
    And the environment variable "SHELF_WEB_SMTP_PORT" is "465"
    And the environment variable "SHELF_WEB_SMTP_SECURITY" is "tls"
    When the config is loaded
    Then the config value "kindle.address" is "me@kindle.com"
    And the config value "kindle.smtp_port" is "465"
    And the config value "kindle.smtp_security" is "tls"
    And the config value "kindle.smtp_password" is "s3cret"

  @F-APP-25 @M28
  Scenario Outline: A half or wrong setup of Send to Kindle is refused
    Given a config file:
      """
      [kindle]
      address = "me@kindle.com"
      from = "me@example.org"
      smtp_host = "smtp.example.org"
      """
    And the environment variable "<variable>" is "<value>"
    When the config is loaded
    Then loading fails with a message containing "<message>"

    Examples:
      | variable                 | value | message                                                   |
      | SHELF_WEB_SMTP_PORT      | 70000 | kindle.smtp_port must be between 1 and 65535              |
      | SHELF_WEB_SMTP_SECURITY  | ssl3  | kindle.smtp_security must be starttls, tls or none        |
      | SHELF_WEB_KINDLE_ADDRESS | me    | kindle.address must be an e-mail address                  |
      | SHELF_WEB_KINDLE_FROM    | me    | kindle.from must be an e-mail address                     |
      | SHELF_WEB_SMTP_USERNAME  | me    | kindle.smtp_username and kindle.smtp_password go together |

  @F-APP-25 @M28
  Scenario Outline: A setup with a key missing names it
    Given there is no config file
    And the environment variable "<variable>" is "<value>"
    When the config is loaded
    Then loading fails with a message containing "<message>"

    Examples:
      | variable                 | value            | message                        |
      | SHELF_WEB_KINDLE_ADDRESS | me@kindle.com    | kindle.from is required        |
      | SHELF_WEB_KINDLE_FROM    | me@example.org   | kindle.smtp_host is required   |
      | SHELF_WEB_SMTP_HOST      | smtp.example.org | kindle.address is required     |

  @F-APP-27 @M30
  Scenario: Upload to Drive is off until it is set up
    Given there is no config file
    When the config is loaded
    Then the config value "drive.remote" is ""

  @F-APP-27 @M30
  Scenario: The Drive folder from the config file
    Given a config file:
      """
      [drive]
      remote = "gdrive:Books"
      """
    When the config is loaded
    Then the config value "drive.remote" is "gdrive:Books"

  @F-APP-27 @M30
  Scenario: The Drive folder from the environment wins over the file
    Given a config file:
      """
      [drive]
      remote = "gdrive:Books"
      """
    And the environment variable "SHELF_WEB_DRIVE_REMOTE" is "other:Shelf"
    When the config is loaded
    Then the config value "drive.remote" is "other:Shelf"

  @F-APP-27 @M30
  Scenario Outline: A remote that rclone would take for something else is refused
    Given there is no config file
    And the environment variable "SHELF_WEB_DRIVE_REMOTE" is "<value>"
    When the config is loaded
    Then loading fails with a message containing "drive.remote"

    Examples:
      | value        |
      | Books        |
      | /data/books  |
      | --config:x   |

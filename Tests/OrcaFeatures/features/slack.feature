Feature: Slack drafts in the island

  Scenario: Slack drafts are counted apart from the other entries
    Given the inbox holds a slack entry "Reply to the provider"
    And the inbox holds a review entry "inarena#12"
    Then the island lists 1 slack item

  Scenario: Marking a draft as handled removes only that draft
    Given the inbox holds a slack entry "Reply to the provider"
    And the inbox holds a slack entry "Answer the front team"
    When I mark "Reply to the provider" as handled
    Then the island lists 1 slack item
    And the inbox file still holds 1 entry with their channel

  Scenario: No file yet means an empty inbox
    Given the inbox is missing
    Then the island lists 0 slack items

  Scenario: A thread draft opens the exact thread
    Given the inbox holds a slack entry "Answer in thread" in channel "C1" thread "1700000000.123456"
    Then opening "Answer in thread" in Slack goes to "https://ws.slack.com/archives/C1/p1700000000123456?thread_ts=1700000000.123456&cid=C1"

  Scenario: A channel draft opens the channel
    Given the inbox holds a slack entry "Answer in channel" in channel "C1" thread ""
    Then opening "Answer in channel" in Slack goes to "https://ws.slack.com/archives/C1"

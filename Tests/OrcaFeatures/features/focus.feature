Feature: A chip opens only what was notified

  Scenario: The agents feed hides agents that need nothing
    Given a claude agent "Busy" is working
    And a claude agent "Asking" is waiting
    And a codex agent "Failed" is done
    And its outcome is failure
    When Orca Island reads the inventory
    Then the agents feed shows 2 notified agents

  Scenario: A finished agent I have not read is counted unread but not listed as waiting
    Given a claude agent "Done" is done
    And its outcome is success
    And it is unread
    When Orca Island reads the inventory
    Then the island counts 1 unread conversation
    And the agents feed shows 0 notified agents

  Scenario: A finished agent I have read is not notified
    Given a claude agent "Done" is done
    And its outcome is success
    When Orca Island reads the inventory
    Then the agents feed shows 0 notified agents

  Scenario: Reading a conversation directly in Orca updates the Island badge and feed
    Given a codex agent "Report A" is done
    And its outcome is success
    And it is unread
    And a codex agent "Report B" is done
    And its outcome is success
    And it is unread
    When Orca Island reads the inventory
    Then the island counts 2 unread conversations
    And the agents feed shows 0 notified agents
    And the island counts 0 ordinary conversations
    When Orca marks "Report A" as read
    And Orca Island reads the inventory
    Then the island counts 1 unread conversation
    And the agents feed shows 0 notified agents
    And the island counts 1 ordinary conversation
    When Orca marks "Report B" as read
    And Orca Island reads the inventory
    Then the island counts 0 unread conversations
    And the agents feed shows 0 notified agents
    And the island counts 2 ordinary conversations
    When Orca marks "Report A" as unread
    And Orca Island reads the inventory
    Then the island counts 1 unread conversation
    And the agents feed shows 0 notified agents

  Scenario: Reading a pending approval does not resolve it
    Given a codex agent "Approval" is blocked
    And it is unread
    When Orca Island reads the inventory
    Then the island counts 1 unread conversation
    When Orca marks "Approval" as read
    And Orca Island reads the inventory
    Then the island counts 0 unread conversations
    And the agents feed shows 1 notified agent

  Scenario: The agents chip shows the icon of the agent that waits
    Given a claude agent "Busy" is working
    And a codex agent "Asking" is waiting
    When Orca Island reads the inventory
    Then the agents chip shows the codex icon

  Scenario: The most urgent agent gives its icon
    Given a claude agent "Question" is done
    And it is unread
    And its last message is "Which branch?"
    And a codex agent "Idle wait" is waiting
    When Orca Island reads the inventory
    Then the agents chip shows the claude icon

  Scenario: No agent waiting keeps the generic icon
    Given a claude agent "Busy" is working
    When Orca Island reads the inventory
    Then the agents chip shows the none icon

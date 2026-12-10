Feature: A chip opens only what was notified

  Scenario: The agents feed hides agents that need nothing
    Given a claude agent "Busy" is working
    And a claude agent "Asking" is waiting
    And a codex agent "Failed" is done
    And its outcome is failure
    When Orca Island reads the inventory
    Then the agents feed shows 2 notified agents

  Scenario: A finished agent I have not read is notified
    Given a claude agent "Done" is done
    And its outcome is success
    When Orca Island reads the inventory
    And the island has not read "Done"
    Then the agents feed shows 1 notified agent

  Scenario: A finished agent I have read is not notified
    Given a claude agent "Done" is done
    And its outcome is success
    When Orca Island reads the inventory
    Then the agents feed shows 0 notified agents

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

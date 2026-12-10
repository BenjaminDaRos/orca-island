Feature: Agents in the island

  Scenario: A Claude agent that ended its turn with a question needs me
    Given a claude agent "Migration" is done
    And it is unread
    And its last message is "Shall I run the migration on staging?"
    When Orca Island reads the inventory
    Then the agent "Migration" is "Needs Input"

  Scenario: A Claude agent that only reported does not need me
    Given a claude agent "Report" is done
    And it is unread
    And its last message is "All tests pass. Created using Anthropic Claude?"
    And its outcome is success
    When Orca Island reads the inventory
    Then the agent "Report" is "Completed"

  Scenario: A question I already read stays quiet
    Given a claude agent "Read" is done
    And its last message is "Want me to continue?"
    And its outcome is success
    When Orca Island reads the inventory
    Then the agent "Read" is "Completed"

  Scenario: Agents of every type are listed, not only Codex
    Given a codex agent "A" is working
    And a claude agent "B" is waiting
    And a cursor agent "C" is working
    When Orca Island reads the inventory
    Then the island lists 3 agents
    And the agent "B" is "Needs Attention"

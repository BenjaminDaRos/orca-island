Feature: Driving the island with the keyboard

  Scenario: The island opens on the first feed that has something
    Given the island holds 0 notified agents, 2 Slack drafts and 1 review
    Then the selection is on slack row 0

  Scenario: Down and up walk the rows and stop at the ends
    Given the island holds 3 notified agents, 0 Slack drafts and 0 reviews
    When I press down
    And I press down
    And I press down
    Then the selection is on agents row 2
    When I press up
    Then the selection is on agents row 1

  Scenario: Left and right switch feed and wrap around
    Given the island holds 1 notified agent, 1 Slack draft and 1 review
    When I press left
    Then the selection is on github row 0
    When I press right
    Then the selection is on agents row 0

  Scenario: Enter opens the selected row
    Given the island holds 0 notified agents, 3 Slack drafts and 0 reviews
    When I press down
    And I press enter
    Then slack row 1 is opened

  Scenario: Enter on an empty feed does nothing
    Given the island holds 0 notified agents, 0 Slack drafts and 0 reviews
    When I press enter
    Then nothing happens

  Scenario: Delete marks a draft as handled but never an agent
    Given the island holds 1 notified agent, 1 Slack draft and 0 reviews
    When I press delete
    Then nothing happens
    When I press right
    And I press delete
    Then slack row 0 is marked as handled

  Scenario: Escape folds the island
    Given the island holds 1 notified agent, 0 Slack drafts and 0 reviews
    When I press escape
    Then the island folds

  Scenario: Agents are walked in the order the list shows them
    Given a claude agent "Fails" is done
    And its outcome is failure
    And its last activity is 1000
    And a claude agent "Waits" is waiting
    And its last activity is 2000
    When Orca Island reads the inventory
    Then the agents are walked in the order "Waits, Fails"

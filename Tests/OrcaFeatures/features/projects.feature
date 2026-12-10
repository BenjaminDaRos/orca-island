Feature: Choosing which projects show in the island

  Scenario: Every project shows by default
    Given agents in the projects "inglory, inarena, inarena-hub, orca-island"
    When Orca Island hides no project
    Then the island shows the projects "inglory, inarena, inarena-hub, orca-island"

  Scenario: Hidden projects disappear and the others stay
    Given agents in the projects "inglory, inarena, inarena-hub, orca-island"
    When Orca Island hides the projects "inglory, inarena"
    Then the island shows the projects "inarena-hub, orca-island"

  Scenario: Hiding a project that has no agent changes nothing
    Given agents in the projects "inarena-hub"
    When Orca Island hides the projects "inglory"
    Then the island shows the projects "inarena-hub"

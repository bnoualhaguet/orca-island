Feature: Choosing the island screen

  Scenario: Automatic puts the island on the notch
    Given a MacBook screen "Built-in" with a notch and an external screen "LS34"
    Then the island sits on "Built-in"

  Scenario: Choosing the external screen moves the island there
    Given a MacBook screen "Built-in" with a notch and an external screen "LS34"
    And the island screen is set to "LS34"
    Then the island sits on "LS34"

  Scenario: An unplugged screen falls back to the notch
    Given a MacBook screen "Built-in" with a notch and an external screen "LS34"
    And the island screen is set to "Gone"
    Then the island sits on "Built-in"

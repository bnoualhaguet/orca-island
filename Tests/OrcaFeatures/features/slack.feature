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

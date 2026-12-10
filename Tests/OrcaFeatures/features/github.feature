Feature: GitHub reviews in the island

  Scenario: PR reviews are counted apart from Slack drafts
    Given the inbox holds a review entry "question: is the retry safe?" targeting "https://github.com/org/repo/pull/1"
    And the inbox holds a slack entry "Reply to the provider"
    Then the island lists 1 github item
    And the island lists 1 slack item

  Scenario: A review that points to a PR opens the page
    Given the inbox holds a review entry "blocking: missing test" targeting "https://github.com/org/repo/pull/2"
    Then opening "blocking: missing test" goes to a page

  Scenario: A review raised by an agent opens its worktree
    Given the inbox holds a review entry "question: which branch?" targeting "/Users/me/orca/workspaces/feature"
    Then opening "question: which branch?" goes to a worktree

  Scenario: Handling a review leaves the Slack draft alone
    Given the inbox holds a review entry "question: ok?" targeting "https://github.com/org/repo/pull/3"
    And the inbox holds a slack entry "Reply to the provider"
    When I mark "question: ok?" as handled
    Then the island lists 0 github items
    And the island lists 1 slack item

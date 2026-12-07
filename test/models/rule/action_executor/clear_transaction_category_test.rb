require "test_helper"

class Rule::ActionExecutor::ClearTransactionCategoryTest < ActiveSupport::TestCase
  include EntriesTestHelper

  setup do
    @family = families(:empty)
    @account = @family.accounts.create!(name: "Clear category test", balance: 1000, currency: "USD", accountable: Depository.new)
    @groceries = @family.categories.create!(name: "Groceries")
    @dining = @family.categories.create!(name: "Dining")
  end

  test "clears the category of matching transactions only" do
    matching = create_transaction(account: @account, name: "Whole Foods Market", category: @groceries).transaction
    other = create_transaction(account: @account, name: "Hardware store", category: @groceries).transaction

    clear_rule("Clear", "Whole Foods").apply

    assert_nil matching.reload.category
    assert_equal @groceries, other.reload.category
  end

  test "counts only the transactions it changed" do
    create_transaction(account: @account, name: "Whole Foods Market", category: @groceries)
    create_transaction(account: @account, name: "Whole Foods Market")

    assert_equal 1, clear_rule("Clear", "Whole Foods").apply
  end

  test "leaves a locked category unless locks are ignored" do
    transaction = create_transaction(account: @account, name: "Whole Foods Market", category: @groceries).transaction
    transaction.lock_attr!(:category_id)
    rule = clear_rule("Clear", "Whole Foods")

    rule.apply
    assert_equal @groceries, transaction.reload.category

    rule.apply(ignore_attribute_locks: true)
    assert_nil transaction.reload.category
  end

  test "a rule higher up that clears the category wins against one below that sets it" do
    transaction = create_transaction(account: @account, name: "Whole Foods Market", category: @groceries).transaction
    clear_rule("Top", "Whole Foods")
    set_rule("Bottom", "Whole Foods", @dining)

    run_active_rules

    assert_nil transaction.reload.category
  end

  test "a rule higher up that sets the category wins against one below that clears it" do
    transaction = create_transaction(account: @account, name: "Whole Foods Market").transaction
    set_rule("Top", "Whole Foods", @dining)
    clear_rule("Bottom", "Whole Foods")

    run_active_rules

    assert_equal @dining, transaction.reload.category
  end

  private
    def run_active_rules
      Rule::Runner.new(@family, rules: @family.rules.where(active: true), execution_type: "scheduled").run
    end

    def clear_rule(name, match)
      create_rule(name, match, Rule::Action.new(action_type: "clear_transaction_category"))
    end

    def set_rule(name, match, category)
      create_rule(name, match, Rule::Action.new(action_type: "set_transaction_category", value: category.id))
    end

    def create_rule(name, match, action)
      @family.rules.create!(
        name: name,
        resource_type: "transaction",
        active: true,
        conditions: [ Rule::Condition.new(condition_type: "transaction_name", operator: "like", value: match) ],
        actions: [ action ]
      )
    end
end

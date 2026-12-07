require "test_helper"

class Rule::ActionExecutor::MarkAsOneTimeTest < ActiveSupport::TestCase
  include EntriesTestHelper

  setup do
    @family = families(:empty)
    @account = @family.accounts.create!(name: "One-time rule test", balance: 1000, currency: "USD", accountable: Depository.new)
    @rule = @family.rules.create!(resource_type: "transaction", actions: [ Rule::Action.new(action_type: "mark_as_one_time") ])
    @action = @rule.actions.first
    @rule_scope = @account.transactions
  end

  test "is offered as a rule action with no value" do
    executor = @rule.registry.get_executor!("mark_as_one_time")

    assert_instance_of Rule::ActionExecutor::MarkAsOneTime, executor
    assert_equal "function", executor.type
    assert_includes @rule.action_executors.map(&:key), "mark_as_one_time"
  end

  test "marks standard expenses and income one-time" do
    expense = create_transaction(account: @account, amount: 900, name: "Hotel").transaction
    income = create_transaction(account: @account, amount: -500, name: "Bonus").transaction

    assert_equal 2, @action.apply(@rule_scope)

    assert expense.reload.one_time?
    assert income.reload.one_time?
  end

  test "records the rule as the source and leaves the kind unlocked" do
    txn = create_transaction(account: @account, name: "Hotel").transaction

    @action.apply(@rule_scope)

    txn.reload
    assert txn.data_enrichments.exists?(attribute_name: "kind", source: "rule")
    assert_not txn.locked?(:kind)
  end

  test "does not count a transaction that is already one-time" do
    create_transaction(account: @account, name: "Hotel", kind: "one_time")

    assert_equal 0, @action.apply(@rule_scope)
  end

  test "leaves transfer legs alone" do
    legs = Transaction::TRANSFER_KINDS.map do |kind|
      create_transaction(account: @account, name: "Leg #{kind}", kind: kind).transaction
    end

    assert_equal 0, @action.apply(@rule_scope)

    legs.each { |leg| assert_not leg.reload.one_time?, "#{leg.kind} leg was marked one-time" }
  end

  test "leaves split parts alone" do
    entry = create_transaction(account: @account, amount: 100, name: "Bundle")
    parts = entry.split!([
      { name: "Part A", amount: 60, category_id: nil },
      { name: "Part B", amount: 40, category_id: nil }
    ])

    assert_equal 0, @action.apply(@rule_scope.where(id: parts.map(&:entryable_id)))

    parts.each { |part| assert part.transaction.reload.standard? }
  end

  test "does not override a kind the user set" do
    txn = create_transaction(account: @account, name: "Hotel").transaction
    txn.lock_attr!(:kind)

    assert_equal 0, @action.apply(@rule_scope)
    assert txn.reload.standard?
  end

  test "overrides a kind the user set when ignore_attribute_locks" do
    txn = create_transaction(account: @account, name: "Hotel").transaction
    txn.lock_attr!(:kind)

    assert_equal 1, @action.apply(@rule_scope, ignore_attribute_locks: true)
    assert txn.reload.one_time?
  end

  test "a rule run marks only the transactions its conditions match" do
    hotel = create_transaction(account: @account, name: "Grand Hotel").transaction
    groceries = create_transaction(account: @account, name: "Groceries").transaction
    rule = @family.rules.create!(
      resource_type: "transaction",
      active: true,
      conditions: [ Rule::Condition.new(condition_type: "transaction_name", operator: "like", value: "Hotel") ],
      actions: [ Rule::Action.new(action_type: "mark_as_one_time") ]
    )

    runs = Rule::Runner.new(@family, rules: [ rule ], execution_type: "manual").run

    run = runs.find { |rule_run| rule_run.rule == rule }
    assert_equal "success", run.status
    assert_equal 1, run.transactions_modified
    assert hotel.reload.one_time?
    assert groceries.reload.standard?
  end
end

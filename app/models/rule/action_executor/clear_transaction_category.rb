class Rule::ActionExecutor::ClearTransactionCategory < Rule::ActionExecutor
  def label
    I18n.t("rules.action_executors.clear_transaction_category")
  end

  # Clearing the category sets it like any other value, so the rule highest in
  # the list wins against rules that set a category on the same transaction.
  def claimed_attributes
    [ :category_id ]
  end

  def execute(transaction_scope, value: nil, ignore_attribute_locks: false, rule_run: nil)
    scope = transaction_scope.where.not(category_id: nil)

    unless ignore_attribute_locks
      scope = scope.enrichable(:category_id)
    end

    count_modified_resources(scope) do |txn|
      txn.enrich_attribute(
        :category_id,
        nil,
        source: "rule",
        ignore_locks: ignore_attribute_locks
      )
    end
  end
end

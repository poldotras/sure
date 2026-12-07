# Marks the matches one-time: they stay in the history and in the Reports list
# of biggest expenses, but leave budget, income and spending totals. Only
# standard transactions change, as with the toggle on the transaction page: a
# transfer leg's kind belongs to its Transfer, and a split part's to its split.
class Rule::ActionExecutor::MarkAsOneTime < Rule::ActionExecutor
  def label
    I18n.t("rules.action_executors.mark_as_one_time")
  end

  def claimed_attributes
    [ :kind ]
  end

  def execute(transaction_scope, value: nil, ignore_attribute_locks: false, rule_run: nil)
    scope = transaction_scope.with_entry.where(kind: "standard", entries: { parent_entry_id: nil })

    unless ignore_attribute_locks
      scope = scope.enrichable(:kind)
    end

    count_modified_resources(scope) do |txn|
      # The kind is read again under a row lock, so a transfer confirmed or a
      # toggle saved since the scope was loaded is seen instead of overwritten.
      # lock! reloads the row, so enrich_attribute also sees a lock set since.
      Transaction.transaction do
        txn.lock!
        txn.standard? && txn.enrich_attribute(
          :kind,
          "one_time",
          source: "rule",
          ignore_locks: ignore_attribute_locks
        )
      end
    rescue ActiveRecord::RecordNotFound
      # Deleted between loading the scope and locking the row.
      false
    end
  end
end

# A yes/no condition on a flag the transaction either has or lacks. "Yes"
# matches the transactions that have it, "No" the rest. Subclasses say which
# transactions have it.
class Rule::ConditionFilter::TransactionFlag < Rule::ConditionFilter
  def type
    "select"
  end

  def options
    [
      [ I18n.t("rules.condition_filters.transaction_flag.yes"), "true" ],
      [ I18n.t("rules.condition_filters.transaction_flag.no"), "false" ]
    ]
  end

  def operators
    [ [ operator_label(:equal_to), "=" ] ]
  end

  def prepare(scope)
    scope.with_entry
  end

  def apply(scope, operator, value)
    raise UnsupportedOperatorError, "Unsupported operator: #{operator} for #{key}" unless operator == "="

    case value
    when "true" then scope.where(flagged)
    when "false" then scope.where.not(flagged)
    # A value the form never offers (an import, an API call) matches nothing,
    # rather than every transaction.
    else scope.none
    end
  end

  private
    # Conditions on the transactions that have the flag. Its columns are NOT
    # NULL, so where.not is its exact complement.
    def flagged
      raise NotImplementedError, "#{self.class.name} must implement #flagged"
    end
end

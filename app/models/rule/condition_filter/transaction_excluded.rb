class Rule::ConditionFilter::TransactionExcluded < Rule::ConditionFilter::TransactionFlag
  def label
    I18n.t("rules.condition_filters.transaction_excluded.label")
  end

  private
    def flagged
      { entries: { excluded: true } }
    end
end

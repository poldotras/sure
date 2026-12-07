class Rule::ConditionFilter::TransactionOneTime < Rule::ConditionFilter::TransactionFlag
  def label
    I18n.t("rules.condition_filters.transaction_one_time.label")
  end

  private
    def flagged
      { kind: "one_time" }
    end
end

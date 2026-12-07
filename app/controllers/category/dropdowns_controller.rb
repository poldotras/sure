class Category::DropdownsController < ApplicationController
  before_action :set_from_params
  helper_method :can_edit_entry?

  def show
    @categories = categories_scope.to_a.excluding(@selected_category).prepend(@selected_category).compact
    @recent_categories = Category.recently_used_for(family: Current.family, excluding: @selected_category).to_a
  end

  private
    def set_from_params
      if params[:category_id]
        @selected_category = categories_scope.find(params[:category_id])
      end

      if params[:transaction_id]
        @transaction = Current.family.transactions
          .joins(entry: :account)
          .merge(Account.accessible_by(Current.user))
          .find(params[:transaction_id])
      end
    end

    # Excluding a transaction and marking it one-time change the entry itself,
    # which TransactionsController#permitted_entry_params leaves to the owner
    # and full-control shares; an annotate-only share's change would be dropped.
    def can_edit_entry?
      @transaction.entry.account.permission_for(Current.user).in?(%i[owner full_control])
    end

    def categories_scope
      Current.family.categories.alphabetically
    end
end

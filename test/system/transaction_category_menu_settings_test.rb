require "application_system_test_case"

class TransactionCategoryMenuSettingsTest < ApplicationSystemTestCase
  include ActionView::RecordIdentifier
  include EntriesTestHelper

  setup do
    sign_in users(:family_admin)
    @entry = create_transaction(name: "Concert tickets", amount: 120, date: Date.current)
    page.current_window.resize_to(1280, 900)
  end

  test "marks a transaction one-time from the category menu without excluding it" do
    open_category_menu

    within "turbo-frame#category_dropdown" do
      check "One-time expense"
    end

    # The update re-renders the row with the one-time asterisk.
    assert_selector "##{dom_id(@entry)} [title^='One-time expense']"
    @entry.reload
    assert @entry.transaction.one_time?
    assert_not @entry.excluded?
  end

  test "excludes a transaction from the category menu without marking it one-time" do
    open_category_menu

    within "turbo-frame#category_dropdown" do
      check "Exclude"
    end

    # The update re-renders the row greyed out, as excluded rows are.
    assert_selector "##{dom_id(@entry)} .opacity-50.text-secondary"
    @entry.reload
    assert @entry.excluded?
    assert @entry.transaction.standard?
  end

  private
    def open_category_menu
      visit transactions_url

      within "##{dom_id(@entry.entryable, 'category_menu_desktop')}" do
        find("button", match: :first).click
      end
    end
end

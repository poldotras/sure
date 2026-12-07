require "test_helper"

class Category::DropdownsControllerTest < ActionDispatch::IntegrationTest
  include ActionView::RecordIdentifier
  include EntriesTestHelper

  setup do
    sign_in users(:family_admin)
    @transaction = transactions(:one)
    ensure_tailwind_build
  end

  test "shows a recent section for categories used recently" do
    recent = categories(:income)
    recent.update!(last_used_at: 1.day.ago)

    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    assert_select "[data-list-filter-target='recentSection']"
    assert_select "[data-list-filter-target='recentSection']", text: /#{Regexp.escape(recent.name)}/
  end

  test "recent and canonical rows for the same category have distinct DOM ids" do
    recent = categories(:income)
    recent.update!(last_used_at: 1.day.ago)

    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    assert_select "##{dom_id(recent, 'recent_category_option')}", count: 1
    assert_select "##{dom_id(recent, 'category_option')}", count: 1
  end

  test "excludes the currently selected category from the recent section" do
    selected = categories(:food_and_drink)
    selected.update!(last_used_at: 1.day.ago)

    get category_dropdown_url(category_id: selected.id, transaction_id: @transaction.id)

    assert_response :success
    assert_select "[data-list-filter-target='recentSection']", false
  end

  test "omits the recent section entirely when nothing has been used yet" do
    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    assert_select "[data-list-filter-target='recentSection']", false
  end

  test "renders a hidden create option wired to assign the new category to this transaction" do
    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    assert_select "[data-controller~='category-quick-create'][data-category-quick-create-create-url-value=?]", categories_path(format: :json)
    assert_select "button.hidden[data-category-quick-create-target='createButton']"
    assert_select "form[data-category-quick-create-target='assignForm'][action=?]", transaction_category_path(@transaction.entry) do
      assert_select "input[name='entry[entryable_attributes][id]'][value=?]", @transaction.id.to_s
      assert_select "input[name='entry[entryable_attributes][category_id]'][data-category-quick-create-target='categoryIdField']"
    end
  end

  test "passes existing category names so the create option hides on an exact match" do
    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    names_attr = css_select("[data-controller~='category-quick-create']").first["data-category-quick-create-existing-names-value"]
    assert_includes JSON.parse(names_attr), categories(:food_and_drink).name
  end

  test "offers only top-level categories as parents for a new subcategory" do
    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    assert_select "button.hidden[data-category-quick-create-target='createAsSubcategory']"
    assert_select "[data-category-quick-create-target='parentPicker']" do
      assert_select "button[data-parent-id=?]", categories(:food_and_drink).id
      assert_select "button[data-parent-id=?]", categories(:subcategory).id, count: 0
    end
  end

  test "does not offer creating a category on an account the user can only view" do
    sign_in users(:family_member)
    entry = create_transaction(account: accounts(:credit_card), name: "Read-only card spend")

    get category_dropdown_url(transaction_id: entry.entryable.id)

    assert_response :success
    assert_select "[data-category-quick-create-target='createButton']", count: 0
    assert_select "[data-category-quick-create-target='createAsSubcategory']", count: 0
    assert_select "[data-category-quick-create-target='parentPicker']", count: 0
  end

  test "does not render for a transaction on an account the member cannot access" do
    admin = users(:family_admin)
    private_account = admin.family.accounts.create!(name: "Admin Private Checking", owner: admin, balance: 0,
                                                    currency: "USD", accountable: Depository.new)
    private_entry = create_transaction(account: private_account, name: "Private")
    sign_in users(:family_member)

    get category_dropdown_url(transaction_id: private_entry.entryable.id)

    assert_response :not_found
  end

  test "offers excluding and marking one-time as separate settings" do
    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    excluded_id = dom_id(@transaction, :category_menu_excluded)
    one_time_id = dom_id(@transaction, :category_menu_one_time)

    assert_select "form[action=?]:has(##{excluded_id})", transaction_path(@transaction.entry) do
      assert_select "input[type=hidden][name='entry[excluded]'][value='0']"
      assert_select "input##{excluded_id}[type=checkbox][name='entry[excluded]'][value='1']:not([checked])"
      assert_select "label[for=?]", excluded_id, text: "Exclude"
      assert_select "input[name='entry[entryable_attributes][kind]']", count: 0
    end

    assert_select "form[action=?]:has(##{one_time_id})", transaction_path(@transaction.entry) do
      assert_select "input[type=hidden][name='entry[entryable_attributes][id]'][value=?]", @transaction.id.to_s
      assert_select "input[type=hidden][name='entry[entryable_attributes][kind]'][value='standard']"
      assert_select "input##{one_time_id}[type=checkbox][name='entry[entryable_attributes][kind]'][value='one_time']:not([checked])"
      assert_select "label[for=?]", one_time_id, text: "One-time expense"
      assert_select "input[name='entry[excluded]']", count: 0
    end
  end

  test "checks each setting from the transaction's own state" do
    @transaction.update!(kind: "one_time")

    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    assert_select "input##{dom_id(@transaction, :category_menu_one_time)}[checked]"
    assert_select "input##{dom_id(@transaction, :category_menu_excluded)}:not([checked])"
  end

  test "does not offer one-time for a transfer leg" do
    @transaction.update!(kind: "loan_payment")

    get category_dropdown_url(transaction_id: @transaction.id)

    assert_response :success
    assert_select "##{dom_id(@transaction, :category_menu_excluded)}"
    assert_select "##{dom_id(@transaction, :category_menu_one_time)}", count: 0
  end

  test "offers neither setting on a split parent and only exclude on its parts" do
    parent = create_transaction(amount: 100, name: "Split parent")
    part = parent.split!([ { name: "Part 1", amount: 60 }, { name: "Part 2", amount: 40 } ]).first

    get category_dropdown_url(transaction_id: parent.entryable.id)

    assert_response :success
    assert_select "##{dom_id(parent.entryable, :category_menu_excluded)}", count: 0
    assert_select "##{dom_id(parent.entryable, :category_menu_one_time)}", count: 0

    get category_dropdown_url(transaction_id: part.entryable.id)

    assert_response :success
    assert_select "##{dom_id(part.entryable, :category_menu_excluded)}"
    assert_select "##{dom_id(part.entryable, :category_menu_one_time)}", count: 0
  end

  test "does not offer the settings on an account the user can only view" do
    sign_in users(:family_member)
    entry = create_transaction(account: accounts(:credit_card), name: "Read-only card spend")

    get category_dropdown_url(transaction_id: entry.entryable.id)

    assert_response :success
    assert_select "##{dom_id(entry.entryable, :category_menu_excluded)}", count: 0
    assert_select "##{dom_id(entry.entryable, :category_menu_one_time)}", count: 0
  end
end

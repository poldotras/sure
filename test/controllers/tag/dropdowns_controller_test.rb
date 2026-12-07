require "test_helper"

class Tag::DropdownsControllerTest < ActionDispatch::IntegrationTest
  include ActionView::RecordIdentifier
  include EntriesTestHelper

  setup do
    sign_in users(:family_admin)
    @entry = entries(:transaction)
    @entry.entryable.update!(tag_ids: [ tags(:one).id ])
    ensure_tailwind_build
  end

  test "lists the family's tags and marks applied ones" do
    get tag_dropdown_url(entry_id: @entry.id)

    assert_response :success
    assert_select "##{dom_id(@entry, :tag_option)}_#{tags(:one).id}[aria-selected=true]"
    assert_select "##{dom_id(@entry, :tag_option)}_#{tags(:two).id}[aria-selected=false]"
  end

  test "does not load another family's transaction" do
    other_entry = entries(:transaction)
    sign_in users(:empty)

    get tag_dropdown_url(entry_id: other_entry.id)

    assert_response :not_found
  end

  test "renders a hidden create option wired to add the new tag to this transaction" do
    get tag_dropdown_url(entry_id: @entry.id)

    assert_response :success
    assert_select "[data-controller~='tag-quick-create'][data-tag-quick-create-create-url-value=?]", tags_path(format: :json)
    assert_select "button.hidden[data-tag-quick-create-target='createButton']"
    assert_select "form[data-tag-quick-create-target='applyForm'][action=?]", tags_transaction_path(@entry) do
      assert_select "input[name='add_tag_id'][data-tag-quick-create-target='tagIdField']"
    end
    # The apply stream prepends the new tag's row into this container.
    assert_select "##{dom_id(@entry, :tag_options)} ##{dom_id(@entry, :tag_option)}_#{tags(:one).id}"
  end

  test "does not offer creating a tag on an account the user can only view" do
    sign_in users(:family_member)
    entry = create_transaction(account: accounts(:credit_card), name: "Read-only card spend")

    get tag_dropdown_url(entry_id: entry.id)

    assert_response :success
    assert_select "[data-tag-quick-create-target='createButton']", count: 0
    assert_select "[data-tag-quick-create-target='applyForm']", count: 0
  end
end

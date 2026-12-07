require "application_system_test_case"

# The drawer opens over the transactions list, so tags picked or created in it
# must show in the transaction's row, and in the row's own tag picker, without
# a reload.
class TransactionDrawerTagsTest < ApplicationSystemTestCase
  setup do
    sign_in @user = users(:family_admin)
    @entry = entries(:transaction)
    @transaction = @entry.entryable
    @transaction.update!(tag_ids: [])

    visit transactions_url

    # The row's picker loads its list before the drawer changes the tags.
    open_row_tag_picker
    assert_selector "#{tag_option(tags(:three))}[aria-selected='false']"
    close_row_tag_picker
  end

  test "a tag picked in the drawer shows in the row and its picker" do
    open_drawer

    within "turbo-frame#drawer", visible: :all do
      open_drawer_tag_select
      find("[data-tag-select-target='option'][data-tag-id='#{tags(:three).id}']").click
    end

    assert_selector row_tag_summary, text: tags(:three).name
    assert_equal [ tags(:three).id ], @transaction.reload.tag_ids

    close_drawer
    open_row_tag_picker
    assert_selector "#{tag_option(tags(:three))}[aria-selected='true']"
  end

  test "a tag created in the drawer shows in the row and its picker" do
    open_drawer

    within "turbo-frame#drawer", visible: :all do
      open_drawer_tag_select
      find("[data-tag-select-target='search']").set("Holidays")
      find("[data-tag-select-target='createForm']").click
    end

    assert_selector row_tag_summary, text: "Holidays"
    new_tag = @user.family.tags.find_by!(name: "Holidays")
    assert_equal [ new_tag.id ], @transaction.reload.tag_ids

    close_drawer
    open_row_tag_picker
    assert_selector "#{tag_option(new_tag)}[aria-selected='true']"
  end

  private
    def row_tag_summary
      "##{dom_id(@transaction, "tag_summary_desktop")}"
    end

    def tag_option(tag)
      "##{dom_id(@entry, :tag_option)}_#{tag.id}"
    end

    # With no tags the trigger only shows on hover.
    def open_row_tag_picker
      find("##{dom_id(@entry)}").hover
      find(row_tag_summary).click
      assert_selector "turbo-frame#tag_dropdown #{tag_option(tags(:three))}"
    end

    def close_row_tag_picker
      find("#{tag_option(tags(:three))} button").send_keys(:escape)
      assert_no_selector "turbo-frame#tag_dropdown"
    end

    def open_drawer
      page.execute_script <<~JS
        document.querySelector("turbo-frame#drawer").src = "#{transaction_url(@entry)}"
      JS
      assert_selector "turbo-frame#drawer dialog[open] ##{dom_id(@entry, :header)}"
    end

    def open_drawer_tag_select
      find("summary", text: /details/i).click
      find("[data-controller='tag-select'] [data-tag-select-target='button']").click
    end

    def close_drawer
      find("turbo-frame#drawer dialog[open] button[data-action='DS--dialog#close']", match: :first).click
      assert_no_selector "turbo-frame#drawer dialog[open]"
    end
end

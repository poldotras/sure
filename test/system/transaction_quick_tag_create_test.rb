require "application_system_test_case"

class TransactionQuickTagCreateTest < ApplicationSystemTestCase
  include ActionView::RecordIdentifier
  include EntriesTestHelper

  setup do
    sign_in @user = users(:family_admin)
    @entry = create_transaction(name: "Quick tag target", date: Date.current)
    @summary_id = dom_id(@entry.entryable, "tag_summary_desktop")
    page.current_window.resize_to(1280, 900)
  end

  test "creates a new tag from the list's tag picker and applies it" do
    visit transactions_url
    open_tag_picker

    assert_difference "Tag.count", +1 do
      within "turbo-frame#tag_dropdown" do
        find("input[type='search']").fill_in with: "Quick Picker Tag"
        click_button 'Create "Quick Picker Tag"'
      end

      # The apply stream re-renders the row's tags with the new one.
      assert_selector "##{@summary_id}", text: "Quick Picker Tag"
    end

    tag = @user.family.tags.find_by!(name: "Quick Picker Tag")
    assert_equal [ tag.id ], @entry.entryable.reload.tag_ids

    # The picker stays open with the new tag checked on top and the search
    # cleared for the next one.
    within "turbo-frame#tag_dropdown" do
      assert_selector "##{dom_id(@entry, :tag_options)} > [role='option']:first-child[aria-selected='true']", text: "Quick Picker Tag"
      assert_equal "", find("input[type='search']").value
      assert_no_button 'Create "Quick Picker Tag"'
    end
  end

  test "creates the tag with Enter when the search matches no tag" do
    visit transactions_url
    open_tag_picker

    within "turbo-frame#tag_dropdown" do
      search = find("input[type='search']")
      search.fill_in with: "Enter Picker Tag"
      assert_button 'Create "Enter Picker Tag"'
      search.send_keys(:enter)
    end

    assert_selector "##{@summary_id}", text: "Enter Picker Tag"
    assert_equal [ "Enter Picker Tag" ], @entry.entryable.reload.tags.map(&:name)
  end

  test "hides the create option when the search exactly matches an existing tag" do
    existing = tags(:one)

    visit transactions_url
    open_tag_picker

    within "turbo-frame#tag_dropdown" do
      search = find("input[type='search']")
      search.fill_in with: "#{existing.name} plus"
      assert_button "Create \"#{existing.name} plus\""

      search.fill_in with: existing.name.upcase
      assert_no_button "Create \"#{existing.name.upcase}\""
    end
  end

  test "hides 'No tags found' while the create option is showing" do
    visit transactions_url
    open_tag_picker

    within "turbo-frame#tag_dropdown" do
      find("input[type='search']").fill_in with: "Nothing Matches This"
      assert_button 'Create "Nothing Matches This"'
      assert_no_text "No tags found"
    end
  end

  test "reports a failed apply after the tag was created and reuses the tag on retry" do
    visit transactions_url
    open_tag_picker
    assert_selector "turbo-frame#tag_dropdown input[type='search']"

    # Let the create request through but block the apply request in the
    # browser, so it fails at the network level with no response to act on.
    browser = page.driver.browser
    browser.execute_cdp("Network.enable")
    browser.execute_cdp("Network.setBlockedURLs", urls: [ "*/transactions/*/tags*" ])

    within "turbo-frame#tag_dropdown" do
      find("input[type='search']").fill_in with: "Created But Not Applied"
      click_button 'Create "Created But Not Applied"'
      assert_selector "[data-tag-quick-create-target='error']", text: "couldn't apply it"
    end

    assert @user.family.tags.exists?(name: "Created But Not Applied")
    assert_empty @entry.entryable.reload.tags

    # Retrying applies the tag created the first time instead of posting a
    # duplicate.
    browser.execute_cdp("Network.setBlockedURLs", urls: [])
    within "turbo-frame#tag_dropdown" do
      click_button 'Create "Created But Not Applied"'
    end

    assert_selector "##{@summary_id}", text: "Created But Not Applied"
    assert_equal 1, @user.family.tags.where(name: "Created But Not Applied").count
    assert_equal [ "Created But Not Applied" ], @entry.entryable.reload.tags.map(&:name)
  ensure
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [])
  end

  private
    # An untagged row shows its tag button on hover only.
    def open_tag_picker
      find("##{dom_id(@entry)}").hover
      find("##{@summary_id}").click
    end
end

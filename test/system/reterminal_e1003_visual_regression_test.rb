# frozen_string_literal: true

require_relative "../system_test_helper"
require_relative "../support/visual_regression_helper"

class ReterminalE1003VisualRegressionTest < ApplicationSystemTestCase
  include VisualRegressionHelper

  CURRENT_TIME = "2026-03-19T08:00:00"

  def setup
    super
    Rails.cache.clear
    Device.destroy_all
    PendingDevice.destroy_all
  end

  test "renders the demo timeline for the reTerminal E1003 landscape layout" do
    device = create_device("landscape", "reterminal_landscape")

    # reTerminal E1003 landscape renders at swapped 1872x1414 dimensions.
    page.current_window.resize_to(1872, 1414)
    visit_preview(device)

    # Two door-open indicators consolidate into one grouped label, and the
    # descender-bearing labels ("Garage", "Laundry") must render un-clipped.
    assert_text "Front Door, Garage"
    assert_text "Laundry"
    assert_text "Soccer practice"
    assert_visual_match "reterminal_e1003_landscape"
  end

  # Checked by its measurements rather than a baseline image: no day may overflow
  # the panel, and events that don't fit must be counted.
  test "fits a week on the reTerminal E1003 portrait layout and counts the events it leaves out" do
    device = create_device("portrait", "reterminal")

    # reTerminal E1003 portrait renders at 1414x1872.
    page.current_window.resize_to(1414, 1872)
    visit_preview(device)

    assert_selector ".wk-day", count: 7
    assert_selector ".wk-curve", count: 7
    # Two door-open indicators consolidate into one grouped label.
    assert_text "Front Door, Garage"
    assert_text "Laundry"
    assert_text "Soccer practice"
    assert_text "Vacation"
    assert_no_selector ".wk-more"
    assert page.evaluate_script(WEEK_FITS)
    assert page.evaluate_script(<<~JS), "Each day's events should start level with its name"
      Array.from(document.querySelectorAll('.wk-day')).every(function(day) {
        var name = day.querySelector('.wk-name').getBoundingClientRect();
        var events = day.querySelector('.wk-events').getBoundingClientRect();
        return Math.abs(name.top - events.top) <= 1 && name.top - day.getBoundingClientRect().top <= 20;
      })
    JS

    page.current_window.resize_to(1414, 1640)
    assert_selector ".wk-more", text: /\+\d+ more/
    assert page.evaluate_script(WEEK_FITS)

    # A banner takes its space from the week rather than covering the last day.
    page.current_window.resize_to(1414, 1872)
    assert_no_selector ".wk-more"
    page.execute_script(<<~JS)
      document.body.insertAdjacentHTML('beforeend',
        '<div id="device-banner" style="position: fixed; bottom: 0; left: 0; right: 0; height: 160px;"></div>');
      window.dispatchEvent(new Event('resize'));
    JS
    assert page.evaluate_script(WEEK_FITS)
    assert page.evaluate_script(<<~JS), "The last day should end above the banner"
      document.querySelector('.wk-days').getBoundingClientRect().bottom <=
        document.getElementById('device-banner').getBoundingClientRect().top
    JS
  end

  WEEK_FITS = <<~JS
    (function() {
      var days = document.querySelector('.wk-days');
      return days.scrollHeight <= days.clientHeight;
    })()
  JS

  test "renders the two-day layout in landscape" do
    device = create_device("two_day_landscape", "two_day_landscape")

    page.current_window.resize_to(1872, 1414)
    visit_preview(device)

    assert_no_selector ".current-day-header"
    assert_selector ".two-day-col", count: 2
    assert_text "72° / 50°", count: 2
    assert page.evaluate_script(<<~JS), "Every two-day event list should fit inside its visible container"
      (function() {
        return Array.from(document.querySelectorAll('.two-day-events')).every(function(container) {
          return container.scrollHeight <= container.clientHeight + 1;
        });
      })()
    JS
    assert_visual_match "reterminal_e1003_two_day_landscape"
  end

  private

  def create_device(name, template)
    Device.create!(
      location: test_location,
      name: "reterminal_e1003_visual_#{name}_#{SecureRandom.hex(4)}",
      model: "reterminal_e1003",
      mac_address: "RT:#{SecureRandom.hex(5).scan(/../).join(":").upcase}",
      display_template: template,
      demo_mode_enabled: true,
      confirmed_at: Time.current,
      confirmation_code: nil
    )
  end

  def visit_preview(device)
    visit "/test_sign_in"
    visit "/accounts/#{device.account.id}/locations/#{device.location.id}/devices/#{device.id}/preview_frame?at=#{CURRENT_TIME}"
  end
end

# frozen_string_literal: true

require "test_helper"

class YearComponentTest < ActiveSupport::TestCase
  test "renders the year view with today's date and the events as data" do
    html = render_year(year_events: [
      {title: "Japan", start: "2026-11-12", end: "2026-11-21"},
      {"title" => "Vancouver", "start" => "2026-12-27", "end" => "2027-01-05"}
    ])

    assert_includes html, "year-view-page"
    assert_includes html, %(data-today="2026-11-07")
    events = JSON.parse(Nokogiri::HTML(html).at_css("#year-view")["data-events"])
    assert_equal [
      {"title" => "Japan", "start" => "2026-11-12", "end" => "2026-11-21"},
      {"title" => "Vancouver", "start" => "2026-12-27", "end" => "2027-01-05"}
    ], events
  end

  test "renders with no events" do
    html = render_year(year_events: nil)

    assert_equal [], JSON.parse(Nokogiri::HTML(html).at_css("#year-view")["data-events"])
  end

  test "lists the full moons of the 12 months, in the display's time zone" do
    pacific = full_moons(ActiveSupport::TimeZone["America/Los_Angeles"].local(2026, 12, 24, 8))
    utc = full_moons(ActiveSupport::TimeZone["UTC"].local(2026, 12, 24, 8))

    # Including one already past this month.
    assert_equal ["2026-12-23", "2027-01-22", "2027-11-13"], pacific.values_at(0, 1, -1)
    assert_equal ["2026-12-24", "2027-01-22", "2027-11-14"], utc.values_at(0, 1, -1)
    assert_equal 12, pacific.length
  end

  private

  def full_moons(current_time)
    JSON.parse(Nokogiri::HTML(render_year(year_events: nil, current_time: current_time)).at_css("#year-view")["data-full-moons"])
  end

  def render_year(year_events:, current_time: Time.zone.local(2026, 11, 7, 8, 0, 0))
    ApplicationController.render(
      Devices::YearComponent.new(view_object: {current_time: current_time, year_events: year_events}),
      layout: false
    )
  end
end

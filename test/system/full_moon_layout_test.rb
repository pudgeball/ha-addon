# frozen_string_literal: true

require_relative "../system_test_helper"

# Checks by measurement that a full moon never covers, or is covered by, what
# else is drawn on its day.
class FullMoonLayoutTest < ApplicationSystemTestCase
  ZONE = ActiveSupport::TimeZone["America/Los_Angeles"]
  FULL_MOON = Date.new(2027, 1, 22)

  def setup
    super
    Device.destroy_all
  end

  test "a full moon in the week clears the wind, rain and temperatures" do
    temperatures = {"F" => "72° / 50°", "C" => "-22° / -30°"}
    {"F" => ["Friday", "Tomorrow", "Wednesday"], "C" => ["Wednesday"]}.each do |unit, names|
      # With both units on, rain alone is already wider than the column on any day.
      winds = (unit == "C") ? [45, 105] : [nil, 45, 105]
      names.product(winds, [false, true]).each do |name, wind, rain|
        show_week(name: name, wind: wind, rain: rain, unit: unit, temperatures: temperatures[unit])
        label = "#{name}, #{unit}, wind #{wind.inspect}, rain #{rain}"

        moon = box(".full-moon")
        assert_equal [44, 44], moon.values_at("width", "height"), label
        column = box(".wk-day:first-child > div")
        parts = boxes(".wk-day:first-child .wk-note, .wk-day:first-child .wk-high, .wk-day:first-child .wk-low, .wk-day:first-child .wk-curve")
        assert_equal 3 + [wind, rain].count(&:present?), parts.length, label
        parts.each { |part| assert_operator part["right"], :<=, column["right"] + 0.5, "#{label}: #{part}" }
        assert_separate [moon] + parts, label
        assert page.evaluate_script("document.querySelector('.wk-days').scrollHeight <= document.querySelector('.wk-days').clientHeight"), label
      end
    end
  end

  test "full moons in the year stay below the events, on their own day" do
    busy = (0..11).flat_map do |month|
      first = Date.new(2026, 12, 1) >> month
      Array.new(3) { |i| {title: "Trip #{i + 1}", start: first.iso8601, end: first.end_of_month.iso8601} }
    end
    show_year(ZONE.local(2026, 12, 24, 8), busy)

    assert_equal %w[23 22 20 22 20 20 18 18 17 15 15 13], moon_days
    assert_equal 36, boxes(".yv-bars:not(.yv-inverted) .yv-bar").length, "Three events should still fit in a month"
    assert_empty boxes(".yv-more")
    assert_moons_clear
  end

  test "single days beside a full moon" do
    events = Array.new(3) { |i| {title: "Dinner #{i + 1}", start: "2027-01-22", end: "2027-01-22"} }
    show_year(ZONE.local(2027, 1, 22, 8), events)

    assert_equal "22", moon_days.first
    assert_equal 3, boxes(".yv-bars:not(.yv-inverted) .yv-single").length
    assert_moons_clear
  end

  test "a month's hidden events are counted beside a full moon, not over it" do
    # May 2026 has full moons on the 1st and the 31st.
    events = Array.new(5) { |i| {title: "Trip #{i + 1}", start: "2026-05-01", end: "2026-05-31"} }
    show_year(ZONE.local(2026, 5, 31, 8), events)

    assert_equal %w[1 31], moon_days.first(2)
    assert_equal "+2 more", page.evaluate_script("document.querySelector('.yv-more').textContent")
    assert_moons_clear
  end

  test "a month without a full moon" do
    show_year(ZONE.local(2018, 2, 10, 8), [{title: "Trip", start: "2018-02-05", end: "2018-02-20"}])

    assert_equal 0, page.evaluate_script("document.querySelector('.yv-month').querySelectorAll('.full-moon').length")
    assert_equal 12, moon_days.length
  end

  private

  def show_week(name:, wind:, rain:, unit:, temperatures:)
    event = lambda do |from, to, summary, **options|
      midnight = ZONE.local(2027, 1, 22)
      DeviceEvent.new(starts_at: midnight + from.hours, ends_at: midnight + to.hours, summary: summary, timezone: ZONE.name, **options)
        .as_json(date: FULL_MOON)
    end
    periodic = [event.call(9, 10, "Dentist")]
    periodic << event.call(9, 12, "Gusts up to #{wind}mph", id: "1_ha_wind", icon: "arrow-up", icon_rotation: 90) if wind
    periodic << event.call(10, 12, "Rain", id: "1_ha_precip", icon: "weather-rainy") if rain
    days = (0..6).map { |i| {day_name: (FULL_MOON + i).strftime("%A"), date: FULL_MOON + i, daily: [], periodic: []} }
    days[0].merge!(
      day_name: name, periodic: periodic, temperatures: (0..23).map { |hour| {hour: hour, temperature: 60 - (hour - 12).abs} },
      daily: [event.call(0, 24, temperatures, id: "_ha_weather_day_1", icon: "weather-sunny")]
    )
    draw(Devices::WeekComponent.new(view_object: {
      current_time: ZONE.local(2027, 1, 22, 8), current_temperature: "72°", temperature_unit: unit,
      top_left: [], top_right: [], weather_status: [], day_groups: days, configuration: {"show_secondary_temperature" => (unit == "C").to_s}
    }), 1404, 1872)
  end

  def show_year(current_time, events)
    draw(Devices::YearComponent.new(view_object: {current_time: current_time, year_events: events}), 1872, 1404)
  end

  # Draws a component in the display's page, with its fonts and icons.
  def draw(component, width, height)
    page.current_window.resize_to(width, height)
    unless @page_head
      device = Device.create!(location: test_location, name: "full moon", model: "trmnl_x", mac_address: SecureRandom.hex(6),
        display_template: "year", demo_mode_enabled: true, confirmed_at: Time.current, confirmation_code: nil)
      visit "/test_sign_in"
      visit "/accounts/#{device.account.id}/locations/#{device.location.id}/devices/#{device.id}/preview_frame"
      @page_head = page.evaluate_script("document.head.outerHTML")
    end
    html = "<!DOCTYPE html><html>#{@page_head}<body>#{ApplicationController.render(component, layout: false)}</body></html>"
    page.execute_script("document.open(); document.write(arguments[0]); document.close();", html)
    page.evaluate_async_script(<<~JS)
      Promise.all(["400 39px Lato", "700 27px Lato", "400 42px 'Material Design Icons'"].map(function(font) { return document.fonts.load(font); }))
        .then(function() { return document.fonts.ready; })
        .then(function() { window.dispatchEvent(new Event("resize")); arguments[0](); }.bind(null, arguments[0]));
    JS
  end

  def boxes(selector)
    page.evaluate_script(<<~JS, selector)
      Array.from(document.querySelectorAll(arguments[0])).map(function(element) {
        var box = element.getBoundingClientRect();
        return {name: element.getAttribute("class"), left: box.left, right: box.right, top: box.top, bottom: box.bottom, width: box.width, height: box.height};
      })
    JS
  end

  def box(selector) = boxes(selector).first

  def assert_separate(boxes, label = nil)
    boxes.combination(2).each do |a, b|
      # The curve starts slightly above the bottom of the line of weather.
      next if [a, b].any? { |box| box["name"] == "wk-curve" } && [a, b].none? { |box| box["name"] == "full-moon" }

      apart = a["right"] <= b["left"] || b["right"] <= a["left"] || a["bottom"] <= b["top"] || b["bottom"] <= a["top"]
      assert apart, "#{label} #{a} overlaps #{b}"
    end
  end

  def assert_moons_clear
    others = boxes(".yv-bar, .yv-label, .yv-more")
    boxes(".yv-month .full-moon").each { |moon| others.each { |other| assert_separate([moon, other]) } }
  end

  # The date each moon is centered on, from the numbers above the months.
  def moon_days
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".yv-month .full-moon")).map(function(moon) {
        var box = moon.getBoundingClientRect(), middle = (box.left + box.right) / 2;
        return Array.from(document.querySelectorAll(".yv-nums > div")).find(function(day) {
          var date = day.getBoundingClientRect();
          return Math.abs((date.left + date.right) / 2 - middle) < 3;
        }).textContent;
      })
    JS
  end
end

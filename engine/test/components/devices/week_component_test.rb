# frozen_string_literal: true

require "test_helper"

class WeekComponentTest < ActiveSupport::TestCase
  ZONE = "America/Los_Angeles"
  MONDAY = Date.new(2026, 6, 1)

  test "lists a day's own events, all-day ones first and without a time" do
    page = render_week(0 => {
      daily: [event(0, 0, 24, "Recycling", location: "Put out by 7am"), event(0, 0, 24, "Library day")],
      periodic: [event(0, 9, 10, "Dentist", icon: "tooth"), event(0, 11, 12, "Lunch", icon: "alpha-j")]
    })

    rows = days(page).first.css(".wk-event").map { |row| row.text.squish }
    assert_equal ["Recycling Put out by 7am", "Library day", "9 - 10a Dentist", "J 11a - 12p Lunch"], rows
    assert_equal 1, page.css(".wk-events .mdi-tooth").length
  end

  test "leaves days without events empty" do
    page = render_week

    assert_equal 7, days(page).length
    assert(days(page).all? { |day| day.at_css(".wk-events").text.blank? })
    assert_empty page.css(".wk-bars, .wk-weather, .wk-curve")
  end

  test "draws events lasting more than a day as bars, sharing lanes that are free" do
    trip = event(-2, 0, 24 * 4, "Trip")
    camp = event(2, 0, 24 * 2, "Camp")
    visit = event(1, 0, 24 * 12, "Visit")
    page = render_week(
      0 => {daily: [trip]},
      1 => {daily: [trip, visit]},
      2 => {daily: [camp, visit]},
      3 => {daily: [camp, visit]},
      4 => {daily: [visit]}, 5 => {daily: [visit]}, 6 => {daily: [visit]}
    )

    bars = page.css(".wk-bar").to_h { |bar| [bar.at_css(".wk-bar-title").text, bar] }
    assert_equal ["Trip", "Visit ›", "Camp"], bars.keys
    assert_includes bars["Trip"]["class"], "wk-from-before"
    assert_includes bars["Trip"]["style"], "calc(100% * 2 / 7 - 6px); top: 10px"
    assert_includes bars["Camp"]["style"], "calc(100% * 2 / 7 + 3px)"
    assert_includes bars["Camp"]["style"], "top: 10px"
    assert_includes bars["Visit ›"]["style"], "top: 62px"
    assert_includes bars["Visit ›"]["class"], "wk-goes-on"
    assert_equal "to Jun 13", bars["Visit ›"].at_css(".wk-bar-until").text
    assert_empty page.css(".wk-event")
  end

  test "a bar only one day wide has no room for its end date" do
    trip = event(6, 9, 72, "Trip")
    page = render_week(6 => {periodic: [trip]})

    assert_includes page.at_css(".wk-bar")["class"], "wk-one-day"
    assert_nil page.at_css(".wk-bar-until")
  end

  test "an overnight event stays in its days' lists" do
    page = render_week(0 => {periodic: [event(0, 22, 30, "Night train")]})

    assert_includes days(page).first.text, "Night train"
    assert_empty page.css(".wk-bar")
  end

  test "shows the high and low, with the second unit when it's on" do
    page = render_week(0 => {daily: [weather]}, :configuration => {"show_secondary_temperature" => "true"})

    assert_equal "72° 22°/ 50° 10°".delete(" "), days(page).first.at_css(".wk-weather").text.gsub(/[[:space:]]/, "")
  end

  test "shows a high without a low" do
    page = render_week(0 => {daily: [weather(summary: "72°")]})

    assert_equal "72°", days(page).first.at_css(".wk-weather").text.squish
  end

  test "shows rain, snow and wind with the day's weather and not as events" do
    page = render_week(
      0 => {temperatures: hourly, daily: [weather], periodic: [rain(0, 14, 21), wind(0, 9, 12, 25), wind(0, 14, 16, 40)]},
      1 => {temperatures: hourly, periodic: [rain(1, 22, 30, icon: "snowflake")]},
      2 => {temperatures: hourly, periodic: [rain(1, 22, 30)]},
      3 => {daily: [rain(3, 0, 24)]},
      4 => {periodic: [rain(4, 11, 13.5)]}
    )

    assert_empty page.css(".wk-event")
    assert_equal ["40mph", "2–9p", "10p–12a", "12–6a", "all day", "11a–1p"], page.css(".wk-note").map { |note| note.text.squish }
    assert_equal 7, days(page)[0].css(".wk-rain").length
    assert_equal 2, days(page)[1].css(".wk-snow").length
    # Rain that is over before the curve starts has nowhere to go on it.
    assert_empty days(page)[2].css(".wk-rain")
  end

  test "sums up rain that comes and goes" do
    showers = [rain(0, 8, 10), rain(0, 14, 16)]
    page = render_week(
      0 => {daily: [weather(precip: [{icon: "water", label: "3mm"}])], periodic: showers},
      1 => {daily: [weather], periodic: [rain(1, 8, 10), rain(1, 14, 16)]},
      2 => {periodic: [rain(2, 8, 10), rain(2, 14, 16), rain(2, 20, 21)]}
    )

    assert_equal ["3mm", "8–10a +1", "8–10a +2"], page.css(".wk-note").map { |note| note.text.squish }
  end

  test "draws a curve for the days with hourly temperatures" do
    page = render_week(
      0 => {temperatures: hourly},
      1 => {temperatures: hourly.first(1)},
      2 => {temperatures: hourly.select { |reading| reading[:hour].between?(15, 20) }},
      3 => {temperatures: hourly.last(1)},
      4 => {temperatures: []}
    )

    assert_equal [0, 2, 3], (0..6).select { |i| days(page)[i].at_css(".wk-curve") }
    assert_equal 4, days(page)[0].css(".wk-curve .wk-tick").length
    # Today starts from the hour the forecast does.
    assert_operator days(page)[2].at_css(".wk-curve path")["d"][/M([\d.]+)/, 1].to_f, :>, 150
  end

  test "a curve stays inside its own space" do
    page = render_week(0 => {temperatures: hourly}, 1 => {temperatures: hourly.map { |r| r.merge(temperature: 30) }})

    heights = page.css(".wk-curve path[fill=none]").flat_map { |path| path["d"].scan(/,(-?[\d.]+)/).flatten.map(&:to_f) }
    assert(heights.all? { |y| y.between?(6, 46) }, heights.inspect)
  end

  test "steady temperatures draw a flat line" do
    page = render_week(0 => {temperatures: hourly.map { |reading| reading.merge(temperature: 60) }})

    heights = page.at_css(".wk-curve path[fill=none]")["d"].scan(/,([\d.]+)/).flatten.uniq
    assert_equal ["26.0"], heights
  end

  test "marks the day of a full moon beside its name" do
    page = render_full_moon_week

    assert_equal 1, page.css(".full-moon").length
    assert_equal "Full moon", days(page)[0].at_css(".wk-name svg.full-moon")["aria-label"]
    assert_equal "Sunday", days(page)[0].at_css(".wk-name").text.squish
    assert_empty days(page)[0].css(".wk-weather, .wk-note")
  end

  test "the wind joins the weather on the day of a full moon, after any rain" do
    windy = wind(-1, 9, 12, 45)
    showers = rain(-1, 14, 21)
    notes = ->(content) { days(render_full_moon_week(0 => content))[0].css(".wk-weather .wk-note").map { |note| note.text.squish } }

    assert_equal ["45mph"], notes.call(daily: [weather], periodic: [windy])
    assert_equal ["2–9p", "45mph"], notes.call(daily: [weather], periodic: [showers, windy])
    assert_equal ["2–9p"], notes.call(daily: [weather], periodic: [showers])
    # Without a forecast for the day, the wind is still shown.
    assert_equal ["45mph"], notes.call(periodic: [windy])

    day = days(render_full_moon_week(0 => {daily: [weather], periodic: [windy]}))[0]
    assert_equal "72° / 50°", day.at_css(".wk-temperatures").text.gsub(/[[:space:]]+/, " ").strip
    assert_equal "72°", days(render_full_moon_week(0 => {daily: [weather(summary: "72°")], periodic: [windy]}))[0].at_css(".wk-temperatures").text.squish
  end

  test "other days keep the wind beside their name" do
    page = render_full_moon_week(1 => {daily: [weather], periodic: [wind(0, 9, 12, 45)]})

    assert_equal "45mph", days(page)[1].at_css(".wk-name .wk-note").text.squish
    assert_empty days(page)[1].css(".wk-weather .wk-note")
    assert_empty render_week.css(".full-moon, .wk-moon, .wk-with-wind")
  end

  test "only shows events with icons when asked, and keeps alerts" do
    page = render_week(
      0 => {periodic: [
        event(0, 9, 10, "Plain"),
        event(0, 10, 11, "Chosen", description: "timeframe-icon:cat"),
        event(0, 11, 12, "Heat advisory", id: "1_alert")
      ]},
      :configuration => {"only_show_events_with_icons" => "true"}
    )

    assert_equal ["Chosen", "Heat advisory"], page.css(".wk-what").map(&:text)
  end

  test "the header can be turned off" do
    assert_equal "Monday, Jun. 1 72°", render_week.at_css(".wk-title").text.squish
    assert_empty render_week.css(".wk-status")

    status = {top_left: [{icon: "door-open", label: "Garage"}]}
    assert_includes render_week(view: status).at_css(".wk-status").text, "Garage"

    page = render_week(configuration: {"show_current_day" => "false"})
    assert_nil page.at_css(".wk-title")
  end

  test "renders the demo content" do
    device = Device.new(name: "test", model: "trmnl_x", display_template: "reterminal")
    content = DemoDeviceContent.new.call(timezone: ZONE, **device.content_args(current_time: ActiveSupport::TimeZone[ZONE].local(2026, 6, 1, 9)))
    page = render_page(content)

    assert_equal 7, page.css(".wk-curve").length
    assert_equal ["Vacation"], page.css(".wk-bar-title").map(&:text)
    assert_includes page.css(".wk-note").text, "25mph"
  end

  private

  # Days are given by their position in the week: `0 => {daily: [...]}`.
  def render_week(configuration: {}, view: {}, **content)
    groups = (0..6).map do |i|
      {day_name: (MONDAY + i).strftime("%A"), date: MONDAY + i, daily: [], periodic: []}.merge(content.fetch(i, {}))
    end
    render_page({
      current_time: ActiveSupport::TimeZone[ZONE].local(2026, 6, 1, 8),
      current_temperature: "72°", temperature_unit: "F",
      top_left: [], top_right: [], weather_status: [],
      day_groups: groups, configuration: configuration
    }.merge(view))
  end

  # The same week starting a day earlier, on Sunday, which had a full moon.
  def render_full_moon_week(**content)
    groups = (0..6).map do |i|
      date = MONDAY - 1 + i
      {day_name: date.strftime("%A"), date: date, daily: [], periodic: []}.merge(content.fetch(i, {}))
    end
    render_week(view: {day_groups: groups})
  end

  def render_page(view_object)
    Nokogiri::HTML(ApplicationController.render(Devices::WeekComponent.new(view_object: view_object), layout: false))
  end

  def days(page) = page.css(".wk-day")

  # An event running between two hours counted from the start of a day.
  def event(day, from, to, summary, **options)
    start = ActiveSupport::TimeZone[ZONE].local(2026, 6, 1) + day.days
    DeviceEvent.new(starts_at: start + from.hours, ends_at: start + to.hours, summary: summary, timezone: ZONE, **options)
      .as_json(date: MONDAY + [day, 0].max)
  end

  def weather(summary: "72° / 50°", **options)
    event(0, 0, 24, summary, id: "_ha_weather_day_1", icon: "weather-sunny", **options)
  end

  def rain(day, from, to, icon: "weather-rainy")
    event(day, from, to, "Rain", id: "#{day}#{from}_ha_precip", icon: icon)
  end

  def wind(day, from, to, speed)
    event(day, from, to, "Gusts up to #{speed}mph", id: "#{from}_ha_wind", icon: "arrow-up", icon_rotation: 90)
  end

  def hourly
    (0..23).map { |hour| {hour: hour, temperature: 60 + (hour - 12).abs} }
  end
end

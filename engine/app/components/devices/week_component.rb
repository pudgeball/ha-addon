# frozen_string_literal: true

# The portrait layout of the 10" displays: a week at a glance. Events lasting
# more than a day are bars across the top. Each day below has its name, high and
# low and a curve of its hourly temperatures on the left, and only its events on
# the right.
class Devices::WeekComponent < ViewComponent::Base
  include Devices::TemperatureDisplay
  include Devices::FullMoonIcon

  MULTI_DAY_SECONDS = 25.hours.to_i

  CURVE_WIDTH = 400
  CURVE_HEIGHT = 76
  CURVE_BASELINE = 54
  CURVE_INSET = 4
  CURVE_HOURS = (6..24)
  # Hours marked under the curve: 8am, noon, 4pm and 8pm.
  CURVE_TICKS = [8, 12, 16, 20].freeze
  # The smallest range of degrees the curve's height covers, so a week of
  # steady temperatures doesn't look like it swings.
  CURVE_MIN_DEGREES = 12

  LANE_HEIGHT = 52

  Bar = Struct.new(:title, :first, :last, :lane, :starts_before, :ends_on)

  def initialize(view_object:)
    @view_object = view_object
  end

  def days
    @view_object[:day_groups]
  end

  def show_current_day?
    @view_object.dig(:configuration, "show_current_day") != "false"
  end

  # Bars for the events lasting more than a day, packed into as few lanes as fit.
  def bars
    @bars ||= begin
      lanes = []
      multi_day_events.map do |event|
        first_date = event_start(event).to_date
        # An end at midnight doesn't occupy that day.
        last_date = (event_end(event) - 1.second).to_date
        first = days.index { |day| day[:date] >= first_date }
        last = days.rindex { |day| day[:date] <= last_date }
        lane = lanes.index { |taken_until| taken_until < first } || lanes.length
        lanes[lane] = last
        Bar.new(
          title: event[:summary].sub(%r{\s*\(\d+/\d+\)\z}, ""),
          first: first,
          last: last,
          lane: lane,
          starts_before: first_date < days.first[:date],
          ends_on: (last_date if last_date > days.last[:date])
        )
      end
    end
  end

  def bars_height
    ((bars.map(&:lane).max + 1) * LANE_HEIGHT) + 18
  end

  # A day's own events: all-day ones first, then the timed ones. Rain, snow and
  # wind are shown with the day's weather instead.
  def day_events(day)
    visible(day[:daily].reject { |event| event[:weather] } + day[:periodic])
      .reject { |event| event[:forecast_period] || multi_day?(event) }
  end

  def all_day?(day, event)
    day[:daily].include?(event)
  end

  def weather(day)
    day[:daily].find { |event| event[:weather] }
  end

  # "72° / 50°" as its high and low.
  def high_and_low(day)
    weather(day)[:summary].split(" / ")
  end

  # The day's rain or snow: when it falls. If it comes and goes, how much falls
  # that day, or the first time and how many more there are.
  def precipitation(day)
    periods = forecast_periods(day, "precip")
    return if periods.empty?

    label = hours_label(day, periods.first)
    label = weather(day)&.dig(:precip, 0, :label) || "#{label} +#{periods.length - 1}" if periods.many?
    {icon: snow?(periods.first) ? "snowflake" : "water", label: label}
  end

  # The day's strongest gust, e.g. "25mph".
  def wind(day)
    periods = forecast_periods(day, "wind")
    return if periods.empty?

    strongest = periods.max_by { |event| event[:summary][/\d+/].to_i }
    {icon: strongest[:icon_class], style: strongest[:icon_style], label: strongest[:summary][/\d+\S*/]}
  end

  def full_moon?(day)
    @full_moons ||= FullMoon.dates(days.first[:date], days.last[:date], @view_object[:current_time].time_zone)
    @full_moons.include?(day[:date])
  end

  # The curve's points for a day, or nil when its hourly forecast is missing
  # (some weather services only forecast the first few days by the hour).
  def curve_points(day)
    readings = smoothed_readings(day).select { |hour, _| CURVE_HOURS.cover?(hour) }
    return if readings.length < 2

    readings.map { |hour, temperature| [curve_x(hour), curve_y(temperature)] }
  end

  # A smooth path through the points that never overshoots a high or a low.
  def curve_path(points)
    slopes = points.each_cons(2).map { |(x1, y1), (x2, y2)| (y2 - y1) / (x2 - x1) }
    tangents = [slopes.first] + slopes.each_cons(2).map { |a, b| (a * b <= 0) ? 0.0 : 2 * a * b / (a + b) } + [slopes.last]

    path = "M#{coordinates(*points.first)}"
    points.each_cons(2).with_index do |((x1, y1), (x2, y2)), i|
      third = (x2 - x1) / 3
      path << " C#{coordinates(x1 + third, y1 + tangents[i] * third)} " \
        "#{coordinates(x2 - third, y2 - tangents[i + 1] * third)} #{coordinates(x2, y2)}"
    end
    path
  end

  def curve_x(hour)
    CURVE_INSET + (hour - CURVE_HOURS.first) * (CURVE_WIDTH - 2.0 * CURVE_INSET) / (CURVE_HOURS.last - CURVE_HOURS.first)
  end

  # The marks under the curve for the hours it rains or snows.
  def precipitation_marks(day)
    forecast_periods(day, "precip").flat_map do |event|
      from, to = hours_within(day, event).map { |hour| hour.clamp(CURVE_HOURS.first, CURVE_HOURS.last) }
      next [] if from == to

      left = curve_x(from)
      width = curve_x(to) - left
      count = [(width / 21).round, 1].max
      Array.new(count) { |i| {x: (left + (i + 0.5) * width / count).round(1), snow: snow?(event)} }
    end
  end

  private

  def multi_day_events
    days.flat_map { |day| visible(day[:daily].reject { |event| event[:weather] } + day[:periodic]) }
      .select { |event| multi_day?(event) && !event[:weather_ranged] }
      .uniq { |event| [event[:starts_at], event[:ends_at], event[:summary].sub(%r{\s*\(\d+/\d+\)\z}, "")] }
      .sort_by { |event| [event_start(event), -event_end(event).to_i] }
  end

  def visible(events)
    return events unless @view_object.dig(:configuration, "only_show_events_with_icons") == "true"

    events.select { |event| event[:timeframe_icon] || event[:weather_ranged] }
  end

  def multi_day?(event)
    !event[:weather_ranged] && event_end(event) - event_start(event) > MULTI_DAY_SECONDS
  end

  # Times as written, in the zone the display shows.
  def event_start(event) = Time.iso8601(event[:starts_at])

  def event_end(event) = Time.iso8601(event[:ends_at])

  def forecast_periods(day, kind)
    (day[:daily] + day[:periodic]).select { |event| event[:forecast_period] == kind }
  end

  def snow?(event)
    event[:icon_class] == "snowflake"
  end

  # An event's start and end as hours of the given day, from 0 to 24.
  def hours_within(day, event)
    [event_start(event), event_end(event)].map do |time|
      ((time.to_date - day[:date]).to_i * 24 + time.hour + time.min / 60.0).clamp(0, 24)
    end
  end

  def hours_label(day, event)
    from, to = hours_within(day, event).map(&:floor)
    return "all day" if from == 0 && to == 24

    from_name, to_name = [from, to].map { |hour| "#{((hour - 1) % 12) + 1}#{(hour % 24 < 12) ? "a" : "p"}" }
    from_name = from_name.chop if from_name[-1] == to_name[-1] && to < 24
    "#{from_name}–#{to_name}"
  end

  # Hourly readings by hour, each averaged a little with its neighbors because
  # whole degrees would otherwise draw as steps. Midnight closes the day with
  # the next day's first reading.
  def smoothed_readings(day)
    readings = (day[:temperatures] || []).to_h { |reading| [reading[:hour], reading[:temperature]] }
    return {} if readings.empty?

    if readings.key?(23)
      following = days[days.index(day) + 1]&.dig(:temperatures, 0)
      readings[24] = (following && following[:hour] == 0) ? following[:temperature] : readings[23]
    end
    readings.to_h do |hour, temperature|
      before = readings.fetch(hour - 1, temperature)
      after = readings.fetch(hour + 1, temperature)
      [hour, (before + 2 * temperature + after) / 4.0]
    end
  end

  # The same scale for every day, so the days can be compared.
  def curve_range
    @curve_range ||= begin
      low, high = days.flat_map { |day| smoothed_readings(day).slice(*CURVE_HOURS).values }.minmax
      spare = [CURVE_MIN_DEGREES - (high - low), 0].max / 2.0
      [low - spare, high + spare]
    end
  end

  def curve_y(temperature)
    low, high = curve_range
    bottom = CURVE_BASELINE - 8
    bottom - (temperature - low) * (bottom - 6.0) / (high - low)
  end

  def coordinates(x, y)
    "#{x.round(1)},#{y.round(1)}"
  end
end

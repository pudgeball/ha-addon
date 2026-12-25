# frozen_string_literal: true

require "test_helper"

class FullMoonTest < ActiveSupport::TestCase
  # Published times, to the minute.
  PACIFIC_TIMES = %w[
    2026-12-23T17:28 2027-01-22T04:17 2027-02-20T15:23 2027-03-22T03:43 2027-04-20T15:27 2027-05-20T03:58 2027-06-18T17:44
    2027-07-18T08:44 2027-08-17T00:28 2027-09-15T16:03 2027-10-15T06:46 2027-11-13T19:25 2027-12-13T08:08
  ].map { |time| ActiveSupport::TimeZone["America/Los_Angeles"].parse(time) }

  FIRST = Date.new(2026, 12, 1)
  LAST = Date.new(2027, 12, 31)

  test "is within a few minutes of the published times" do
    # The full moon of December 2026 is the 333rd after the first of 2000.
    PACIFIC_TIMES.each.with_index(333) do |published, number|
      assert_in_delta published.to_i, FullMoon.time(number).to_i, 3.minutes, published.to_s
    end
  end

  test "dates are the ones in the display's time zone" do
    assert_equal PACIFIC_TIMES.map(&:to_date), FullMoon.dates(FIRST, LAST, "America/Los_Angeles")

    utc = FullMoon.dates(FIRST, LAST, "UTC")
    assert_equal PACIFIC_TIMES.map { |time| time.utc.to_date }, utc
    assert_includes utc, Date.new(2026, 12, 24)
    assert_includes utc, Date.new(2027, 11, 14)
  end

  test "a month can have two full moons or none" do
    assert_equal [Date.new(2026, 5, 1), Date.new(2026, 5, 31)],
      FullMoon.dates(Date.new(2026, 5, 1), Date.new(2026, 5, 31), "America/Los_Angeles")
    assert_empty FullMoon.dates(Date.new(2018, 2, 1), Date.new(2018, 2, 28), "America/Los_Angeles")
  end

  test "includes the first and last dates asked for" do
    moon = Date.new(2027, 1, 22)
    assert_equal [moon], FullMoon.dates(moon, moon, "America/Los_Angeles")
    assert_empty FullMoon.dates(moon - 7, moon - 1, "America/Los_Angeles")
    assert_empty FullMoon.dates(moon + 1, moon + 7, "America/Los_Angeles")
  end
end

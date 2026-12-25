# frozen_string_literal: true

# Works out when the moon is full, so the displays can mark it without asking a
# weather service or a calendar. This is the full moon calculation of Jean Meeus'
# "Astronomical Algorithms" (chapter 49), without its smallest corrections: it is
# within a few minutes of the published times.
module FullMoon
  # The first full moon of 2000, as a Julian day, and the average days between two.
  EPOCH = 2451550.09766
  MONTH_DAYS = 29.530588861
  UNIX_EPOCH = 2440587.5
  # Astronomers' clocks run ahead of UTC by about this much these decades.
  CLOCK_DIFFERENCE = 69.seconds

  # Each correction, in days: its size, how many times it counts the sun's
  # anomaly, the moon's anomaly and the moon's latitude, and the power of the
  # eccentricity of the Earth's orbit it is scaled by.
  CORRECTIONS = [
    [-0.40614, 0, 1, 0, 0], [0.17302, 1, 0, 0, 1], [0.01614, 0, 2, 0, 0], [0.01043, 0, 0, 2, 0],
    [0.00734, -1, 1, 0, 1], [-0.00515, 1, 1, 0, 1], [0.00209, 2, 0, 0, 2], [-0.00111, 0, 1, -2, 0],
    [-0.00057, 0, 1, 2, 0], [0.00056, 1, 2, 0, 1], [-0.00042, 0, 3, 0, 0], [0.00042, 1, 0, 2, 1],
    [0.00038, 1, 0, -2, 1], [-0.00024, -1, 2, 0, 1]
  ].freeze

  module_function

  # The dates from first to last that have a full moon, in the given time zone.
  def dates(first, last, time_zone)
    from = month_number(first) - 1
    to = month_number(last) + 1
    (from..to).map { |number| time(number).in_time_zone(time_zone).to_date }.select { |date| date.between?(first, last) }
  end

  # The moment of a full moon, counted from the first one of 2000.
  def time(number)
    k = number + 0.5
    t = k / 1236.85
    eccentricity = 1 - 0.002516 * t - 0.0000074 * t**2
    sun = 2.5534 + 29.1053567 * k - 0.0000014 * t**2
    moon = 201.5643 + 385.81693528 * k + 0.0107582 * t**2
    latitude = 160.7108 + 390.67050284 * k - 0.0016118 * t**2
    node = 124.7746 - 1.56375588 * k + 0.0020672 * t**2

    day = EPOCH + MONTH_DAYS * k + 0.00015437 * t**2 - 0.00017 * sine(node) + 0.000325 * sine(299.77 + 0.107408 * k)
    CORRECTIONS.each do |size, suns, moons, latitudes, power|
      day += size * eccentricity**power * sine(suns * sun + moons * moon + latitudes * latitude)
    end
    Time.at((day - UNIX_EPOCH) * 1.day.to_i).utc - CLOCK_DIFFERENCE
  end

  def month_number(date)
    ((date.ajd.to_f - EPOCH) / MONTH_DAYS - 0.5).floor
  end

  def sine(degrees)
    Math.sin(degrees * Math::PI / 180)
  end
end

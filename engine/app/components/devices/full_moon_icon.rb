# frozen_string_literal: true

# The drawing that marks a full moon. A light disc with darker patches, because
# a black disc is the usual symbol of a new moon.
module Devices::FullMoonIcon
  # The outline is about 3 pixels wide at any size.
  def full_moon_icon(size)
    outline = (300.0 / size).round.clamp(7, 10)
    tag.svg(class: "full-moon", width: size, height: size, viewBox: "0 0 100 100", role: "img", "aria-label": "Full moon") do
      safe_join([
        tag.circle(cx: 50, cy: 50, r: 45, fill: "#fff", stroke: "#000", "stroke-width": outline),
        tag.g(fill: "#777") do
          safe_join([
            tag.ellipse(cx: 36, cy: 34, rx: 15, ry: 12),
            tag.ellipse(cx: 62, cy: 31, rx: 9, ry: 8),
            tag.ellipse(cx: 68, cy: 53, rx: 11, ry: 13),
            tag.circle(cx: 34, cy: 62, r: 8),
            tag.circle(cx: 54, cy: 75, r: 6)
          ])
        end
      ])
    end
  end
end

# frozen_string_literal: true

# The landscape layout of the 10" displays: the ReterminalComponent timeline at
# swapped (landscape) dimensions, so the wider canvas gives it its full
# horizontal width. The portrait layout is the WeekComponent.
class Devices::ReterminalLandscapeComponent < ViewComponent::Base
  def initialize(view_object:)
    @view_object = view_object
  end
end

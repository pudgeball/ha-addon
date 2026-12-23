# frozen_string_literal: true

# Looks up the latest TRMNL X firmware once a day, for the device settings page.
class CheckTrmnlXFirmwareJob < ActiveJob::Base
  def perform
    return unless Device.exists?(model: "trmnl_x")

    TrmnlXFirmware.check!
  rescue TrmnlXFirmware::Error => e
    Rails.logger.warn("[Firmware] Daily check failed: #{e.message}")
  end
end

# frozen_string_literal: true

# Firmware updates over WiFi for the TRMNL X, one device at a time and only when
# someone asks for one on the device's settings page.
#
# firmware_update_status goes from "waiting" (for the display's next check-in)
# to "sent", then to "updated" or "failed" depending on the version the display
# reports afterwards.
module FirmwareUpdatable
  FIRMWARE_MIN_BATTERY = 30
  # The display draws its screen, downloads, installs and restarts before it
  # checks in again. One that failed checks in after 30 seconds, and a retried
  # check-in comes seconds later, so neither says how the update went yet.
  FIRMWARE_RESULT_AFTER = 3.minutes
  # Long enough for the display to draw first and for a slow 5 GHz download.
  FIRMWARE_URL_LIFETIME = 15.minutes
  # When a display that went quiet after an update can be given another go.
  FIRMWARE_NO_ANSWER_AFTER = 1.hour

  def firmware_update_waiting?
    firmware_update_status == "waiting"
  end

  def firmware_update_sent?
    firmware_update_status == "sent"
  end

  def firmware_update_pending?
    firmware_update_waiting? || firmware_update_sent?
  end

  def firmware_update_unanswered?
    firmware_update_sent? && firmware_update_sent_at < FIRMWARE_NO_ANSWER_AFTER.ago
  end

  # Why a waiting update won't be sent at the next check-in, or nil.
  def firmware_update_hold
    return unless firmware_update_waiting?
    return :battery unless charging? || battery_level.to_f >= FIRMWARE_MIN_BATTERY

    :file unless TrmnlXFirmware.available?(firmware_update_version)
  end

  def request_firmware_update!(version)
    update_columns(firmware_update_status: "waiting", firmware_update_version: version, firmware_update_sent_at: nil)
    Rails.logger.info("[Firmware] Update to #{version} requested for device #{id}")
  end

  def cancel_firmware_update!
    with_lock do
      next false unless firmware_update_waiting? || firmware_update_unanswered?

      update_columns(firmware_update_status: nil, firmware_update_version: nil, firmware_update_sent_at: nil)
    end
  end

  # Moves a requested update along when the display checks in. Returns whether to
  # tell the display to update now. model and version are the request's headers.
  def firmware_update_due?(model:, version:, now: Time.current)
    return false unless trmnl_x? && firmware_update_pending?

    with_lock { advance_firmware_update(model.to_s, version.to_s, now) }
  end

  def firmware_download_url(host:)
    sgid = to_sgid(expires_in: FIRMWARE_URL_LIFETIME, for: "firmware").to_s
    "#{host}/signed_firmware/#{sgid}"
  end

  private

  def advance_firmware_update(model, version, now)
    return false unless firmware_update_pending? # cancelled just now
    return false unless model.strip.casecmp?("x") && TrmnlXFirmware.version?(version)

    # The update message is on the screen, so this answer has to be drawn even
    # if the image is the same (see Device#page_filename).
    update_columns(firmware_redraw_at: now) if firmware_update_sent?

    unless TrmnlXFirmware.older?(version, firmware_update_version)
      finish_firmware_update("updated", version)
      return false
    end

    if firmware_update_sent?
      return true if now - firmware_update_sent_at < FIRMWARE_RESULT_AFTER

      finish_firmware_update("failed", version)
      return false
    end

    if (hold = firmware_update_hold)
      Rails.logger.info("[Firmware] Holding the update for device #{id}: #{hold}")
      return false
    end

    update_columns(firmware_update_status: "sent", firmware_update_sent_at: now)
    Rails.logger.info("[Firmware] Sending #{firmware_update_version} to device #{id}, which has #{version}")
    true
  end

  def finish_firmware_update(status, version)
    update_columns(firmware_update_status: status)
    Rails.logger.info("[Firmware] Update to #{firmware_update_version} #{status} on device #{id}, which has #{version}")
  end
end

# frozen_string_literal: true

# Serves the firmware file to a display that was just told to update.
class SignedFirmwareController < ApplicationController
  skip_before_action :authenticate_user!, raise: false

  def show
    device = GlobalID::Locator.locate_signed(params[:sgid], for: "firmware")
    return render plain: "Not authorized", status: :unauthorized unless device
    return render plain: "No update", status: :not_found unless device.trmnl_x? && device.firmware_update_sent?

    bytes = TrmnlXFirmware.read(device.firmware_update_version)
    Rails.logger.info("[Firmware] Device #{device.id} is downloading #{device.firmware_update_version}")
    # The display needs the size up front to install the file.
    response.headers["Content-Length"] = bytes.bytesize.to_s
    response.headers["Cache-Control"] = "no-store"
    send_data bytes, type: "application/octet-stream", filename: "#{device.firmware_update_version}.bin"
  rescue TrmnlXFirmware::Error => e
    render plain: e.message, status: :not_found
  end
end

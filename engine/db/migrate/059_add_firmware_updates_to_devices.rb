# frozen_string_literal: true

# Tracks a firmware update someone asked for on the device's settings page (see
# FirmwareUpdatable).
class AddFirmwareUpdatesToDevices < ActiveRecord::Migration[8.1]
  def change
    add_column :devices, :firmware_update_status, :string
    add_column :devices, :firmware_update_version, :string
    add_column :devices, :firmware_update_sent_at, :datetime
    add_column :devices, :firmware_redraw_at, :datetime
  end
end

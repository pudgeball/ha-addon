# frozen_string_literal: true

require "test_helper"

class CheckTrmnlXFirmwareJobTest < ActiveSupport::TestCase
  setup { Device.where(model: "trmnl_x").destroy_all }

  test "doesn't contact TRMNL without a TRMNL X" do
    TrmnlXFirmware.stub(:check!, -> { flunk "checked" }) { CheckTrmnlXFirmwareJob.perform_now }
  end

  test "checks when there is a TRMNL X, and survives a failure" do
    Device.create!(name: "Job #{SecureRandom.hex(4)}", model: "trmnl_x", mac_address: SecureRandom.hex(6), location: test_location)
    checks = 0
    check = -> {
      checks += 1
      raise TrmnlXFirmware::Error, "down"
    }
    TrmnlXFirmware.stub(:check!, check) { CheckTrmnlXFirmwareJob.perform_now }
    assert_equal 1, checks
  end
end

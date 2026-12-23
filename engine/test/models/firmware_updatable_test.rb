# frozen_string_literal: true

require "test_helper"
require TimeframeCore::Engine.root.join("test/firmware_test_helper").to_s

class FirmwareUpdatableTest < ActiveSupport::TestCase
  include FirmwareTestHelper

  setup do
    @device = Device.create!(name: "Firmware #{SecureRandom.hex(4)}", model: "trmnl_x", mac_address: SecureRandom.hex(6), location: test_location, battery_level: 80, firmware_version: "1.8.19")
    install_firmware_release
  end

  test "offers nothing until someone asks" do
    refute due?
    assert_nil @device.firmware_update_status
  end

  test "sends a requested update and notices when it worked" do
    @device.request_firmware_update!("1.8.22")
    freeze_time do
      assert due?
      assert @device.firmware_update_sent?
      assert_equal Time.current, @device.firmware_update_sent_at
    end
    refute due?(version: "1.8.22")
    assert_equal "updated", @device.reload.firmware_update_status
    refute due?(version: "1.8.19")
  end

  test "a newer version than asked for counts as updated" do
    @device.request_firmware_update!("1.8.22")
    refute due?(version: "1.9.0")
    assert_equal "updated", @device.firmware_update_status
  end

  test "repeats the offer for a repeated check-in, then calls it failed" do
    @device.request_firmware_update!("1.8.22")
    freeze_time
    assert due?
    sent_at = @device.firmware_update_sent_at
    travel 2.minutes
    assert due?
    assert_equal sent_at, @device.firmware_update_sent_at
    travel 1.minute
    refute due?
    assert_equal "failed", @device.reload.firmware_update_status
    refute due?
  end

  test "a failed update can be asked for again" do
    @device.request_firmware_update!("1.8.22")
    @device.update_columns(firmware_update_status: "failed", firmware_update_sent_at: 1.day.ago)
    @device.request_firmware_update!("1.8.22")
    assert due?
  end

  test "never offers it to another model" do
    (Device::SUPPORTED_MODELS.keys - ["trmnl_x"]).each do |model|
      @device.model = model
      @device.save!(validate: false)
      @device.request_firmware_update!("1.8.22")
      refute due?, model
    end
  end

  test "never offers it when the display says it is something else, or doesn't say" do
    @device.request_firmware_update!("1.8.22")
    [nil, "", "og", "reterminal_e1003", "xteink_x4"].each { |model| refute due?(model: model), model.inspect }
    [nil, "", "1.8.19-dev"].each { |version| refute due?(version: version), version.inspect }
    assert @device.firmware_update_waiting?
    assert due?(model: " X ")
  end

  test "waits for enough battery" do
    @device.request_firmware_update!("1.8.22")
    [nil, 29.9].each do |level|
      @device.update_columns(battery_level: level)
      refute due?
      assert_equal :battery, @device.firmware_update_hold
    end
    @device.update_columns(battery_level: 5, charging: true)
    assert_nil @device.firmware_update_hold
    @device.update_columns(battery_level: 30, charging: false)
    assert due?
    assert_nil @device.firmware_update_hold
  end

  test "waits when the file is missing" do
    @device.request_firmware_update!("1.8.22")
    TrmnlXFirmware.delete_except([])
    refute due?
    assert_equal :file, @device.firmware_update_hold
  end

  test "can be cancelled until it is sent" do
    @device.request_firmware_update!("1.8.22")
    assert @device.cancel_firmware_update!
    refute due?
    assert_nil @device.firmware_update_version

    @device.request_firmware_update!("1.8.22")
    assert due?
    refute @device.cancel_firmware_update!
    assert @device.firmware_update_sent?
  end

  test "stops waiting for a display that never came back" do
    @device.request_firmware_update!("1.8.22")
    assert due?
    travel 61.minutes do
      assert @device.firmware_update_unanswered?
      assert @device.cancel_firmware_update!
    end
  end

  test "an update cancelled during the check-in isn't sent" do
    @device.request_firmware_update!("1.8.22")
    Device.where(id: @device.id).update_all(firmware_update_status: nil)
    refute due?
  end

  test "the image is drawn again after the update message" do
    @device.update_columns(cached_image: "image", cached_image_at: 10.minutes.ago)
    before = @device.page_filename(0)
    @device.request_firmware_update!("1.8.22")
    assert due?
    assert_equal before, @device.page_filename(0)
    travel 1.minute do
      due?
      refute_equal before, @device.page_filename(0)
      assert_match(/\Aweek-\h{6}-\d{10}\z/, @device.page_filename(0))
    end
    after = @device.page_filename(0)
    due?(version: "1.8.22")
    done = @device.page_filename(0)
    travel(5.minutes) { due?(version: "1.8.22") }
    assert_equal done, @device.page_filename(0), "a finished update must not keep redrawing"
    refute_nil after
  end

  private

  def due?(model: "x", version: "1.8.19")
    @device.firmware_update_due?(model: model, version: version)
  end
end

# frozen_string_literal: true

require "test_helper"
require TimeframeCore::Engine.root.join("test/firmware_test_helper").to_s

class FirmwareUpdatesTest < ActionDispatch::IntegrationTest
  include Warden::Test::Helpers
  include FirmwareTestHelper

  setup do
    login_as(test_user, scope: :user)
    @account = test_user.accounts.first
    @location = test_location
    @device = create_device("trmnl_x")
  end

  teardown { Warden.test_reset! }

  test "check, update, download and finish" do
    TrmnlXFirmware.stub(:http_get, firmware_record) { post check_firmware_account_location_device_path(@account, @location, @device) }
    get_settings
    assert_includes response.body, "Update to 1.8.22"

    TrmnlXFirmware.stub(:http_get, firmware_image) { post update_firmware_account_location_device_path(@account, @location, @device) }
    get_settings
    assert_includes response.body, "starts when the display next checks in"
    assert_includes response.body, "Cancel update"

    answer = poll
    assert_equal true, answer["update_firmware"]
    assert_operator answer["firmware_url"].length, :<, 1024
    assert_equal URI(answer["image_url"]).host, URI(answer["firmware_url"]).host
    get_settings
    assert_includes response.body, "was sent to the display"

    Warden.test_reset!
    get URI(answer["firmware_url"]).path
    assert_response :success
    assert_equal firmware_image, response.body.b
    assert_equal firmware_image.bytesize.to_s, response.headers["Content-Length"]
    assert_equal "application/octet-stream", response.media_type
    assert_nil response.headers["Transfer-Encoding"]

    answer = poll(version: "1.8.22")
    assert_equal false, answer["update_firmware"]
    assert_nil answer["firmware_url"]
    login_as(test_user, scope: :user)
    get_settings
    assert_includes response.body, "Updated to 1.8.22"
  end

  test "settings explain each state" do
    get_settings
    assert_includes response.body, "not checked yet"
    install_firmware_release
    @device.request_firmware_update!("1.8.22")
    @device.update_columns(battery_level: 10)
    get_settings
    assert_includes response.body, "waiting for more battery"
    @device.update_columns(battery_level: 80, firmware_update_status: "failed")
    get_settings
    assert_includes response.body, "24 hours"
    assert_includes response.body, "Update to 1.8.22"
    @device.update_columns(firmware_update_status: "sent", firmware_update_sent_at: 2.hours.ago)
    get_settings
    assert_includes response.body, "Stop waiting"
    @device.update_columns(firmware_update_status: nil, firmware_version: "1.8.22")
    get_settings
    assert_includes response.body, "up to date"
    @device.update_columns(firmware_update_status: "waiting", firmware_update_version: "1.8.21", firmware_version: "1.8.19")
    get_settings
    assert_includes response.body, "is missing"
  end

  test "other models have no firmware section and can't be updated" do
    install_firmware_release
    device = create_device("trmnl_og", mac: "AA:BB:CC:00:22:02")
    get settings_account_location_device_path(@account, @location, device)
    refute_includes response.body, 'id="firmware"'
    post update_firmware_account_location_device_path(@account, @location, device)
    assert_response :not_found
    device.request_firmware_update!("1.8.22")
    assert_equal false, poll(device)["update_firmware"]
  end

  test "a failed check or download is shown and starts nothing" do
    TrmnlXFirmware.stub(:http_get, ->(*, **) { raise TrmnlXFirmware::Error, "Couldn't reach trmnl.com" }) do
      post check_firmware_account_location_device_path(@account, @location, @device)
      assert_includes flash[:alert], "Couldn't reach trmnl.com"
      get_settings
      assert_equal false, poll["update_firmware"]
    end
    TrmnlXFirmware.stub(:http_get, firmware_record) { TrmnlXFirmware.check! }
    TrmnlXFirmware.stub(:http_get, "nonsense") { post update_firmware_account_location_device_path(@account, @location, @device) }
    assert_includes flash[:alert], "too small"
    assert_nil @device.reload.firmware_update_status
  end

  test "an update can't be started without a newer release" do
    post update_firmware_account_location_device_path(@account, @location, @device)
    assert_includes flash[:alert], "no firmware update"
    install_firmware_release
    @device.update_columns(firmware_version: "1.8.22")
    post update_firmware_account_location_device_path(@account, @location, @device)
    assert_includes flash[:alert], "no firmware update"
  end

  test "cancel works until the update is sent" do
    install_firmware_release
    @device.request_firmware_update!("1.8.22")
    post cancel_firmware_update_account_location_device_path(@account, @location, @device)
    assert_nil @device.reload.firmware_update_status
    @device.request_firmware_update!("1.8.22")
    poll
    post cancel_firmware_update_account_location_device_path(@account, @location, @device)
    assert_includes flash[:alert], "already has the update"
    assert @device.reload.firmware_update_sent?
  end

  test "the file needs a current, matching address and an update that was sent" do
    install_firmware_release
    path = URI(@device.firmware_download_url(host: "http://example.test")).path
    get path
    assert_response :not_found
    @device.request_firmware_update!("1.8.22")
    get path
    assert_response :not_found
    poll
    get path
    assert_response :success
    get "/signed_firmware/nonsense"
    assert_response :unauthorized
    get "/signed_firmware/#{@device.to_sgid(expires_in: 1.minute, for: "screenshot")}"
    assert_response :unauthorized
    travel(16.minutes) { get path }
    assert_response :unauthorized
    TrmnlXFirmware.delete_except([])
    get path
    assert_response :not_found
  end

  private

  def create_device(model, mac: "AA:BB:CC:00:22:01")
    Device.where(mac_address: mac).destroy_all
    Device.create!(name: "Firmware #{SecureRandom.hex(4)}", model: model, location: @location, mac_address: mac,
      confirmed_at: Time.current, confirmation_code: nil, firmware_version: "1.8.19", battery_level: 80,
      cached_image: Base64.strict_encode64("image"), cached_image_at: 5.minutes.ago)
  end

  def get_settings
    get settings_account_location_device_path(@account, @location, @device)
    assert_response :success
  end

  def poll(device = @device, version: "1.8.19", model: "x")
    get "/api/display", headers: {"ID" => device.mac_address, "ACCESS_TOKEN" => device.api_key, "Model" => model, "FW-Version" => version}
    assert_response :success
    response.parsed_body
  end
end

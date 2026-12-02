# frozen_string_literal: true

require "test_helper"

class HomeAssistantDeviceSensorsTest < ActiveSupport::TestCase
  NOW = Time.utc(2026, 12, 1, 15, 0, 0)

  class FakeApi
    attr_reader :set, :removed

    def initialize(set_ok: true, remove_ok: true)
      @set_ok = set_ok
      @remove_ok = remove_ok
      @set = {}
      @removed = []
    end

    Response = Struct.new(:code, :body)

    def set_state(entity_id, state, attributes)
      @set[entity_id] = {state:, attributes:}
      ok = @set_ok.respond_to?(:call) ? @set_ok.call(entity_id) : @set_ok
      ok ? Response.new(201, "{}") : Response.new(400, "{\"message\": \"Invalid state\"}")
    end

    def remove_state(entity_id)
      @removed << entity_id
      @remove_ok
    end
  end

  def setup
    Device.destroy_all
    PendingDevice.destroy_all
    @store = ActiveSupport::Cache::MemoryStore.new
    @log = StringIO.new
    HomeAssistantDeviceSensors.last_logged = nil
  end

  def create_device(**attrs)
    Device.create!({
      location: test_location,
      name: "Kitchen",
      model: "trmnl_x",
      mac_address: SecureRandom.hex(6),
      confirmed_at: NOW - 1.day,
      last_connection_at: NOW - 10.minutes,
      battery_level: 76,
      charging: false,
      rssi: -58,
      firmware_version: "1.8.19"
    }.merge(attrs))
  end

  def publish(api)
    HomeAssistantDeviceSensors.new(api:, store: @store, now: NOW, logger: Logger.new(@log)).publish!
  end

  test "publishes battery, charging, signal, last seen and online for a device" do
    create_device
    api = FakeApi.new

    published = publish(api)

    assert_equal %w[
      sensor.timeframe_kitchen_battery
      binary_sensor.timeframe_kitchen_charging
      sensor.timeframe_kitchen_signal_strength
      sensor.timeframe_kitchen_last_seen
      binary_sensor.timeframe_kitchen_online
    ], published

    battery = api.set["sensor.timeframe_kitchen_battery"]
    assert_equal 76, battery[:state]
    assert_equal "battery", battery[:attributes][:device_class]
    assert_equal "%", battery[:attributes][:unit_of_measurement]
    assert_equal "measurement", battery[:attributes][:state_class]
    assert_equal "Kitchen Battery", battery[:attributes][:friendly_name]
    assert_equal "mdi:battery-70", battery[:attributes][:icon]
    assert_equal "TRMNL (X)", battery[:attributes][:device_model]
    assert_equal "1.8.19", battery[:attributes][:firmware_version]
    assert_equal false, battery[:attributes][:low_battery_warning]

    assert_equal "off", api.set["binary_sensor.timeframe_kitchen_charging"][:state]
    assert_equal "battery_charging", api.set["binary_sensor.timeframe_kitchen_charging"][:attributes][:device_class]
    assert_equal(-58, api.set["sensor.timeframe_kitchen_signal_strength"][:state])
    assert_equal "dBm", api.set["sensor.timeframe_kitchen_signal_strength"][:attributes][:unit_of_measurement]
    assert_equal "2026-12-01T14:50:00Z", api.set["sensor.timeframe_kitchen_last_seen"][:state]
    assert_equal "timestamp", api.set["sensor.timeframe_kitchen_last_seen"][:attributes][:device_class]
    assert_equal "on", api.set["binary_sensor.timeframe_kitchen_online"][:state]
  end

  test "charging and offline devices" do
    create_device(charging: true, last_connection_at: NOW - 2.hours)
    api = FakeApi.new

    publish(api)

    assert_equal "on", api.set["binary_sensor.timeframe_kitchen_charging"][:state]
    assert_equal "off", api.set["binary_sensor.timeframe_kitchen_online"][:state]
  end

  test "skips battery and signal sensors a device hasn't reported, and leaves out a missing firmware version" do
    create_device(battery_level: nil, rssi: nil, firmware_version: nil, model: "boox_mira")
    api = FakeApi.new

    assert_equal %w[sensor.timeframe_kitchen_last_seen binary_sensor.timeframe_kitchen_online], publish(api)
    refute api.set["sensor.timeframe_kitchen_last_seen"][:attributes].key?(:firmware_version)
  end

  test "skips devices that are unconfirmed or have never checked in" do
    create_device(name: "Pending", confirmed_at: nil)
    create_device(name: "Never", last_connection_at: nil)

    assert_empty publish(FakeApi.new)
  end

  test "names entities so they can't collide or be read back as display sensors" do
    other_location = test_location.account.locations.create!(name: "Cabin", latitude: 1, longitude: 1, time_zone: "UTC")
    create_device(name: "Living Room")
    second = create_device(name: "Living Room", location: other_location)
    create_device(name: "Top Left Shelf")
    unspellable = create_device(name: "台所")
    api = FakeApi.new

    publish(api)

    assert api.set.key?("sensor.timeframe_living_room_battery")
    assert api.set.key?("sensor.timeframe_living_room_#{second.id}_battery")
    assert api.set.key?("sensor.timeframe_device_top_left_shelf_battery")
    assert api.set.key?("sensor.timeframe_device_#{unspellable.id}_battery")
    assert_equal "台所 Battery", api.set["sensor.timeframe_device_#{unspellable.id}_battery"][:attributes][:friendly_name]
  end

  test "removes the old entities after a device is renamed" do
    device = create_device
    publish(FakeApi.new)

    device.update!(name: "Hallway")
    api = FakeApi.new
    publish(api)

    assert_includes api.removed, "sensor.timeframe_kitchen_battery"
    assert_includes api.removed, "binary_sensor.timeframe_kitchen_online"
    refute_includes api.removed, "sensor.timeframe_hallway_battery"
    assert api.set.key?("sensor.timeframe_hallway_battery")
  end

  test "retries a removal Home Assistant didn't confirm" do
    device = create_device
    publish(FakeApi.new)
    device.destroy!

    publish(FakeApi.new(remove_ok: false))
    api = FakeApi.new
    publish(api)

    assert_includes api.removed, "sensor.timeframe_kitchen_battery"
    third = FakeApi.new
    publish(third)
    assert_empty third.removed
  end

  test "a failed update doesn't count as a removed device" do
    create_device
    publish(FakeApi.new)

    failing = FakeApi.new(set_ok: ->(id) { id != "sensor.timeframe_kitchen_battery" })
    published = publish(failing)

    refute_includes published, "sensor.timeframe_kitchen_battery"
    assert_empty failing.removed
  end

  test "logs what it publishes once, and again when that changes" do
    device = create_device
    publish(FakeApi.new)
    publish(FakeApi.new)

    assert_equal 1, @log.string.scan("Publishing 5 entities to Home Assistant").size
    assert_includes @log.string, "sensor.timeframe_kitchen_battery, binary_sensor.timeframe_kitchen_charging"

    device.update!(rssi: nil)
    publish(FakeApi.new)
    assert_includes @log.string, "Publishing 4 entities to Home Assistant"
  end

  test "logs what Home Assistant rejected" do
    create_device
    publish(FakeApi.new(set_ok: ->(id) { id != "sensor.timeframe_kitchen_battery" }))

    assert_includes @log.string, "Home Assistant rejected sensor.timeframe_kitchen_battery: HTTP 400 {\"message\": \"Invalid state\"}"
  end

  test "logs when there's nothing to publish" do
    publish(FakeApi.new)

    assert_includes @log.string, "No paired device has checked in yet"
  end
end

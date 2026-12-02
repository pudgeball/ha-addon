# frozen_string_literal: true

# Publishes each paired device's health to Home Assistant as entities, so
# battery level, charging, Wi-Fi signal and last check-in can be graphed and
# used in automations (the job the TRMNL cloud integration did before devices
# talked to this add-on instead).
#
# Entities are written through Home Assistant's REST API (POST /api/states),
# which needs no setup but gives entities without a unique ID that disappear
# when Home Assistant restarts. config/scheduler.rb calls publish! every minute,
# which also brings them back within a minute of a restart. Home Assistant only
# records a change when the state or attributes differ, so re-sending the same
# reading adds nothing to history.
#
# Entity IDs come from the device name: a device named "Kitchen" gets
# sensor.timeframe_kitchen_battery and so on. When a device is renamed or
# removed, its old entities are removed from Home Assistant.
class HomeAssistantDeviceSensors
  PUBLISHED_KEY = "home_assistant_device_sensors/published_entity_ids"

  # Names the add-on reads from Home Assistant as sensor.timeframe_<name>*
  # (see HomeAssistantApi). A device whose name starts with one of these gets
  # a device_ prefix so its sensors aren't mistaken for one of them.
  RESERVED_PREFIXES = %w[top_left top_right weather_status daily_event].freeze

  class << self
    # What the last publish logged, so the log gets a line when the published
    # entities or Home Assistant's answers change (and once after each start)
    # rather than every minute.
    attr_accessor :last_logged
  end

  def initialize(api: HomeAssistantApi.new, store: Rails.cache, now: Time.current, logger: Rails.logger)
    @api = api
    @store = store
    @now = now
    @logger = logger
  end

  def publish!
    current = entities
    current_ids = current.map(&:first)

    published = []
    rejected = {}
    current.each do |entity_id, state, attributes|
      response = @api.set_state(entity_id, state, attributes)
      if HomeAssistantApi::SET_STATE_OK.include?(response.code)
        published << entity_id
      else
        rejected[entity_id] = "HTTP #{response.code} #{response.body.to_s.squish.truncate(200)}".strip
      end
    end

    # Keep a stale ID on the list until Home Assistant confirms it's gone, so
    # a failed delete is retried next minute.
    stale = previously_published - current_ids
    still_there = stale.reject { |entity_id| @api.remove_state(entity_id) }
    @store.write(PUBLISHED_KEY, current_ids + still_there)

    log_outcome(current_ids, rejected)
    published
  end

  # [entity_id, state, attributes] for every entity to publish.
  def entities
    slugs = {}
    devices.flat_map do |device|
      slug = unique_slug(device, slugs)
      device_entities(device, slug)
    end
  end

  private

  def devices
    Device.where.not(confirmed_at: nil).where.not(last_connection_at: nil).order(:id)
  end

  def device_entities(device, slug)
    base = "timeframe_#{slug}"
    common = {device_model: device.model_name_label}
    common[:firmware_version] = device.firmware_version if device.firmware_version.present?

    list = []

    unless device.battery_level.nil?
      list << ["sensor.#{base}_battery", device.battery_level.to_i, common.merge(
        friendly_name: "#{device.name} Battery",
        device_class: "battery",
        state_class: "measurement",
        unit_of_measurement: "%",
        icon: "mdi:#{device.battery_icon}",
        low_battery_warning: device.low_battery_warning?
      )]
      list << ["binary_sensor.#{base}_charging", on_off(device.charging?), common.merge(
        friendly_name: "#{device.name} Charging",
        device_class: "battery_charging"
      )]
    end

    unless device.rssi.nil?
      list << ["sensor.#{base}_signal_strength", device.rssi, common.merge(
        friendly_name: "#{device.name} Signal Strength",
        device_class: "signal_strength",
        state_class: "measurement",
        unit_of_measurement: "dBm"
      )]
    end

    list << ["sensor.#{base}_last_seen", device.last_connection_at.utc.iso8601, common.merge(
      friendly_name: "#{device.name} Last Seen",
      device_class: "timestamp"
    )]
    list << ["binary_sensor.#{base}_online", on_off(online?(device)), common.merge(
      friendly_name: "#{device.name} Online",
      device_class: "connectivity"
    )]

    list
  end

  # Matches Device#disconnected?: a device that hasn't checked in for an hour
  # (it wakes at least hourly, even overnight) is offline.
  def online?(device)
    device.last_connection_at >= @now - 1.hour
  end

  def on_off(value)
    value ? "on" : "off"
  end

  def unique_slug(device, taken)
    slug = device.name.to_s.parameterize(separator: "_")
    # Names in a script parameterize can't spell in Latin letters come out empty.
    slug = "device_#{device.id}" if slug.empty?
    slug = "device_#{slug}" if RESERVED_PREFIXES.any? { slug.start_with?(it) }
    # Names are only unique within a location.
    slug = "#{slug}_#{device.id}" if taken.key?(slug)
    taken[slug] = true
    slug
  end

  def log_outcome(ids, rejected)
    outcome = [ids, rejected]
    return if self.class.last_logged == outcome
    self.class.last_logged = outcome

    if ids.empty?
      @logger.info("[Device sensors] No paired device has checked in yet, so there's nothing to publish to Home Assistant")
    else
      @logger.info("[Device sensors] Publishing #{ids.size} entities to Home Assistant: #{ids.join(", ")}")
    end
    rejected.each do |entity_id, reason|
      @logger.warn("[Device sensors] Home Assistant rejected #{entity_id}: #{reason}")
    end
  end

  def previously_published
    Array(@store.read(PUBLISHED_KEY))
  end
end

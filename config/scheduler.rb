scheduler = Rufus::Scheduler.new

# Say which release is running, so the add-on log shows when an update landed.
addon_version =
  begin
    JSON.parse(File.read(Rails.root.join("config.json")))["version"]
  rescue
    "unknown version"
  end
Rails.logger.info("[Startup] Timeframe #{addon_version}")

# Each task logs how long it took (see TaskTimer). The startup tasks run once
# and log every run; the recurring ones are summed up once an hour, plus a line
# straight away for any run slower than a second or that fails, so the log
# isn't mostly "took 95ms" lines.
TASK_SUMMARY_SECONDS = 3600
timers = Hash.new do |hash, name|
  hash[name] = if name.start_with?("startup ")
    TaskTimer.new(name)
  else
    TaskTimer.new(name, summary_every: TASK_SUMMARY_SECONDS, slow_ms: 1000)
  end
end

api = HomeAssistantApi.new
api.fetch_config

# Fetch states every 2 seconds for near-real-time updates
scheduler.every "2s" do
  timers["2s fetch_states"].run { HomeAssistantApi.new.fetch_states }
  timers["2s broadcast_mira"].run { DeviceBroadcaster.broadcast_all_mira_devices }
end

# Fetch calendars and weather on startup
scheduler.in "5s" do
  api = HomeAssistantApi.new
  timers["startup fetch_calendars"].run { api.fetch_calendars }
  timers["startup fetch_year_calendars"].run { api.fetch_year_calendars }
  timers["startup fetch_weather"].run { api.fetch_weather }
  timers["startup calendar_import"].run { HomeAssistantCalendarImport.new(account: Account.first).call if Account.first }
  timers["startup broadcast_mira"].run { DeviceBroadcaster.broadcast_all_mira_devices }
  # Load the icon data now (a few MB of JSON) so the first icon suggestion on
  # the Events page doesn't pay for it.
  timers["startup warm_icon_matcher"].run { MdiIconMatcher.instance }
end

scheduler.every "5m" do
  timers["5m fetch_config"].run { HomeAssistantApi.new.fetch_config }
  timers["5m broadcast_mira"].run { DeviceBroadcaster.broadcast_all_mira_devices }
end

scheduler.every "1m" do
  timers["1m fetch_calendars"].run { HomeAssistantApi.new.fetch_calendars }
  timers["1m calendar_import"].run { HomeAssistantCalendarImport.new(account: Account.first).call if Account.first }
  timers["1m broadcast_mira (calendars)"].run { DeviceBroadcaster.broadcast_all_mira_devices }
end

# The Year template's calendars cover the next 12 months, so they're fetched
# less often than the short-range ones, but often enough that a newly added
# trip shows up within a refresh or two.
scheduler.every "15m" do
  timers["15m fetch_year_calendars"].run { HomeAssistantApi.new.fetch_year_calendars }
end

scheduler.every "1m" do
  timers["1m fetch_weather"].run { HomeAssistantApi.new.fetch_weather }
  timers["1m broadcast_mira (weather)"].run { DeviceBroadcaster.broadcast_all_mira_devices }
end

# Each device's battery, charging, signal and last check-in, as Home Assistant
# entities (see HomeAssistantDeviceSensors).
scheduler.every "1m" do
  timers["1m publish_device_sensors"].run { HomeAssistantDeviceSensors.new.publish! }
end

# The uptime heartbeat: one row per minute, on the minute (see UptimeCheck).
scheduler.cron "* * * * *" do
  timers["1m record_uptime"].run { RecordUptimeJob.record! }
end

scheduler.join

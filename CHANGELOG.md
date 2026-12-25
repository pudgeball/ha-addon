## [2.30.0] - 2026-12-24

### Added
- Update a TRMNL X's firmware over WiFi, without a cable. Its settings page shows the installed and latest versions, with a button to update. The display installs the update the next time it checks in, then restarts. Nothing is updated unless you press the button, and the display needs at least 30% battery or to be charging

## [2.29.0] - 2026-12-24

### Added
- Full moons are marked on the Portrait and Year layouts: a small moon beside the day's name in the week, and at the bottom of the day's column in the year. The add-on works out the dates itself, in the display's time zone, so there is nothing to set up

### Changed
- On the day of a full moon in the Portrait week, the wind is shown with the day's weather instead of beside its name
- The Year layout keeps the bottom of each month free for full moons, so its events sit a little higher, and are thinner in months with several at once. Three events at the same time still fit

## [2.26.1] - 2026-12-23

### Changed
- In the Portrait week, each day's events start at the top, level with the day's name, instead of being centered in the day
- Its small text, lines and temperature curve are darker, because light grays were too faint on the display
- The hour labels above its days are gone, and there is more space above each day and between its name and weather

### Fixed
- A clear day gets a sun in its daily forecast instead of a moon, which some weather services report for the whole day

## [2.26.0] - 2026-12-23

### Changed
- The Portrait layout on the TRMNL X and reTerminal E1003 is redesigned around the week. Displays already using it get the new look after updating, with nothing to switch. Events lasting more than a day run across the top as bars. Below them, each of the next seven days has its high and low and a curve of its hourly temperatures on the left, with its events on the right. Rain, snow and wind are marked with the day's weather instead of being listed as events, and the curve replaces the list of hourly conditions. A day whose weather has no hourly forecast shows just its high and low. When a banner is showing, the week shrinks to leave room for it. Landscape is unchanged
- Calendars are read nine days ahead instead of five, so layouts that show more than five days have all of their events

### Fixed
- Arrows in event titles are kept, so a flight reads "SFO→YVR" instead of "SFOYVR"

## [2.25.0] - 2026-12-23

### Added
- Choose which types of weather alert each device shows, in its settings (from upstream timeframe/ha-addon)

### Fixed
- The add-on's built-in database no longer takes TCP port 5432 on the Home Assistant host, so other services can use it (from upstream timeframe/ha-addon)

## [2.24.2] - 2026-12-12

### Changed
- The add-on log now says which version started, and lists the device entities sent to Home Assistant when the add-on starts and whenever that list changes. If Home Assistant turns one down, the log names the entity and Home Assistant's answer. Before, a rejected update left nothing in the log

## [2.24.1] - 2026-12-12

### Fixed
- The wind gust icon stays on the same line as its speed instead of wrapping apart
- Confirming a device name that contains an apostrophe works again

### Changed
- Synced with upstream timeframe/ha-addon, including newer rack, addressable and websocket-driver gems and engine support for the Apple Watch app (paired through timeframe.app, so it isn't offered when adding a device here)

## [2.24.0] - 2026-12-01

### Added
- Events with "playdate" in the title get a teddy-bear icon, and "Blossoms of Light" events get string lights

### Fixed
- `timeframe-` tokens (title, icon, countdown and the rest) are found in HTML calendar descriptions, one per line, and the rest of the description's notes are left alone
- Precipitation icons stay on the same line as their amounts instead of wrapping apart
- A screenshot that fails is retried again instead of being skipped until the next scheduled capture

### Changed
- Updated to Ruby 4.0.10 and newer Rails and gem versions (from upstream timeframe/ha-addon)

## [2.23.0] - 2026-12-01

### Added
- Each paired display now shows up in Home Assistant as entities: battery level, charging, Wi-Fi signal, last check-in, and online/offline. A device named "Kitchen" gets `sensor.timeframe_kitchen_battery` and so on, updated every minute. This replaces the battery tracking the TRMNL integration gave before devices talked to the add-on directly. Renaming or removing a device removes its old entities

## [2.22.2] - 2026-11-14

### Fixed
- Tapping back (left) on a TRMNL X touch bar works. The add-on never saw back taps, and its reply didn't tell the firmware to show anything, so the arrow stayed up and the screen didn't change. With two pages, back now switches to the other page, like next
- The first tap after an add-on update no longer waits several seconds for a new screenshot. Both pages are now recaptured for every device when the add-on starts, even if its next scheduled capture is already queued
- A tap the device sends again because a slow answer took too long no longer flips the page back. Any answer of 3 seconds or more now counts as slow, down from 10, which matches the TRMNL X on firmware 1.8.19

## [2.22.1] - 2026-11-14

### Fixed
- Quick touch bar taps on a TRMNL X with firmware 1.8.19 flip between the week and the Year page again. That firmware stays awake after a tap and asks again on every tap, and taps seconds apart were mistaken for the device retrying, so the page stayed put. A repeat press now only counts as a retry when the last answer was slow enough (10 seconds or more) for the device to have given up on it

## [2.22.0] - 2026-11-11

### Added
- New device option, "Show both °F and °C": each forecast temperature is followed by the same reading in the other unit, smaller and in gray (72° 22°). It covers the current temperature, the daily high and low, and the hourly temperatures on every layout. Off by default; the main unit still comes from Settings

## [2.21.3] - 2026-11-11

### Fixed
- Event titles keep accented and non-English letters: "Pokémon" no longer shows as "Pokmon", and titles in Japanese, Russian, Greek and other scripts are no longer deleted. Emoji and invisible characters are still removed. Screenshotted devices don't have Japanese, Chinese or Korean fonts yet, so those titles show as boxes there

## [2.21.2] - 2026-11-09

### Changed
- The add-on log is about 90% shorter. Background tasks (fetching calendars, weather and states) now log one summary line per task an hour instead of a line every minute, plus a line straight away for any run slower than a second or that fails. The once-a-minute uptime heartbeat no longer goes through the job queue, which logged four lines for it every minute. Screenshot, device and error lines are unchanged

## [2.21.1] - 2026-11-09

### Fixed
- A TRMNL press no longer flips straight back when the device retries a slow response: a second press within 15 seconds of the last poll counts as that retry and keeps the page it asked for

### Added
- The add-on log now says what changed on the page each time a new screenshot is taken (the first few lines of HTML removed and added), so a redraw that looks the same on the panel can be traced to its cause

## [2.21.0] - 2026-11-08

### Changed
- Pressing a TRMNL button (or picking Next Screen from the TRMNL X touchbar menu) now checks for changes before answering, so a calendar event added since the last quarter-hour update shows up straight away. When nothing has changed the device keeps its current image and doesn't redraw
- The Year page stays up when the device wakes on its own schedule: it refreshes in place instead of going back to the week, until you press again to go back

## [2.20.1] - 2026-11-08

### Fixed
- The Year view on TRMNL X and reTerminal E1003 is easier to read: the hatching over past days, the lines between days, weekend shading and month dividers are darker, so they no longer wash out on the e-paper panel

## [2.20.0] - 2026-11-08

### Changed
- Regenerating a screenshot is much faster (about 2s instead of 6-10s on a Home Assistant box): the screenshot browser stays open for two minutes between captures instead of starting and quitting each time, the display page is built once per capture instead of twice, and the TRMNL X / reTerminal E1003 greyscale conversion does less work
- The settings preview, Status page and device settings open faster: Home Assistant data is read once per page instead of 100+ times, the device settings page no longer asks Home Assistant for every calendar's icon on each load, and the Status page's calendar and forecast tables load when you open them
- Less background work: the realtime display check is skipped when there are no Mira displays, the calendar import reuses the calendar list the calendar fetch just loaded, and event icon suggestions are looked up once per title, when an event is opened
- The add-on log is shorter (info level, no line per database query) and now shows how long each screenshot and background task takes

### Fixed
- Home screen cards no longer crop TRMNL X and reTerminal E1003 screenshots to a square
- A low-battery charge reminder now counts as a change, so the screenshot updates when it appears
- The settings preview asks browsers that darken pages on their own (such as Safari's Adaptive Dark Mode) to keep it light

## [2.19.1] - 2026-11-08

### Fixed
- Opening Timeframe from the Home Assistant sidebar no longer risks broken buttons and menus: the page's JavaScript could be requested from Home Assistant's own address instead of the add-on's if the add-on had first been opened directly by IP and port (or the reverse, breaking the direct page) since it last started

## [2.19.0] - 2026-11-08

### Added
- Devices with the Year view turned on have a Year tab next to Screenshot in their settings, showing the Year page's image with its own Regenerate button, so you can capture a fresh one any time instead of waiting for the next refresh. The tab appears as soon as you turn the Year view on, without reloading the page

## [2.18.0] - 2026-11-08

### Changed
- TRMNL and other polling displays now update on the quarter hour: they wake a minute after :00, :15, :30 and :45 instead of every 15 minutes from whenever they last checked in, and the screen image is captured just after the quarter hour so it's current when the device fetches it (at midnight, the new date shows at 00:01)
- Overnight (23:00–05:00) displays wake about every 45 minutes on a quarter hour, then at 05:01 to resume the daytime schedule

## [2.17.3] - 2026-11-08

### Fixed
- Year view: today's date is highlighted again in the row of dates at the top
- Year view: only single-day events show a date badge; when a longer event spills a day or two into the next month, that month shows a short continuation bar with the event's name beside it
- Year view: events that continue into the next month keep the same order there, instead of swapping places

## [2.17.2] - 2026-11-08

### Fixed
- The Year view now flips on real touch bar taps on TRMNL firmware 1.8.18 and later: a right tap or the menu's Next screen flips between the main layout and the Year view, and a left tap goes back. Scheduled refreshes, reboots and setup always show the main layout, so the Year view no longer appears on its own after a restart
- Screen images use the filename format TRMNL firmware expects, so the device keeps both the main and Year screens and can step back without a download
- If the Year view can't be captured, the device shows the main layout instead of an error
- The TRMNL pairing screen no longer points to timeframe.app; it says to enter the code in your Timeframe dashboard

### Changed
- Device check-ins log the firmware's wake reason and version, to help diagnose touch bar issues

## [2.17.1] - 2026-11-08

### Fixed
- Regenerating a device screenshot now works when Timeframe is opened directly (by IP address or hostname) rather than through the Home Assistant sidebar: screenshots are always taken from the add-on's own address

## [2.17.0] - 2026-11-08

### Added
- Year layout for the TRMNL X and reTerminal E1003: the current month and the next 11 as rows with days 1–31 across, showing trips, holidays and other multi-day events as bars. Single-day events show too when their description includes `timeframe-year`. Today is a column of polka dots.
- "Year view on button press" device setting: pressing the TRMNL X's button flips to the Year layout, and the display returns to its main layout at the next scheduled refresh.
- The Status page lists how many events each calendar returned for the Year layout, and the latest one.

## [2.16.1] - 2026-11-07

### Fixed
- Regenerating a device screenshot from the Home Assistant sidebar panel no longer captures a 404 page
- The Regenerate button always takes a fresh screenshot, even when the display content hasn't changed

## [2.16.0] - 2026-11-07

### Changed
- The dashboard now works on desktop-width screens: wider pages, a top navigation bar in place of the bottom bar, and device cards in a multi-column grid. The mobile layout is unchanged.

## [2.15.1] - 2026-11-07

Fork of Timeframe maintained at https://github.com/pudgeball/ha-addon.

### Fixed
- Events, Status and device renders no longer crash with `unknown keyword: :status` when Home Assistant calendar events include fields Timeframe doesn't use
- Sidebar panel now works through Home Assistant ingress: styles and icons load, and the Events, Settings, and Status links no longer 404

## [2.15.0] - 2026-08-06

### Added
- Guided onboarding flow that walks through creating and pairing devices
- Events page to customize individual calendar events: set a custom icon, title, or countdown, add a banner, hide an event, or show it only on specific devices
- Icon picker for calendars and events, with automatic icon suggestions
- Battery level display for supported devices
- Mobile bottom navigation
- reTerminal E1003 landscape layout

### Changed
- Admin and settings pages redesigned (migrated to Tailwind and Stimulus)
- Expanded icon mappings, including holidays
- Overnight refreshes run less frequently to save battery

### Fixed
- Duplicate work from background jobs running more than once

## [2.14.0] - 2026-06-11

### Added
- New "1-Day" template: single-day landscape layout with daily weather, clothing forecast, and events
- Per-calendar selection on device settings: choose which Home Assistant calendars contribute events to a device (all included by default), with an optional per-calendar keyword filter to only show matching events
- Per-hour selection for hourly conditions: pick exactly which hours show temperature/conditions events
- Configurable wind gust threshold per device
- Standalone Docker container support: run Timeframe outside the Home Assistant add-on via `docker-compose`, configured entirely through environment variables (including a remote Home Assistant URL)
- Page titles on web pages

### Changed
- Settings option labels simplified (e.g. "Show Icons" → "Icons", "Show Hourly Temperature Events" → "Hourly Conditions"); "Hide Dates" inverted to "Dates"
- Hourly conditions, precipitation, and wind toggles are hidden on the two-day template

### Fixed
- Screenshot service deadlock that could cause screenshot generation to hang
- Device preview and screenshot rotation for reTerminal E1003 and TRMNL X devices

### Removed
- 8-day template

## [2.13.0] - 2026-05-26

### Added
w- Individual toggles for precipitation and wind events on two-day and three-day templates (previously a single "Show Weather Events" toggle controlled both)
- "Hide Current Day After Time" option on two-day template: automatically advances to show tomorrow once the configured time passes (default 6:00 PM)
- Granular weather event toggles now respect the legacy `show_weather_events=false` setting for existing devices

### Changed
- Two-day template title wrapping is now suppressed when titles fit on a single line
- Two-day and three-day templates use a compact time format

### Fixed
- Deleting a device from the settings page redirected back to the now-deleted settings URL (404); now redirects to the dashboard with a confirmation notice

## [2.12.0] - 2026-05-18

### Added
- Device settings page with full configuration, preview, and screenshot management
- "Configure" button on device cards replaces the dropdown menu
- Live preview on settings page with date/time picker and prev/next day navigation
- Screenshot card with inline regenerate button (async, no page navigation)
- Device rename functionality on settings page
- Per-device event filter: comma-separated keywords to show only matching calendar events
- Precipitation probability percentage shown in precip event labels (e.g. "Rain 0.5\" 60%")
- Toggle to show/hide icons on two-day and three-day templates
- Auto-assign icons option (conditional on show icons being enabled)

### Changed
- Device card footer now shows "Updated X ago" instead of device model name
- Precipitation event threshold lowered from 20% to 10%
- Preview page removed as standalone route; functionality moved into settings page

### Fixed
- Clothing forecast: daily high guardrail prevents shorts recommendation when daily forecast high is below threshold
- Multi-day event denominator: non-daily events spanning multiple days now correctly show "1/2", "2/2" instead of "1/1", "2/1"
- CSS specificity fix for time column padding on two-day template
- Icon padding-left removed on two-day and three-day templates
- Allow `%` character in event summaries (was stripped by sanitization)

## [2.11.0] - 2026-05-16

### Added
- TRMNL X device support
- Clothing forecast (shorts/pants recommendation based on morning temperature)
- "Show all events" option on three-day template
- Weather event times and precipitation/wind ranges shown on three-day template

### Changed
- Three-day template layout: events rendered in a table with times, word-wrap instead of truncation
- Two-day template changed from "2-Day Portrait" to "2-Day" landscape layout
- Daily events now use timezone-aware day boundaries
- `DeviceEvent#all_day?` uses local timezone for midnight checks

### Fixed
- Hourly weather events not rendering when HA reports timestamps with `+00:00` instead of `Z` (e.g. Met.no)
- Precipitation events skipped when integration omits `precipitation_probability` (e.g. Met.no); now falls back to precipitation amount and condition
- Wind events skipped when integration omits `wind_gust_speed` (e.g. Met.no); now falls back to `wind_speed`
- Calendar events with blank UIDs now get a deterministic fallback ID
- Timezone handling for daily event start/end times
- Duplicate icon/label pairs in sensor displays
- Expiring pairing codes
- Setup flow compatibility issues
- Performance loading in production

## [2.10.0] - 2026-05-05

### Added
- Eight-day 1080p display template
- Battery level display on device cards
- Daily precipitation totals (rain/snow) shown on daily weather summary with icons
- Daily max wind gust shown on weather summary when ≥ 20mph

### Changed
- Pairing page moved to `/pair`

### Fixed
- Two-day template alignment; allow hiding dates via device configuration
- Image outline on calendar event attachments
- Realtime display refresh handling improvements
- Precip events with negligible amounts (rounding to 0.0) are no longer shown
- Fixed daily precipitation calculation for snow (snowfallAmount is depth, not liquid equivalent)

## [2.9.6] - 2026-04-29

### Fixed
- Fix docker build

## [2.9.5] - 2026-04-29

### Fixed
- Fix docker build

## [2.9.4] - 2026-04-29

### Fixed
- Fix docker build

## [2.9.3] - 2026-04-29

### Fixed
- Enable rails logging to aid in debugging

## [2.9.2] - 2026-04-29

### Fixed
- Fix docker build

## [2.9.1] - 2026-04-29

### Fixed
- Fix docker build

## [2.9.0] - 2026-04-29

### Added
- Two-day portrait display template for TRMNL and reTerminal E1001
- TRMNL API: capture device telemetry (firmware version, battery, RSSI) from request headers
- TRMNL API: added missing response fields (status, firmware_url, temperature_profile)
- Boox Mira 13.3" device support

### Fixed
- Fixed timezone handling in display templates (Date.current → timezone-aware)
- Deleting a device now destroys associated pending devices

## [2.8.0] - 2026-04-14

### Added
- Support label-less icons

## [2.7.0] - 2026-04-12

### Fixed
- Fix Postgres misconfiguration

## [2.6.0] - 2026-04-12

### Fixed
- Fixed broken docker build

## [2.5.0] - 2026-04-12

### Fixed
- Fixed broken docker build

## [2.4.0] - 2026-04-12

### Changed
- Split up repository to only include single-tenant functionality.

## [2.3.0] - 2026-04-07

### Fixed
- Fix bug where weather and calendar data was marked unhealthy and thus hidden before refresh interval.

## [2.2.0] - 2026-04-07

### Changed
- Display routes are now named `*/devices/*`.

## [2.1.0] - 2026-04-07

### Changed
- Move internal display route to be nested under location.

## [2.0.7] - 2026-04-06

### Fixed
- Fixed bug in Dockerfile that prevented build from working in Home Assistant.

## [2.0.6] - 2026-04-06

### Fixed
- Fixed bug in Dockerfile that prevented build from working in Home Assistant.

## [2.0.5] - 2026-04-06

### Fixed
- Fixed bug in Dockerfile that prevented build from working in Home Assistant.

## [2.0.4] - 2026-04-06

### Fixed
- Fixed bug in Dockerfile that prevented build from working in Home Assistant.

## [2.0.3] - 2026-04-06

### Fixed
- Fixed bug in Dockerfile that prevented build from working in Home Assistant.

## [2.0.2] - 2026-04-06

### Fixed
- Fixed bug in Dockerfile that prevented build from working in Home Assistant.

## [2.0.1] - 2026-04-06

### Fixed
- Fixed bug in Dockerfile that prevented build from working in Home Assistant.

## [2.0.0] - 2026-04-06

_Lots of breaking changes in this release, most notably moving the repository to [https://](https://github.com/timeframe/timeframe)._

### Added
- Token-authenticated display URLs for Visionect devices (`/d/:id?key=...`)
- Signed, expiring screenshot URLs for TRMNL devices (1-minute SGID)
- Rack::Attack rate limiting on display and pairing endpoints
- Device card grid with live preview on dashboard
- Confirmation modals for device deletion and URL regeneration
- Re-pair flow for Boox devices with disconnection detection (>1 hour)
- Device session tokens for Boox displays (one session per device)
- Action Cable with PostgreSQL adapter for real-time Mira display updates
- DisplayBroadcaster: push-based updates triggered by HA state changes
- Client-side clock, date, and top-of-hour flash for Mira displays
- Status page at `/status` for Home Assistant API diagnostics

### Changed
- Pairing and confirmation codes are now 6-digit numeric (were alphanumeric). Pairing codes expire after 15 minutes.
- Display templates are now stateless (all logic in DisplayContent/DemoDisplayContent)
- Mira polling replaced with Action Cable push (was 86,400 requests/day)

### Security
- Display URLs require authentication (session or token)
- Rack::Attack rate limiting on token displays and pairing
- Identical 401 responses prevent display enumeration
- Referrer-Policy: no-referrer on token display responses
- Device session tokens scoped per-device, rotated on re-pair

# frozen_string_literal: true

require "net/http"

# Finds TRMNL's latest firmware for the TRMNL X and keeps a checked copy of it,
# which the display downloads from here.
#
# The display installs whatever it is sent: it doesn't check that a file was
# built for its model, and it can't roll back by itself. So only files from
# TRMNL's own TRMNL X folder are accepted, and each is checked before it is kept
# and again before it is served.
class TrmnlXFirmware
  class Error < StandardError; end

  API_URL = "https://trmnl.com/api/firmware/v2"
  API_MODEL = "v2"
  CHIP_FAMILY = "ESP32-S3"
  FILE_HOST = "trmnl-fw.s3.us-east-2.amazonaws.com"
  FILE_PATH = %r{\A/trmnl_x/[A-Za-z0-9._-]+\.bin\z}
  VERSION_FORMAT = /\A\d{1,3}\.\d{1,3}\.\d{1,3}\z/

  # Layout of an ESP32 app image: a header, then the app's description, and the
  # SHA-256 of everything before it as the last 32 bytes.
  IMAGE_MAGIC = 0xE9
  ESP32_S3_CHIP_ID = 9
  PROJECT_NAME = "trmnl-firmware"
  MIN_BYTES = 320
  MAX_BYTES = 0x300000 # the display's app partition

  MAX_API_BYTES = 1.megabyte
  DOWNLOAD_SECONDS = 60
  NETWORK_ERRORS = [
    SocketError, SystemCallError, IOError, Timeout::Error, OpenSSL::SSL::SSLError,
    Net::ProtocolError, Net::HTTPBadResponse
  ].freeze

  # /data is the add-on's persistent storage.
  class_attribute :directory, default: (Rails.env.production? ? "/data/firmware/trmnl_x" : Rails.root.join("tmp/firmware/trmnl_x").to_s)

  class << self
    def version?(version)
      VERSION_FORMAT.match?(version.to_s)
    end

    # Whether version is older than target. False when either isn't a plain
    # x.y.z version, such as a development build.
    def older?(version, target)
      return false unless version?(version) && version?(target)

      (version.split(".").map(&:to_i) <=> target.split(".").map(&:to_i)).negative?
    end

    # The release found by the last successful check: {version:, url:,
    # checked_at:}, or nil before the first one.
    def latest
      saved = JSON.parse(File.read(latest_file))
      release(saved).merge(checked_at: Time.iso8601(saved["checked_at"].to_s))
    rescue Errno::ENOENT
      nil
    rescue JSON::ParserError, TypeError, ArgumentError, SystemCallError, Error => e
      Rails.logger.warn("[Firmware] Ignoring the saved release: #{e.message}")
      nil
    end

    # Asks TRMNL for the latest release and remembers it.
    def check!
      record = JSON.parse(http_get(API_URL, limit: MAX_API_BYTES))
      record = record["data"] if record.is_a?(Hash)
      unless record.is_a?(Hash) && record["model"] == API_MODEL && record["chip_family"] == CHIP_FAMILY
        raise Error, "TRMNL's answer wasn't about the TRMNL X"
      end

      found = release("version" => record["latest"], "url" => record["url"])
      save(latest_file, found.merge(checked_at: Time.current.utc.iso8601).to_json)
      Rails.logger.info("[Firmware] Latest TRMNL X firmware is #{found[:version]}")
      found
    rescue JSON::ParserError
      raise Error, "TRMNL's answer couldn't be read"
    end

    # Downloads a release unless a good copy is already here.
    def download!(release)
      return if available?(release[:version])

      bytes = http_get(release[:url], limit: MAX_BYTES)
      verify!(bytes, release[:version])
      save(file(release[:version]), bytes)
      Rails.logger.info("[Firmware] Downloaded TRMNL X firmware #{release[:version]} (#{bytes.bytesize} bytes)")
    end

    def available?(version)
      read(version)
      true
    rescue Error
      false
    end

    # The file for a version, checked again. A bad copy is deleted.
    def read(version)
      raise Error, "#{version.inspect} isn't a firmware version" unless version?(version)

      bytes = File.binread(file(version))
      begin
        verify!(bytes, version)
      rescue Error => e
        Rails.logger.error("[Firmware] Deleting the copy of #{version}: #{e.message}")
        FileUtils.rm_f(file(version))
        raise
      end
      bytes
    rescue SystemCallError
      raise Error, "The firmware file is missing"
    end

    def delete_except(versions)
      keep = versions.map { |version| file(version) }
      FileUtils.rm_f(Dir.glob(File.join(directory, "*.bin")) - keep)
    end

    def verify!(bytes, version)
      problem = if bytes.bytesize < MIN_BYTES then "it is too small"
      elsif bytes.bytesize >= MAX_BYTES then "it is too big for the display"
      elsif bytes.getbyte(0) != IMAGE_MAGIC then "it isn't firmware"
      elsif bytes.byteslice(12, 2).unpack1("v") != ESP32_S3_CHIP_ID then "it is for a different chip"
      elsif bytes.getbyte(23) != 1 || bytes.byteslice(-32, 32) != Digest::SHA256.digest(bytes.byteslice(0, bytes.bytesize - 32))
        "it is damaged"
      elsif bytes.byteslice(80, 32).unpack1("Z*") != PROJECT_NAME.b then "it isn't TRMNL firmware"
      elsif bytes.byteslice(48, 32).unpack1("Z*") != "v#{version}".b then "it is a different version"
      end
      raise Error, "The firmware file can't be used: #{problem}" if problem
    end

    # No redirects: the file has to come from the address that was checked.
    def http_get(url, limit:)
      uri = URI.parse(url)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + DOWNLOAD_SECONDS
      body = "".b
      request = Net::HTTP::Get.new(uri, "User-Agent" => "Timeframe", "Accept-Encoding" => "identity")
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 20) do |http|
        http.request(request) do |response|
          raise Error, "#{uri.host} answered #{response.code}" unless response.code == "200"

          response.read_body do |chunk|
            body << chunk
            raise Error, "The answer from #{uri.host} is too big" if body.bytesize > limit
            raise Error, "#{uri.host} took too long" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
          end
        end
      end
      body
    rescue *NETWORK_ERRORS => e
      Rails.logger.warn("[Firmware] #{uri.host} failed: #{e.class}: #{e.message}")
      raise Error, "Couldn't reach #{uri.host}"
    end

    private

    def release(record)
      version, url = record.values_at("version", "url")
      raise Error, "TRMNL's answer has no usable version" unless version.is_a?(String) && version?(version)
      raise Error, "TRMNL's answer has an unexpected download address" unless url.is_a?(String) && trusted_url?(url)

      {version: version, url: url}
    end

    def trusted_url?(url)
      uri = URI.parse(url)
      uri.scheme == "https" && uri.host == FILE_HOST && uri.port == 443 && uri.userinfo.nil? &&
        uri.query.nil? && FILE_PATH.match?(uri.path)
    rescue URI::InvalidURIError
      false
    end

    def latest_file
      File.join(directory, "latest.json")
    end

    def file(version)
      File.join(directory, "#{version}.bin")
    end

    # Written beside the real file and moved into place, so a crash can't leave
    # half a file.
    def save(path, content)
      FileUtils.mkdir_p(directory)
      temporary = "#{path}.#{SecureRandom.hex(4)}.tmp"
      File.open(temporary, "wb") do |f|
        f.write(content)
        f.fsync
      end
      File.rename(temporary, path)
    rescue SystemCallError => e
      raise Error, "Couldn't save the firmware file: #{e.message}"
    ensure
      FileUtils.rm_f(temporary) if temporary
    end
  end
end

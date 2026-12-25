# frozen_string_literal: true

# Firmware files in the real format with invented contents, kept in a folder of
# their own for each test.
module FirmwareTestHelper
  def before_setup
    @previous_firmware_directory = TrmnlXFirmware.directory
    TrmnlXFirmware.directory = Dir.mktmpdir("firmware")
    super
  end

  def after_teardown
    FileUtils.rm_rf(TrmnlXFirmware.directory)
    TrmnlXFirmware.directory = @previous_firmware_directory
    super
  end

  def firmware_image(version: "1.8.22", magic: 0xE9, chip: 9, hashed: 1, project: "trmnl-firmware", size: 2048)
    bytes = "\0".b * (size - 32)
    bytes.setbyte(0, magic)
    bytes[12, 2] = [chip].pack("v")
    bytes.setbyte(23, hashed)
    bytes[48, 32] = ["v#{version}"].pack("a32")
    bytes[80, 32] = [project].pack("a32")
    bytes + Digest::SHA256.digest(bytes)
  end

  def firmware_url(version = "1.8.22")
    "https://trmnl-fw.s3.us-east-2.amazonaws.com/trmnl_x/FW#{version}.bin"
  end

  def firmware_record(version: "1.8.22", url: firmware_url(version), **overrides)
    {data: {model: "v2", label: "TRMNL X", chip_family: "ESP32-S3", latest: version, url: url, versions: []}.merge(overrides)}.to_json
  end

  # Finds and downloads a release without touching the network.
  def install_firmware_release(version = "1.8.22")
    TrmnlXFirmware.stub(:http_get, firmware_record(version: version)) { TrmnlXFirmware.check! }
    TrmnlXFirmware.stub(:http_get, firmware_image(version: version)) { TrmnlXFirmware.download!(TrmnlXFirmware.latest) }
  end
end

# frozen_string_literal: true

require "test_helper"
require "socket"
require TimeframeCore::Engine.root.join("test/firmware_test_helper").to_s

class TrmnlXFirmwareTest < ActiveSupport::TestCase
  include FirmwareTestHelper

  test "compares versions by number" do
    assert TrmnlXFirmware.older?("1.8.9", "1.8.22")
    assert TrmnlXFirmware.older?("1.8.22", "2.0.0")
    refute TrmnlXFirmware.older?("1.8.22", "1.8.22")
    refute TrmnlXFirmware.older?("1.9.0", "1.8.22")
  end

  test "never calls an unknown or development version older" do
    [nil, "", "1.8", "1.8.19-dev", "1.8.19\n", "../1.8.19"].each { |version| refute TrmnlXFirmware.older?(version, "1.8.22"), version.inspect }
    refute TrmnlXFirmware.older?("1.8.19", nil)
  end

  test "remembers the latest release" do
    assert_nil TrmnlXFirmware.latest
    freeze_time do
      TrmnlXFirmware.stub(:http_get, firmware_record) { TrmnlXFirmware.check! }
      assert_equal({version: "1.8.22", url: firmware_url, checked_at: Time.current}, TrmnlXFirmware.latest)
    end
  end

  test "keeps the last good release when a check fails" do
    install_firmware_release
    TrmnlXFirmware.stub(:http_get, ->(*, **) { raise TrmnlXFirmware::Error, "down" }) do
      assert_raises(TrmnlXFirmware::Error) { TrmnlXFirmware.check! }
    end
    assert_equal "1.8.22", TrmnlXFirmware.latest[:version]
  end

  test "rejects answers that aren't a TRMNL X release" do
    bad = {
      "not json" => "<html>",
      "a list" => "[]",
      "no record" => "{}",
      "another model" => firmware_record(model: "og_png"),
      "another chip" => firmware_record(chip_family: "ESP32-C3"),
      "no version" => firmware_record(latest: nil),
      "a path as version" => firmware_record(latest: "../../1.8.22"),
      "no address" => firmware_record(url: nil),
      "plain http" => firmware_record(url: firmware_url.sub("https", "http")),
      "another host" => firmware_record(url: "https://example.com/trmnl_x/FW1.8.22.bin"),
      "another port" => firmware_record(url: firmware_url.sub(".com/", ".com:444/")),
      "a login" => firmware_record(url: firmware_url.sub("https://", "https://a@")),
      "a query" => firmware_record(url: "#{firmware_url}?a=1"),
      "another model's folder" => firmware_record(url: firmware_url.sub("trmnl_x", "trmnl_og")),
      "a way out of the folder" => firmware_record(url: firmware_url.sub("trmnl_x/", "trmnl_x/../trmnl_og/")),
      "a broken address" => firmware_record(url: "https://exa mple")
    }
    bad.each do |name, answer|
      TrmnlXFirmware.stub(:http_get, answer) { assert_raises(TrmnlXFirmware::Error, name) { TrmnlXFirmware.check! } }
      assert_nil TrmnlXFirmware.latest, name
    end
  end

  test "ignores a damaged saved release" do
    ["{", "[]", {version: "1.8.22", url: firmware_url}.to_json, {version: "x"}.to_json].each do |content|
      File.write(File.join(TrmnlXFirmware.directory, "latest.json"), content)
      assert_nil TrmnlXFirmware.latest, content
    end
  end

  test "downloads a release once" do
    install_firmware_release
    assert_equal firmware_image, TrmnlXFirmware.read("1.8.22")
    TrmnlXFirmware.stub(:http_get, ->(*, **) { flunk "downloaded again" }) { TrmnlXFirmware.download!(TrmnlXFirmware.latest) }
    assert_empty Dir.glob(File.join(TrmnlXFirmware.directory, "*.tmp"))
  end

  test "keeps no file that fails a check" do
    damaged = firmware_image
    damaged.setbyte(1000, 1)
    bad = {
      "too small" => "\xE9".b,
      "too big" => firmware_image(size: 0x300000),
      "isn't firmware" => firmware_image(magic: 0x3C),
      "different chip" => firmware_image(chip: 5),
      "is damaged" => damaged,
      "damaged" => firmware_image(hashed: 0),
      "isn't TRMNL firmware" => firmware_image(project: "other"),
      "different version" => firmware_image(version: "1.8.21")
    }
    bad.each do |message, bytes|
      TrmnlXFirmware.stub(:http_get, bytes) do
        error = assert_raises(TrmnlXFirmware::Error, message) { TrmnlXFirmware.download!({version: "1.8.22", url: firmware_url}) }
        assert_includes error.message, message
      end
      assert_empty Dir.glob(File.join(TrmnlXFirmware.directory, "*")), message
    end
  end

  test "deletes a copy that was damaged after it was saved" do
    install_firmware_release
    path = File.join(TrmnlXFirmware.directory, "1.8.22.bin")
    File.binwrite(path, firmware_image.byteslice(0, 1500))
    refute TrmnlXFirmware.available?("1.8.22")
    refute File.exist?(path)
  end

  test "reads only version numbers" do
    assert_raises(TrmnlXFirmware::Error) { TrmnlXFirmware.read("../latest") }
    refute TrmnlXFirmware.available?("1.8.22")
  end

  test "deletes files that aren't in use" do
    install_firmware_release("1.8.21")
    install_firmware_release("1.8.22")
    TrmnlXFirmware.delete_except(["1.8.22"])
    assert_equal ["1.8.22.bin", "latest.json"], Dir.children(TrmnlXFirmware.directory).sort
  end

  test "reports a folder it can't write to" do
    blocked = File.join(TrmnlXFirmware.directory, "file")
    File.write(blocked, "")
    previous = TrmnlXFirmware.directory
    TrmnlXFirmware.directory = File.join(blocked, "firmware")
    TrmnlXFirmware.stub(:http_get, firmware_image) do
      error = assert_raises(TrmnlXFirmware::Error) { TrmnlXFirmware.download!({version: "1.8.22", url: firmware_url}) }
      assert_includes error.message, "Couldn't save"
    end
  ensure
    TrmnlXFirmware.directory = previous
  end

  test "requests say nothing about this install" do
    request = with_server("200 OK", "hello") { |url| assert_equal "hello", TrmnlXFirmware.http_get(url, limit: 5) }
    assert_includes request, "User-Agent: Timeframe\r\n"
    refute_match(/^(Cookie|Referer|Authorization|From):/i, request)
  end

  test "requests don't follow redirects or accept too much" do
    with_server("302 Found", "") { |url| assert_includes assert_raises(TrmnlXFirmware::Error) { TrmnlXFirmware.http_get(url, limit: 5) }.message, "302" }
    with_server("200 OK", "123456") { |url| assert_includes assert_raises(TrmnlXFirmware::Error) { TrmnlXFirmware.http_get(url, limit: 5) }.message, "too big" }
  end

  test "requests give up after a while" do
    with_server("200 OK", "hello") do |url|
      times = [0, TrmnlXFirmware::DOWNLOAD_SECONDS + 1]
      real = Process.method(:clock_gettime)
      # Only this class's readings (no unit argument) are replaced.
      clock = ->(*args) { (args == [Process::CLOCK_MONOTONIC] && caller_locations.any? { |l| l.path.end_with?("trmnl_x_firmware.rb") } && times.any?) ? times.shift : real.call(*args) }
      TrmnlXFirmware.const_set(:Process, Module.new { const_set(:CLOCK_MONOTONIC, ::Process::CLOCK_MONOTONIC) }.tap { |m| m.define_singleton_method(:clock_gettime, &clock) })
      assert_includes assert_raises(TrmnlXFirmware::Error) { TrmnlXFirmware.http_get(url, limit: 5) }.message, "too long"
    ensure
      TrmnlXFirmware.send(:remove_const, :Process)
    end
  end

  test "an unreachable server is an ordinary error" do
    port = TCPServer.open("127.0.0.1", 0) { |s| s.addr[1] }
    error = assert_raises(TrmnlXFirmware::Error) { TrmnlXFirmware.http_get("http://127.0.0.1:#{port}/", limit: 5) }
    assert_includes error.message, "Couldn't reach"
  end

  private

  # Answers one request and returns what was asked.
  def with_server(status, body)
    server = TCPServer.new("127.0.0.1", 0)
    request = +""
    thread = Thread.new do
      client = server.accept
      while (line = client.gets) && line != "\r\n"
        request << line
      end
      client.write("HTTP/1.1 #{status}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
      client.close
    end
    yield "http://127.0.0.1:#{server.addr[1]}/"
    thread.join(5)
    request
  ensure
    server&.close
  end
end

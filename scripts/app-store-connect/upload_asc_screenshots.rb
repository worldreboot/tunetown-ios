require "base64"
require "digest"
require "json"
require "net/http"
require "openssl"
require "optparse"
require "time"
require "uri"

ROOT = File.expand_path("../..", __dir__)
ENV_FILE = File.join(ROOT, ".asc.env")
API_BASE = "https://api.appstoreconnect.apple.com"

def load_env(path)
  File.readlines(path).each do |line|
    stripped = line.strip
    next if stripped.empty? || stripped.start_with?("#")
    key, value = stripped.split("=", 2)
    next unless key && value
    ENV[key] ||= value.gsub(/\A["']|["']\z/, "")
  end
end

def base64url(data)
  Base64.urlsafe_encode64(data).delete("=")
end

def raw_es256_signature(der_signature)
  sequence = OpenSSL::ASN1.decode(der_signature)
  sequence.value.map do |integer|
    bytes = integer.value.to_s(2)
    bytes = bytes.bytes.drop_while { |byte| byte == 0 }.pack("C*")
    bytes.rjust(32, "\0")
  end.join
end

def app_store_token
  key_id = ENV.fetch("ASC_KEY_ID")
  issuer_id = ENV.fetch("ASC_ISSUER_ID")
  key_path = File.expand_path(ENV.fetch("ASC_KEY_PATH"), ROOT)
  key = OpenSSL::PKey::EC.new(File.read(key_path))
  now = Time.now.to_i
  header = { alg: "ES256", kid: key_id, typ: "JWT" }
  payload = {
    iss: issuer_id,
    iat: now,
    exp: now + (20 * 60),
    aud: "appstoreconnect-v1"
  }
  signing_input = "#{base64url(JSON.generate(header))}.#{base64url(JSON.generate(payload))}"
  signature = raw_es256_signature(key.dsa_sign_asn1(OpenSSL::Digest::SHA256.digest(signing_input)))
  "#{signing_input}.#{base64url(signature)}"
end

def request_json(method, path_or_url, token, body: nil)
  uri = URI(path_or_url.start_with?("http") ? path_or_url : "#{API_BASE}#{path_or_url}")
  request = case method
            when :get then Net::HTTP::Get.new(uri)
            when :post then Net::HTTP::Post.new(uri)
            when :patch then Net::HTTP::Patch.new(uri)
            when :delete then Net::HTTP::Delete.new(uri)
            else raise "unsupported method: #{method}"
            end
  request["Authorization"] = "Bearer #{token}"
  if body
    request["Content-Type"] = "application/json"
    request.body = JSON.generate(body)
  end

  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) do |http|
    http.request(request)
  end

  unless response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPNoContent)
    warn "#{method.to_s.upcase} #{uri} failed: #{response.code} #{response.body}"
    exit 1
  end

  response.body && !response.body.empty? ? JSON.parse(response.body) : {}
end

def finalize_upload(token, screenshot_id, bytes)
  body = {
    data: {
      type: "appScreenshots",
      id: screenshot_id,
      attributes: {
        uploaded: true,
        sourceFileChecksum: Digest::MD5.hexdigest(bytes)
      }
    }
  }
  request_json(:patch, "/v1/appScreenshots/#{screenshot_id}", token, body: body)
end

def each_page(path, token)
  next_url = path
  loop do
    page = request_json(:get, next_url, token)
    Array(page["data"]).each { |item| yield item }
    next_url = page.dig("links", "next")
    break unless next_url
  end
end

def upload_chunk(operation, bytes)
  uri = URI(operation.fetch("url"))
  method = operation.fetch("method", "PUT").upcase
  request = Net::HTTPGenericRequest.new(method, true, true, uri)
  Array(operation["requestHeaders"]).each do |header|
    request[header.fetch("name")] = header.fetch("value")
  end
  offset = operation.fetch("offset").to_i
  length = operation.fetch("length").to_i
  request.body = bytes.byteslice(offset, length)

  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) do |http|
    http.request(request)
  end

  unless response.is_a?(Net::HTTPSuccess)
    warn "Upload operation failed: #{response.code} #{response.body}"
    exit 1
  end
end

def png?(path)
  File.binread(path, 8) == "\x89PNG\r\n\x1A\n".b
end

def upload_file(token, screenshot_set_id, path, index)
  bytes = File.binread(path)
  base = File.basename(path, ".*")
  extension = png?(path) ? ".png" : File.extname(path)
  file_name = format("%02d_%s%s", index, base.sub(/\A\d+(?:\.\d+)?_?/, ""), extension)

  body = {
    data: {
      type: "appScreenshots",
      attributes: {
        fileName: file_name,
        fileSize: bytes.bytesize
      },
      relationships: {
        appScreenshotSet: {
          data: {
            type: "appScreenshotSets",
            id: screenshot_set_id
          }
        }
      }
    }
  }

  created = request_json(:post, "/v1/appScreenshots", token, body: body)
  screenshot = created.fetch("data")
  operations = screenshot.dig("attributes", "uploadOperations")
  if operations.nil? || operations.empty?
    warn "No upload operations returned for #{path}"
    exit 1
  end

  operations.each { |operation| upload_chunk(operation, bytes) }
  finalize_upload(token, screenshot.fetch("id"), bytes)
  screenshot.fetch("id")
end

options = {
  version: "0.5",
  platform: "IOS",
  locale: "en-CA",
  display_type: "APP_IPHONE_65",
  directory: File.join(ROOT, "app-store-screenshots", "IOS", "0.5", "READY_FOR_SALE", "en-CA", "APP_IPHONE_65"),
  list_targets: false,
  finalize_current: false,
  commit: false
}

OptionParser.new do |opts|
  opts.on("--version VERSION") { |value| options[:version] = value }
  opts.on("--platform PLATFORM") { |value| options[:platform] = value }
  opts.on("--locale LOCALE") { |value| options[:locale] = value }
  opts.on("--display-type TYPE") { |value| options[:display_type] = value }
  opts.on("--directory PATH") { |value| options[:directory] = File.expand_path(value, ROOT) }
  opts.on("--list-targets") { options[:list_targets] = true }
  opts.on("--finalize-current") { options[:finalize_current] = true }
  opts.on("--commit") { options[:commit] = true }
end.parse!

load_env(ENV_FILE)
bundle_id = ENV.fetch("ASC_BUNDLE_ID")
token = app_store_token

files = Dir.children(options[:directory])
  .grep(/\A6\.5_\d+\.(?:jpe?g|png)\z/i)
  .sort
  .map { |name| File.join(options[:directory], name) }

if files.empty?
  warn "No screenshots found in #{options[:directory]}"
  exit 1
end

apps = request_json(:get, "/v1/apps?filter[bundleId]=#{URI.encode_www_form_component(bundle_id)}", token)["data"]
if apps.nil? || apps.empty?
  warn "No App Store Connect app found for bundle id #{bundle_id}"
  exit 1
end
app_id = apps.first.fetch("id")

if options[:list_targets]
  targets = []
  each_page("/v1/apps/#{app_id}/appStoreVersions?limit=200", token) do |item|
    attrs = item.fetch("attributes")
    localizations = []
    each_page("/v1/appStoreVersions/#{item.fetch("id")}/appStoreVersionLocalizations?limit=200", token) do |localization|
      sets = []
      each_page("/v1/appStoreVersionLocalizations/#{localization.fetch("id")}/appScreenshotSets?limit=200", token) do |set|
        screenshots = []
        each_page("/v1/appScreenshotSets/#{set.fetch("id")}/appScreenshots?limit=200", token) do |screenshot|
          screenshots << screenshot.dig("attributes", "fileName")
        end
        sets << {
          id: set.fetch("id"),
          displayType: set.dig("attributes", "screenshotDisplayType"),
          screenshotCount: screenshots.length,
          fileNames: screenshots
        }
      end
      localizations << {
        id: localization.fetch("id"),
        locale: localization.dig("attributes", "locale"),
        screenshotSets: sets
      }
    end
    targets << {
      id: item.fetch("id"),
      versionString: attrs["versionString"],
      platform: attrs["platform"],
      appStoreState: attrs["appStoreState"],
      localizations: localizations
    }
  end
  puts JSON.pretty_generate(targets)
  exit
end

version = nil
each_page("/v1/apps/#{app_id}/appStoreVersions?limit=200", token) do |item|
  attrs = item.fetch("attributes")
  next unless attrs["versionString"] == options[:version] && attrs["platform"] == options[:platform]
  version = item
  break
end
abort "No matching app store version found" unless version

localization = nil
each_page("/v1/appStoreVersions/#{version.fetch("id")}/appStoreVersionLocalizations?limit=200", token) do |item|
  next unless item.dig("attributes", "locale") == options[:locale]
  localization = item
  break
end
abort "No matching localization found" unless localization

screenshot_set = nil
each_page("/v1/appStoreVersionLocalizations/#{localization.fetch("id")}/appScreenshotSets?limit=200", token) do |item|
  next unless item.dig("attributes", "screenshotDisplayType") == options[:display_type]
  screenshot_set = item
  break
end
abort "No matching screenshot set found" unless screenshot_set

existing = []
each_page("/v1/appScreenshotSets/#{screenshot_set.fetch("id")}/appScreenshots?limit=200", token) do |item|
  existing << item
end

if options[:finalize_current]
  abort "--finalize-current requires --commit" unless options[:commit]
  abort "Remote/local screenshot count mismatch" unless existing.length == files.length
  existing.sort_by { |item| item.dig("attributes", "fileName").to_s }.zip(files).each do |item, path|
    puts "Finalizing #{item.dig("attributes", "fileName")} from #{File.basename(path)}..."
    finalize_upload(token, item.fetch("id"), File.binread(path))
  end
  finalized = []
  each_page("/v1/appScreenshotSets/#{screenshot_set.fetch("id")}/appScreenshots?limit=200", token) do |item|
    finalized << {
      id: item.fetch("id"),
      fileName: item.dig("attributes", "fileName"),
      assetDeliveryState: item.dig("attributes", "assetDeliveryState")
    }
  end
  puts JSON.pretty_generate({ finalized_count: finalized.length, finalized: finalized })
  exit
end

summary = {
  app_id: app_id,
  bundle_id: bundle_id,
  version: options[:version],
  locale: options[:locale],
  display_type: options[:display_type],
  screenshot_set_id: screenshot_set.fetch("id"),
  existing_count: existing.length,
  upload_files: files.map { |path| File.basename(path) },
  commit: options[:commit]
}

unless options[:commit]
  puts JSON.pretty_generate(summary)
  warn "Dry run only. Re-run with --commit to upload and replace remote screenshots."
  exit
end

created_ids = []
files.each_with_index do |path, index|
  puts "Uploading #{File.basename(path)}..."
  created_ids << upload_file(token, screenshot_set.fetch("id"), path, index + 1)
end

existing.each do |item|
  puts "Deleting old screenshot #{item.fetch("id")}..."
  request_json(:delete, "/v1/appScreenshots/#{item.fetch("id")}", token)
end

remaining = []
each_page("/v1/appScreenshotSets/#{screenshot_set.fetch("id")}/appScreenshots?limit=200", token) do |item|
  remaining << {
    id: item.fetch("id"),
    fileName: item.dig("attributes", "fileName"),
    assetDeliveryState: item.dig("attributes", "assetDeliveryState")
  }
end

puts JSON.pretty_generate(summary.merge(created_ids: created_ids, remaining_count: remaining.length, remaining: remaining))

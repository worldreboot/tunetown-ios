require "base64"
require "fileutils"
require "json"
require "net/http"
require "openssl"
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

def request_json(path_or_url, token)
  uri = URI(path_or_url.start_with?("http") ? path_or_url : "#{API_BASE}#{path_or_url}")
  request = Net::HTTP::Get.new(uri)
  request["Authorization"] = "Bearer #{token}"
  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) do |http|
    http.request(request)
  end
  unless response.is_a?(Net::HTTPSuccess)
    warn "GET #{uri} failed: #{response.code} #{response.body}"
    exit 1
  end
  JSON.parse(response.body)
end

def each_page(path, token)
  next_url = path
  loop do
    page = request_json(next_url, token)
    Array(page["data"]).each { |item| yield item }
    next_url = page.dig("links", "next")
    break unless next_url
  end
end

def safe_name(value)
  value.to_s.gsub(/[^A-Za-z0-9._-]+/, "_").gsub(/\A_+|_+\z/, "")
end

def screenshot_url(image_asset)
  template = image_asset["templateUrl"]
  width = image_asset["width"]
  height = image_asset["height"]
  return nil unless template && width && height
  template
    .gsub("{w}", width.to_s)
    .gsub("{h}", height.to_s)
    .gsub("{c}", "bb")
    .gsub("{f}", "png")
end

def download(url, path)
  uri = URI(url)
  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) do |http|
    http.get(uri.request_uri)
  end
  unless response.is_a?(Net::HTTPSuccess)
    warn "Download failed: #{response.code} #{url}"
    return false
  end
  File.binwrite(path, response.body)
  true
end

load_env(ENV_FILE)
bundle_id = ENV.fetch("ASC_BUNDLE_ID")
token = app_store_token
out_root = File.join(ROOT, "app-store-screenshots")
FileUtils.mkdir_p(out_root)

apps = request_json("/v1/apps?filter[bundleId]=#{URI.encode_www_form_component(bundle_id)}", token)["data"]
if apps.nil? || apps.empty?
  warn "No App Store Connect app found for bundle id #{bundle_id}"
  exit 1
end

app_id = apps.first.fetch("id")
downloaded = 0

each_page("/v1/apps/#{app_id}/appStoreVersions?limit=200", token) do |version|
  version_id = version.fetch("id")
  version_label = version.dig("attributes", "versionString") || version_id
  platform = version.dig("attributes", "platform") || "platform"
  state = version.dig("attributes", "appStoreState") || "state"

  each_page("/v1/appStoreVersions/#{version_id}/appStoreVersionLocalizations?limit=200", token) do |localization|
    locale = localization.dig("attributes", "locale") || localization.fetch("id")
    each_page("/v1/appStoreVersionLocalizations/#{localization.fetch("id")}/appScreenshotSets?limit=200", token) do |set|
      display_type = set.dig("attributes", "screenshotDisplayType") || set.fetch("id")
      dir = File.join(out_root, safe_name(platform), safe_name(version_label), safe_name(state), safe_name(locale), safe_name(display_type))
      FileUtils.mkdir_p(dir)

      index = 0
      each_page("/v1/appScreenshotSets/#{set.fetch("id")}/appScreenshots?limit=200", token) do |screenshot|
        image_asset = screenshot.dig("attributes", "imageAsset") || {}
        url = screenshot_url(image_asset)
        next unless url
        index += 1
        base = screenshot.dig("attributes", "fileName")
        file_name = base && !base.empty? ? base : format("%02d_%sx%s.png", index, image_asset["width"], image_asset["height"])
        target = File.join(dir, safe_name(file_name))
        next if File.exist?(target) && File.size?(target)
        downloaded += 1 if download(url, target)
      end
    end
  end
end

puts JSON.pretty_generate({
  app_id: app_id,
  bundle_id: bundle_id,
  output: out_root,
  downloaded: downloaded
})

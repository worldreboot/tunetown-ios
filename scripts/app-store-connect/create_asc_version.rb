require "base64"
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

  unless response.is_a?(Net::HTTPSuccess)
    warn "#{method.to_s.upcase} #{uri} failed: #{response.code} #{response.body}"
    exit 1
  end

  response.body && !response.body.empty? ? JSON.parse(response.body) : {}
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

options = {
  version: "0.6",
  platform: "IOS",
  commit: false
}

OptionParser.new do |opts|
  opts.on("--version VERSION") { |value| options[:version] = value }
  opts.on("--platform PLATFORM") { |value| options[:platform] = value }
  opts.on("--commit") { options[:commit] = true }
end.parse!

load_env(ENV_FILE)
bundle_id = ENV.fetch("ASC_BUNDLE_ID")
token = app_store_token

apps = request_json(:get, "/v1/apps?filter[bundleId]=#{URI.encode_www_form_component(bundle_id)}", token)["data"]
abort "No App Store Connect app found for bundle id #{bundle_id}" if apps.nil? || apps.empty?
app_id = apps.first.fetch("id")

existing_versions = []
each_page("/v1/apps/#{app_id}/appStoreVersions?limit=200", token) do |item|
  existing_versions << {
    id: item.fetch("id"),
    versionString: item.dig("attributes", "versionString"),
    platform: item.dig("attributes", "platform"),
    appStoreState: item.dig("attributes", "appStoreState")
  }
end

existing = existing_versions.find do |item|
  item[:versionString] == options[:version] && item[:platform] == options[:platform]
end

summary = {
  app_id: app_id,
  bundle_id: bundle_id,
  version: options[:version],
  platform: options[:platform],
  existing_versions: existing_versions,
  existing_target: existing,
  commit: options[:commit]
}

if existing
  puts JSON.pretty_generate(summary.merge(created: false, target: existing))
  exit
end

unless options[:commit]
  puts JSON.pretty_generate(summary)
  warn "Dry run only. Re-run with --commit to create App Store version #{options[:version]}."
  exit
end

body = {
  data: {
    type: "appStoreVersions",
    attributes: {
      platform: options[:platform],
      versionString: options[:version]
    },
    relationships: {
      app: {
        data: {
          type: "apps",
          id: app_id
        }
      }
    }
  }
}

created = request_json(:post, "/v1/appStoreVersions", token, body: body).fetch("data")
target = {
  id: created.fetch("id"),
  versionString: created.dig("attributes", "versionString"),
  platform: created.dig("attributes", "platform"),
  appStoreState: created.dig("attributes", "appStoreState")
}

puts JSON.pretty_generate(summary.merge(created: true, target: target))

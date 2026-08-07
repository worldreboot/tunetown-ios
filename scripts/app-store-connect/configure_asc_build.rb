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
  payload = { iss: issuer_id, iat: now, exp: now + (20 * 60), aud: "appstoreconnect-v1" }
  signing_input = "#{base64url(JSON.generate(header))}.#{base64url(JSON.generate(payload))}"
  signature = raw_es256_signature(key.dsa_sign_asn1(OpenSSL::Digest::SHA256.digest(signing_input)))
  "#{signing_input}.#{base64url(signature)}"
end

def request_json(method, path_or_url, token, body: nil, ok: nil)
  uri = URI(path_or_url.start_with?("http") ? path_or_url : "#{API_BASE}#{path_or_url}")
  request = case method
            when :get then Net::HTTP::Get.new(uri)
            when :post then Net::HTTP::Post.new(uri)
            when :patch then Net::HTTP::Patch.new(uri)
            else raise "unsupported method: #{method}"
            end
  request["Authorization"] = "Bearer #{token}"
  if body
    request["Content-Type"] = "application/json"
    request.body = JSON.generate(body)
  end

  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(request) }
  allowed = ok || [Net::HTTPSuccess]
  return {} if allowed.any? { |klass| response.is_a?(klass) } && response.body.to_s.empty?
  return JSON.parse(response.body) if allowed.any? { |klass| response.is_a?(klass) }

  warn "#{method.to_s.upcase} #{uri} failed: #{response.code} #{response.body}"
  exit 1
end

def request_json_with_response(method, path_or_url, token, body: nil)
  uri = URI(path_or_url.start_with?("http") ? path_or_url : "#{API_BASE}#{path_or_url}")
  request = case method
            when :get then Net::HTTP::Get.new(uri)
            when :post then Net::HTTP::Post.new(uri)
            when :patch then Net::HTTP::Patch.new(uri)
            else raise "unsupported method: #{method}"
            end
  request["Authorization"] = "Bearer #{token}"
  if body
    request["Content-Type"] = "application/json"
    request.body = JSON.generate(body)
  end

  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(request) }
  parsed = response.body.to_s.empty? ? {} : JSON.parse(response.body)
  [response, parsed]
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
  marketing_version: "1.0.5",
  build_number: "4",
  app_store_version: "0.6",
  platform: "IOS",
  beta_group: "public",
  locale: "en-CA",
  whats_new: "Please test the latest iPhone-only build, new onboarding flow, 3D pack opening flow, generated pack/card visuals, rhythm-game coin flow, and trading/collection screens.",
  wait_seconds: 900,
  skip_app_store_select: false
}

OptionParser.new do |opts|
  opts.on("--marketing-version VERSION") { |value| options[:marketing_version] = value }
  opts.on("--build-number NUMBER") { |value| options[:build_number] = value }
  opts.on("--app-store-version VERSION") { |value| options[:app_store_version] = value }
  opts.on("--beta-group NAME") { |value| options[:beta_group] = value }
  opts.on("--wait-seconds SECONDS", Integer) { |value| options[:wait_seconds] = value }
  opts.on("--skip-app-store-select") { options[:skip_app_store_select] = true }
end.parse!

load_env(ENV_FILE)
bundle_id = ENV.fetch("ASC_BUNDLE_ID")
token = app_store_token

apps = request_json(:get, "/v1/apps?filter[bundleId]=#{URI.encode_www_form_component(bundle_id)}", token)["data"]
abort "No App Store Connect app found for bundle id #{bundle_id}" if apps.nil? || apps.empty?
app_id = apps.first.fetch("id")

deadline = Time.now + options[:wait_seconds]
build = nil
loop do
  builds = request_json(:get, "/v1/builds?filter[app]=#{app_id}&filter[version]=#{URI.encode_www_form_component(options[:build_number])}&limit=200", token)["data"]
  build = Array(builds).find do |item|
    attrs = item.fetch("attributes")
    attrs["version"] == options[:build_number] && attrs["processingState"] != "FAILED"
  end
  break if build && build.dig("attributes", "processingState") == "VALID"
  abort "Build #{options[:build_number]} is not VALID before timeout" if Time.now >= deadline

  state = build&.dig("attributes", "processingState") || "not visible"
  warn "Waiting for build #{options[:build_number]} processing state: #{state}"
  sleep 30
end

build_id = build.fetch("id")

request_json(
  :patch,
  "/v1/builds/#{build_id}",
  token,
  body: {
    data: {
      type: "builds",
      id: build_id,
      attributes: { usesNonExemptEncryption: false }
    }
  },
  ok: [Net::HTTPSuccess, Net::HTTPNoContent, Net::HTTPConflict]
)

beta_groups = []
each_page("/v1/apps/#{app_id}/betaGroups?limit=200", token) do |group|
  beta_groups << group
end
beta_group = beta_groups.find do |group|
  group.fetch("id") == options[:beta_group] ||
    group.dig("attributes", "name").to_s.casecmp(options[:beta_group]).zero?
end
abort "No beta group found matching #{options[:beta_group]}" unless beta_group

group_assignment_deadline = Time.now + options[:wait_seconds]
loop do
  response, body = request_json_with_response(
    :post,
    "/v1/betaGroups/#{beta_group.fetch("id")}/relationships/builds",
    token,
    body: { data: [{ type: "builds", id: build_id }] }
  )
  break if response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPNoContent) || response.is_a?(Net::HTTPConflict)

  error_detail = Array(body["errors"]).map { |error| error["detail"] }.compact.join(" ")
  retryable = response.code == "422" && error_detail.include?("not in an externally assignable state")
  unless retryable && Time.now < group_assignment_deadline
    warn "POST beta group relationship failed: #{response.code} #{JSON.generate(body)}"
    exit 1
  end

  warn "Waiting for build #{options[:build_number]} to become externally assignable"
  sleep 30
end

localizations = request_json(:get, "/v1/builds/#{build_id}/betaBuildLocalizations?limit=200", token)["data"]
localization = Array(localizations).find { |item| item.dig("attributes", "locale") == options[:locale] }
if localization
  request_json(
    :patch,
    "/v1/betaBuildLocalizations/#{localization.fetch("id")}",
    token,
    body: {
      data: {
        type: "betaBuildLocalizations",
        id: localization.fetch("id"),
        attributes: { whatsNew: options[:whats_new] }
      }
    }
  )
else
  request_json(
    :post,
    "/v1/betaBuildLocalizations",
    token,
    body: {
      data: {
        type: "betaBuildLocalizations",
        attributes: {
          locale: options[:locale],
          whatsNew: options[:whats_new]
        },
        relationships: {
          build: { data: { type: "builds", id: build_id } }
        }
      }
    }
  )
end

versions = []
each_page("/v1/apps/#{app_id}/appStoreVersions?limit=200", token) do |version|
  versions << version
end
target_version = versions.find do |version|
  version.dig("attributes", "versionString") == options[:app_store_version] &&
    version.dig("attributes", "platform") == options[:platform]
end
abort "No App Store version #{options[:app_store_version]} found" unless target_version

unless options[:skip_app_store_select]
  request_json(
    :patch,
    "/v1/appStoreVersions/#{target_version.fetch("id")}/relationships/build",
    token,
    body: { data: { type: "builds", id: build_id } },
    ok: [Net::HTTPSuccess, Net::HTTPNoContent]
  )
end

puts JSON.pretty_generate(
  app_id: app_id,
  bundle_id: bundle_id,
  build_id: build_id,
  build_number: options[:build_number],
  app_version: options[:marketing_version],
  processing_state: build.dig("attributes", "processingState"),
  beta_group_id: beta_group.fetch("id"),
  beta_group_name: beta_group.dig("attributes", "name"),
  app_store_version_id: target_version.fetch("id"),
  app_store_version_state: target_version.dig("attributes", "appStoreState"),
  selected_for_app_store_version: (options[:skip_app_store_select] ? nil : options[:app_store_version])
)

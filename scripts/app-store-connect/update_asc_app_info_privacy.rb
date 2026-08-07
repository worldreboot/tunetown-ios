require "base64"
require "json"
require "net/http"
require "openssl"
require "time"
require "uri"

ROOT = File.expand_path("../..", __dir__)
ENV_FILE = File.join(ROOT, ".asc.env")
API_BASE = "https://api.appstoreconnect.apple.com"
PRIVACY_URL = "https://worldreboot.github.io/tune64-pages/privacy.html"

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

def request_json(method, path_or_url, token, body: nil)
  uri = URI(path_or_url.start_with?("http") ? path_or_url : "#{API_BASE}#{path_or_url}")
  request = case method
            when :get then Net::HTTP::Get.new(uri)
            when :patch then Net::HTTP::Patch.new(uri)
            else raise "unsupported method: #{method}"
            end
  request["Authorization"] = "Bearer #{token}"
  if body
    request["Content-Type"] = "application/json"
    request.body = JSON.generate(body)
  end
  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(request) }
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

commit = ARGV.include?("--commit")
load_env(ENV_FILE)
bundle_id = ENV.fetch("ASC_BUNDLE_ID")
token = app_store_token
apps = request_json(:get, "/v1/apps?filter[bundleId]=#{URI.encode_www_form_component(bundle_id)}", token)["data"]
abort "No App Store Connect app found for bundle id #{bundle_id}" if apps.nil? || apps.empty?
app_id = apps.first.fetch("id")

target = nil
each_page("/v1/apps/#{app_id}/appInfos?limit=200", token) do |info|
  next unless info.dig("attributes", "appStoreState") == "PREPARE_FOR_SUBMISSION"
  each_page("/v1/appInfos/#{info.fetch("id")}/appInfoLocalizations?limit=200", token) do |localization|
    next unless localization.dig("attributes", "locale") == "en-CA"
    target = localization
    break
  end
  break if target
end
abort "No editable en-CA app info localization found" unless target

body = {
  data: {
    type: "appInfoLocalizations",
    id: target.fetch("id"),
    attributes: {
      privacyPolicyUrl: PRIVACY_URL
    }
  }
}

summary = {
  localization_id: target.fetch("id"),
  before: {
    privacyPolicyUrl: target.dig("attributes", "privacyPolicyUrl")
  },
  after: body[:data][:attributes],
  commit: commit
}

unless commit
  puts JSON.pretty_generate(summary)
  warn "Dry run only. Re-run with --commit to update App Store Connect."
  exit
end

updated = request_json(:patch, "/v1/appInfoLocalizations/#{target.fetch("id")}", token, body: body)
puts JSON.pretty_generate(summary.merge(updated: updated.fetch("data").fetch("attributes").slice("privacyPolicyUrl")))

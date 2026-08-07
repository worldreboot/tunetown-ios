require "base64"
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
  payload = { iss: issuer_id, iat: now, exp: now + (20 * 60), aud: "appstoreconnect-v1" }
  signing_input = "#{base64url(JSON.generate(header))}.#{base64url(JSON.generate(payload))}"
  signature = raw_es256_signature(key.dsa_sign_asn1(OpenSSL::Digest::SHA256.digest(signing_input)))
  "#{signing_input}.#{base64url(signature)}"
end

def request_json(path_or_url, token)
  uri = URI(path_or_url.start_with?("http") ? path_or_url : "#{API_BASE}#{path_or_url}")
  request = Net::HTTP::Get.new(uri)
  request["Authorization"] = "Bearer #{token}"
  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(request) }
  unless response.is_a?(Net::HTTPSuccess)
    warn "GET #{uri} failed: #{response.code} #{response.body}"
    exit 1
  end
  JSON.parse(response.body)
end

load_env(ENV_FILE)
subscription_id = ARGV.fetch(0)
territory = ARGV.fetch(1, "USA")
target_price = ARGV.fetch(2)
token = app_store_token

next_url = "/v1/subscriptions/#{subscription_id}/pricePoints?filter[territory]=#{URI.encode_www_form_component(territory)}&limit=200"
matches = []

loop do
  page = request_json(next_url, token)
  matches.concat(
    Array(page["data"]).select do |item|
      item.dig("attributes", "customerPrice").to_s == target_price
    end
  )
  next_url = page.dig("links", "next")
  break unless next_url
end

puts JSON.pretty_generate(matches)
exit(matches.empty? ? 1 : 0)

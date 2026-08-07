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

def each_page(path, token)
  next_url = path
  loop do
    page = request_json(next_url, token)
    Array(page["data"]).each { |item| yield item }
    next_url = page.dig("links", "next")
    break unless next_url
  end
end

load_env(ENV_FILE)
bundle_id = ENV.fetch("ASC_BUNDLE_ID")
token = app_store_token

apps = request_json("/v1/apps?filter[bundleId]=#{URI.encode_www_form_component(bundle_id)}", token)["data"]
abort "No App Store Connect app found for bundle id #{bundle_id}" if apps.nil? || apps.empty?
app_id = apps.first.fetch("id")

in_app_purchases = []
each_page("/v1/apps/#{app_id}/inAppPurchasesV2?limit=200", token) do |iap|
  attrs = iap.fetch("attributes")
  in_app_purchases << {
    id: iap.fetch("id"),
    name: attrs["name"],
    productId: attrs["productId"],
    inAppPurchaseType: attrs["inAppPurchaseType"],
    state: attrs["state"]
  }
end

subscription_groups = []
each_page("/v1/apps/#{app_id}/subscriptionGroups?limit=200", token) do |group|
  group_attrs = group.fetch("attributes")
  subscriptions = []
  each_page("/v1/subscriptionGroups/#{group.fetch("id")}/subscriptions?limit=200", token) do |subscription|
    attrs = subscription.fetch("attributes")
    subscriptions << {
      id: subscription.fetch("id"),
      name: attrs["name"],
      productId: attrs["productId"],
      subscriptionPeriod: attrs["subscriptionPeriod"],
      state: attrs["state"],
      groupLevel: attrs["groupLevel"]
    }
  end

  subscription_groups << {
    id: group.fetch("id"),
    referenceName: group_attrs["referenceName"],
    subscriptions: subscriptions
  }
end

puts JSON.pretty_generate({
  app_id: app_id,
  bundle_id: bundle_id,
  inAppPurchases: in_app_purchases,
  subscriptionGroups: subscription_groups
})

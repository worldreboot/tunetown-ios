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

load_env(ENV_FILE)

method = ARGV.fetch(0, "GET").upcase
path = ARGV.fetch(1)
body_arg = ARGV[2]

uri = URI(path.start_with?("http") ? path : "#{API_BASE}#{path}")
request_class = Net::HTTP.const_get(method.capitalize)
request = request_class.new(uri)
request["Authorization"] = "Bearer #{app_store_token}"
request["Content-Type"] = "application/json"
request.body = body_arg if body_arg && !body_arg.empty?

response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(request) }
unless response.body.nil? || response.body.empty?
  begin
    puts JSON.pretty_generate(JSON.parse(response.body))
  rescue JSON::ParserError
    puts response.body
  end
end

exit(response.is_a?(Net::HTTPSuccess) ? 0 : 1)

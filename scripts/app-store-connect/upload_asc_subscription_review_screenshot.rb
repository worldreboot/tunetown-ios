require "base64"
require "digest"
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

def request_json(method, path_or_url, token, body: nil)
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
  unless response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPNoContent)
    warn "#{method.to_s.upcase} #{uri} failed: #{response.code} #{response.body}"
    exit 1
  end
  response.body && !response.body.empty? ? JSON.parse(response.body) : {}
end

def upload_chunk(operation, bytes)
  uri = URI(operation.fetch("url"))
  request = Net::HTTPGenericRequest.new(operation.fetch("method", "PUT").upcase, true, true, uri)
  Array(operation["requestHeaders"]).each do |header|
    request[header.fetch("name")] = header.fetch("value")
  end
  request.body = bytes.byteslice(operation.fetch("offset").to_i, operation.fetch("length").to_i)
  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(request) }
  unless response.is_a?(Net::HTTPSuccess)
    warn "Upload operation failed: #{response.code} #{response.body}"
    exit 1
  end
end

subscription_id = ARGV.fetch(0)
path = File.expand_path(ARGV.fetch(1), ROOT)
abort "No file found at #{path}" unless File.file?(path)

load_env(ENV_FILE)
token = app_store_token
bytes = File.binread(path)

created = request_json(
  :post,
  "/v1/subscriptionAppStoreReviewScreenshots",
  token,
  body: {
    data: {
      type: "subscriptionAppStoreReviewScreenshots",
      attributes: {
        fileName: File.basename(path),
        fileSize: bytes.bytesize
      },
      relationships: {
        subscription: {
          data: {
            type: "subscriptions",
            id: subscription_id
          }
        }
      }
    }
  }
)

screenshot = created.fetch("data")
operations = screenshot.dig("attributes", "uploadOperations")
abort "No upload operations returned" if operations.nil? || operations.empty?

operations.each { |operation| upload_chunk(operation, bytes) }

finalized = request_json(
  :patch,
  "/v1/subscriptionAppStoreReviewScreenshots/#{screenshot.fetch("id")}",
  token,
  body: {
    data: {
      type: "subscriptionAppStoreReviewScreenshots",
      id: screenshot.fetch("id"),
      attributes: {
        uploaded: true,
        sourceFileChecksum: Digest::MD5.hexdigest(bytes)
      }
    }
  }
)

puts JSON.pretty_generate(finalized)

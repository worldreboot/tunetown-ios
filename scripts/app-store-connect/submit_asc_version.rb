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
  return {} if response.is_a?(Net::HTTPSuccess) && response.body.to_s.empty?
  return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)

  warn "#{method.to_s.upcase} #{uri} failed: #{response.code} #{response.body}"
  exit 1
end

def request_json_or_error(method, path_or_url, token, body: nil)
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
  body_json = response.body.to_s.empty? ? {} : JSON.parse(response.body)
  [response, body_json]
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
  expected_build_number: "4",
  commit: false
}

OptionParser.new do |opts|
  opts.on("--version VERSION") { |value| options[:version] = value }
  opts.on("--platform PLATFORM") { |value| options[:platform] = value }
  opts.on("--expected-build-number NUMBER") { |value| options[:expected_build_number] = value }
  opts.on("--commit") { options[:commit] = true }
end.parse!

load_env(ENV_FILE)
bundle_id = ENV.fetch("ASC_BUNDLE_ID")
token = app_store_token

apps = request_json(:get, "/v1/apps?filter[bundleId]=#{URI.encode_www_form_component(bundle_id)}", token)["data"]
abort "No App Store Connect app found for bundle id #{bundle_id}" if apps.nil? || apps.empty?
app_id = apps.first.fetch("id")

versions = []
each_page("/v1/apps/#{app_id}/appStoreVersions?limit=200", token) do |version|
  versions << version
end

target = versions.find do |version|
  version.dig("attributes", "versionString") == options[:version] &&
    version.dig("attributes", "platform") == options[:platform]
end
abort "No App Store version #{options[:version]} found" unless target

version_id = target.fetch("id")
selected_build = request_json(:get, "/v1/appStoreVersions/#{version_id}/build", token).fetch("data")
selected_build_number = selected_build.dig("attributes", "version")
abort "Selected build is #{selected_build_number.inspect}, expected #{options[:expected_build_number]}" unless selected_build_number == options[:expected_build_number]

summary = {
  app_id: app_id,
  bundle_id: bundle_id,
  app_store_version_id: version_id,
  version: options[:version],
  platform: options[:platform],
  app_store_state: target.dig("attributes", "appStoreState"),
  selected_build_id: selected_build.fetch("id"),
  selected_build_number: selected_build_number,
  selected_build_state: selected_build.dig("attributes", "processingState"),
  commit: options[:commit]
}

unless options[:commit]
  puts JSON.pretty_generate(summary)
  warn "Dry run only. Re-run with --commit to submit version #{options[:version]} for review."
  exit
end

review_submission = request_json(
  :post,
  "/v1/reviewSubmissions",
  token,
  body: {
    data: {
      type: "reviewSubmissions",
      attributes: {
        platform: options[:platform]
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
).fetch("data")

review_item = request_json(
  :post,
  "/v1/reviewSubmissionItems",
  token,
  body: {
    data: {
      type: "reviewSubmissionItems",
      relationships: {
        reviewSubmission: {
          data: {
            type: "reviewSubmissions",
            id: review_submission.fetch("id")
          }
        },
        appStoreVersion: {
          data: {
            type: "appStoreVersions",
            id: version_id
          }
        }
      }
    }
  }
).fetch("data")

submit_response, submit_body = request_json_or_error(
  :patch,
  "/v1/reviewSubmissions/#{review_submission.fetch("id")}",
  token,
  body: {
    data: {
      type: "reviewSubmissions",
      id: review_submission.fetch("id"),
      attributes: {
        submitted: true
      }
    }
  }
)

unless submit_response.is_a?(Net::HTTPSuccess)
  warn JSON.pretty_generate(
    summary.merge(
      review_submission_id: review_submission.fetch("id"),
      review_submission_item_id: review_item.fetch("id"),
      submit_failed: {
        status: submit_response.code,
        body: submit_body
      }
    )
  )
  exit 1
end

sleep 3
updated = request_json(:get, "/v1/appStoreVersions/#{version_id}", token).fetch("data")

puts JSON.pretty_generate(
  summary.merge(
    submitted: true,
    review_submission_id: review_submission.fetch("id"),
    review_submission_item_id: review_item.fetch("id"),
    new_app_store_state: updated.dig("attributes", "appStoreState")
  )
)

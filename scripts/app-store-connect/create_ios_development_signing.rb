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
APP_IDENTIFIER = "com.liglius.tunetown"
EXTENSION_IDENTIFIER = "com.liglius.tunetown.OneSignalNotificationServiceExtension"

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

def request(method, path, body = nil)
  uri = URI(path.start_with?("http") ? path : "#{API_BASE}#{path}")
  klass = Net::HTTP.const_get(method.capitalize)
  req = klass.new(uri)
  req["Authorization"] = "Bearer #{app_store_token}"
  req["Content-Type"] = "application/json"
  req.body = JSON.generate(body) if body

  response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(req) }
  parsed = response.body && !response.body.empty? ? JSON.parse(response.body) : {}
  return parsed if response.is_a?(Net::HTTPSuccess)

  warn JSON.pretty_generate(parsed)
  raise "#{method} #{path} failed with #{response.code}"
end

def exact_bundle_id(identifier)
  encoded = URI.encode_www_form_component(identifier)
  data = request("GET", "/v1/bundleIds?filter[identifier]=#{encoded}&limit=10").fetch("data")
  match = data.find { |bundle_id| bundle_id.dig("attributes", "identifier") == identifier }
  raise "Bundle ID not found: #{identifier}" unless match

  match.fetch("id")
end

def device_id_for_udid(udid)
  data = request("GET", "/v1/devices?limit=200").fetch("data")
  match = data.find { |device| device.dig("attributes", "udid") == udid && device.dig("attributes", "status") == "ENABLED" }
  raise "Enabled device not found for UDID #{udid}" unless match

  match.fetch("id")
end

def create_development_certificate
  signing_dir = File.join(ROOT, "signing")
  FileUtils.mkdir_p(signing_dir)

  key = OpenSSL::PKey::RSA.new(2048)
  csr = OpenSSL::X509::Request.new
  csr.version = 0
  csr.subject = OpenSSL::X509::Name.parse("/CN=Tune64 Development/O=Tune64")
  csr.public_key = key.public_key
  csr.sign(key, OpenSSL::Digest::SHA256.new)

  key_path = File.join(signing_dir, "AppleDevelopment.key")
  csr_path = File.join(signing_dir, "AppleDevelopment.csr")
  cert_path = File.join(signing_dir, "AppleDevelopment.cer")

  File.write(key_path, key.to_pem)
  File.chmod(0o600, key_path)
  File.write(csr_path, csr.to_pem)

  response = request("POST", "/v1/certificates", {
    data: {
      type: "certificates",
      attributes: {
        certificateType: "IOS_DEVELOPMENT",
        csrContent: csr.to_pem
      }
    }
  })

  cert = response.fetch("data")
  File.binwrite(cert_path, Base64.decode64(cert.dig("attributes", "certificateContent")))

  {
    id: cert.fetch("id"),
    key_path: key_path,
    cert_path: cert_path
  }
end

def create_profile(name, bundle_id, certificate_id, device_id)
  request("POST", "/v1/profiles", {
    data: {
      type: "profiles",
      attributes: {
        name: name,
        profileType: "IOS_APP_DEVELOPMENT"
      },
      relationships: {
        bundleId: {
          data: {
            type: "bundleIds",
            id: bundle_id
          }
        },
        certificates: {
          data: [
            {
              type: "certificates",
              id: certificate_id
            }
          ]
        },
        devices: {
          data: [
            {
              type: "devices",
              id: device_id
            }
          ]
        }
      }
    }
  }).fetch("data")
end

def save_profile(profile, output_name)
  signing_dir = File.join(ROOT, "signing")
  profile_content = Base64.decode64(profile.dig("attributes", "profileContent"))
  uuid = profile.dig("attributes", "uuid")

  local_path = File.join(signing_dir, output_name)
  install_dir = File.join(Dir.home, "Library", "MobileDevice", "Provisioning Profiles")
  install_path = File.join(install_dir, "#{uuid}.mobileprovision")

  File.binwrite(local_path, profile_content)
  FileUtils.mkdir_p(install_dir)
  File.binwrite(install_path, profile_content)

  {
    name: profile.dig("attributes", "name"),
    uuid: uuid,
    local_path: local_path,
    install_path: install_path
  }
end

load_env(ENV_FILE)

udid = ARGV.fetch(0)
device_id = device_id_for_udid(udid)
app_bundle_id = exact_bundle_id(APP_IDENTIFIER)
extension_bundle_id = exact_bundle_id(EXTENSION_IDENTIFIER)
certificate = create_development_certificate

app_profile = create_profile("Tune64 Development #{Time.now.to_i}", app_bundle_id, certificate[:id], device_id)
extension_profile = create_profile("Tune64 OneSignal Development #{Time.now.to_i}", extension_bundle_id, certificate[:id], device_id)

saved_profiles = [
  save_profile(app_profile, "Tune64_Development.mobileprovision"),
  save_profile(extension_profile, "Tune64_OneSignal_Development.mobileprovision")
]

system("security", "import", certificate[:key_path], "-k", File.join(Dir.home, "Library", "Keychains", "login.keychain-db"), "-A")
system("security", "import", certificate[:cert_path], "-k", File.join(Dir.home, "Library", "Keychains", "login.keychain-db"), "-A")

puts JSON.pretty_generate({
  certificate_id: certificate[:id],
  profiles: saved_profiles
})

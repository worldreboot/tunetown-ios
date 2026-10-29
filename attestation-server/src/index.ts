import express, { Request, Response } from 'express';
import cors from 'cors';
import bodyParser from 'body-parser';
import { verifyAttestation, verifyAssertion } from 'node-app-attest';
import { Buffer } from 'node:buffer';
import { createPublicKey, X509Certificate } from 'node:crypto';
import { execSync } from 'node:child_process';
import { writeFileSync, unlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import cborPkg from 'cbor';
const { decode: cborDecode } = cborPkg;

const app = express();
const PORT = process.env.PORT || 8080;

// Middleware
app.use(cors());
// Parse JSON bodies with large limit
app.use(bodyParser.json({ limit: '10mb' }));

// Configuration
// Hardcoded for now, or load from env
const BUNDLE_IDENTIFIER = process.env.BUNDLE_IDENTIFIER || "com.liglius.tunetown";
// NOTE: Team ID must match the App ID Prefix in the certificate
// The certificate shows: 5X83WQBKD2.com.liglius.tunetown
// node-app-attest verifies SHA256(TeamID.BundleID), so both must match exactly
const TEAM_IDENTIFIER = process.env.TEAM_IDENTIFIER || "5X83WQBKD2";
// Development-signed builds attest in Apple's development environment. Accepting it is safe because
// the app identity above is pinned (only apps signed by this team can match it). Set to "false" to
// accept App Store/TestFlight attestations only.
const ALLOW_DEVELOPMENT_ENVIRONMENT = process.env.ALLOW_DEVELOPMENT_ENVIRONMENT !== "false";

// ============================================================================
// STATELESS VERIFICATION SERVICE
// ============================================================================
// This service does NOT store any keys. It's a stateless cryptographic verification
// service. Supabase edge functions store the keys and pass them when needed.
//
// SECURITY: The public key comes from Supabase (trusted server), not from the client.
// Supabase validates user ownership before calling this service.

interface AttestationBody {
  attestation_base64: string;
  challenge: string;
  key_id: string;
}

interface AssertionBody {
  assertion_base64: string;
  payload_base64: string;  // Raw payload bytes base64 encoded
  public_key_pem: string;  // Public key from Supabase database (trusted server, not client)
  last_counter: number;    // Counter from Supabase database (trusted server, not client)
}

/**
 * Convert JWK format to PEM format
 */
function jwkToPem(jwk: any): string {
  try {
    // If already PEM, return as-is
    if (typeof jwk === 'string' && jwk.includes('BEGIN PUBLIC KEY')) {
      return jwk;
    }
    
    // Parse JWK if it's a string
    const jwkObj = typeof jwk === 'string' ? JSON.parse(jwk) : jwk;
    
    // Create public key from JWK
    const publicKey = createPublicKey({ key: jwkObj, format: 'jwk' });
    return publicKey.export({ type: 'spki', format: 'pem' }) as string;
  } catch (error) {
    throw new Error(`Failed to convert JWK to PEM: ${error instanceof Error ? error.message : String(error)}`);
  }
}

// Health check
app.get('/', (req, res) => {
  res.send('TuneTown Attestation Service Running');
});

/**
 * Verify Device Registration Attestation
 */
app.post('/verify/attestation', (req: Request, res: Response) => {
  try {
    console.log('🔐 [Server] Verifying attestation...');
    const body = req.body as AttestationBody;

    if (!body.attestation_base64 || !body.challenge || !body.key_id) {
      return res.status(400).json({ error: 'missing_fields' });
    }

    console.log(`🔐 [Server] Verifying with BundleID: ${BUNDLE_IDENTIFIER}, TeamID: ${TEAM_IDENTIFIER}`);
    console.log(`🔐 [Server] Key ID: ${body.key_id}`);
    console.log(`🔐 [Server] Challenge length: ${body.challenge.length}`);
    console.log(`🔐 [Server] Attestation data length: ${body.attestation_base64.length} chars`);
    
    // Try to extract bundle ID and Team ID from attestation for debugging
    // The attestation contains the actual bundle ID and Team ID that Apple verified
    // NOTE: node-app-attest verifies SHA256(TeamID.BundleID), so both must match exactly
    let actualBundleId: string | null = null;
    let actualTeamId: string | null = null;
    try {
      const attestationBuffer = Buffer.from(body.attestation_base64, 'base64');
      const decoded = cborDecode(attestationBuffer);
      if (decoded && typeof decoded === 'object') {
        console.log(`🔐 [Server] Attestation decoded, checking for bundle ID...`);
        if (decoded.attStmt && decoded.attStmt.x5c && Array.isArray(decoded.attStmt.x5c) && decoded.attStmt.x5c.length > 0) {
          console.log(`🔐 [Server] Found x5c certificate chain in attestation`);
          // The first certificate in the chain contains the Bundle ID
          const firstCert = decoded.attStmt.x5c[0];
          if (Buffer.isBuffer(firstCert)) {
            try {
              const cert = new X509Certificate(firstCert);
              // The Bundle ID is in the certificate's subject or extensions
              const subject = cert.subject;
              console.log(`🔐 [Server] Certificate Subject: ${subject}`);
              
              // Try to extract from subject (format: CN=App Attest: <BundleID>, OU=<TeamID>, O=Apple Inc.)
              const cnMatch = subject.match(/CN=App Attest: ([^,]+)/);
              if (cnMatch && cnMatch[1]) {
                actualBundleId = cnMatch[1].trim();
                console.log(`🔐 [Server] Extracted Bundle ID from certificate: ${actualBundleId}`);
              } else {
                // Try alternative format: CN=<BundleID>
                const altMatch = subject.match(/CN=([^,]+)/);
                if (altMatch && altMatch[1] && !altMatch[1].includes('Apple')) {
                  actualBundleId = altMatch[1].trim();
                  console.log(`🔐 [Server] Extracted Bundle ID from CN (alt format): ${actualBundleId}`);
                }
              }
              
              // Log issuer for debugging
              console.log(`🔐 [Server] Certificate Issuer: ${cert.issuer}`);
              
              // The Bundle ID is in certificate extensions, not the subject
              // Try to extract it using openssl
              console.log(`🔐 [Server] Note: Bundle ID is in certificate extensions, not subject CN`);
              console.log(`🔐 [Server] Attempting to extract Bundle ID from certificate extensions...`);
              
              try {
                // Convert DER certificate to PEM format
                const pemCert = `-----BEGIN CERTIFICATE-----\n${firstCert.toString('base64').match(/.{1,64}/g)?.join('\n')}\n-----END CERTIFICATE-----\n`;
                
                // Write to temp file
                const tempFile = join(tmpdir(), `cert-${Date.now()}.pem`);
                writeFileSync(tempFile, pemCert);
                
                try {
                  // Extract extension OID 1.2.840.113635.100.8.3 (Bundle ID)
                  // This is the OID for the application identifier extension
                  const output = execSync(`openssl x509 -in ${tempFile} -noout -text 2>/dev/null`, { 
                    encoding: 'utf-8',
                    maxBuffer: 1024 * 1024 
                  });
                  
                  console.log(`🔐 [Server] Certificate full text (first 500 chars): ${output.substring(0, 500)}...`);
                  
                  // Log the extensions section specifically
                  const extensionsSection = output.match(/X509v3 extensions:([\s\S]*?)(?=Signature Algorithm|$)/i);
                  if (extensionsSection) {
                    console.log(`🔐 [Server] Extensions section (first 1000 chars): ${extensionsSection[1].substring(0, 1000)}...`);
                  }
                  
                  // Try multiple patterns to extract Bundle ID and Team ID
                  // Bundle ID format: com.domain.appname (alphanumeric, dots, hyphens only)
                  // The certificate shows: 1.2.840.113635.100.8.3:..0.12345X83WQBKD2.com.liglius.tunetown....sks
                  // Format: TeamID.BundleID (e.g., 5X83WQBKD2.com.liglius.tunetown)
                  // We need to extract both the Team ID and Bundle ID
                  
                  // Pattern 1: OID 1.2.840.113635.100.8.3 with TeamID.BundleID (most reliable)
                  // Extract Team ID (10 alphanumeric chars) followed by Bundle ID
                  let teamIdMatch = output.match(/1\.2\.840\.113635\.100\.8\.3[^\n]*?([A-Z0-9]{10})\.((?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*?)(?:\.{2,}|[^a-zA-Z0-9.-]|$)/);
                  if (teamIdMatch && teamIdMatch[1] && teamIdMatch[2]) {
                    actualTeamId = teamIdMatch[1].trim();
                    actualBundleId = teamIdMatch[2].trim();
                    // Validate Bundle ID format
                    if (actualBundleId.match(/^(?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*[a-zA-Z0-9]$/)) {
                      console.log(`✅ [Server] Extracted Team ID (pattern 1): ${actualTeamId}`);
                      console.log(`✅ [Server] Extracted Bundle ID (pattern 1): ${actualBundleId}`);
                    } else {
                      actualTeamId = null;
                      actualBundleId = null; // Invalid format, try next pattern
                    }
                  }
                  
                  // If Pattern 1 didn't work, try Pattern 1b: Just extract Bundle ID (fallback)
                  if (!actualBundleId) {
                    let bundleIdMatch = output.match(/1\.2\.840\.113635\.100\.8\.3[^\n]*?((?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*?)(?:\.{2,}|[^a-zA-Z0-9.-]|$)/);
                    if (bundleIdMatch && bundleIdMatch[1]) {
                      actualBundleId = bundleIdMatch[1].trim();
                      // Validate it looks like a Bundle ID
                      if (actualBundleId.match(/^(?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*[a-zA-Z0-9]$/)) {
                        console.log(`✅ [Server] Extracted Bundle ID (pattern 1b): ${actualBundleId}`);
                      } else {
                        actualBundleId = null; // Invalid format, try next pattern
                      }
                    }
                  }
                  
                  if (!actualBundleId) {
                    // Pattern 2: Look for application identifier or bundle identifier in extensions
                    const bundleIdMatch2 = output.match(/(?:application|bundle)[\s-]*(?:identifier|id)[\s:]+((?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*?)(?:\.{2,}|[^a-zA-Z0-9.-]|$)/i);
                    if (bundleIdMatch2 && bundleIdMatch2[1]) {
                      actualBundleId = bundleIdMatch2[1].trim();
                      if (actualBundleId.match(/^(?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*[a-zA-Z0-9]$/)) {
                        console.log(`✅ [Server] Extracted Bundle ID (pattern 2): ${actualBundleId}`);
                      } else {
                        actualBundleId = null;
                      }
                    }
                  }
                  
                  if (!actualBundleId) {
                    // Pattern 3: Look for com.* pattern in extensions section, stop at multiple dots or invalid chars
                    const extensionsMatch = output.match(/X509v3 extensions:([\s\S]*?)(?=Signature Algorithm|$)/i);
                    if (extensionsMatch) {
                      const extensions = extensionsMatch[1];
                      // Match com.* and stop at first occurrence of multiple dots (like ....) or invalid character
                      const comMatch = extensions.match(/((?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*?)(?:\.{2,}|[^a-zA-Z0-9.-]|$)/);
                      if (comMatch && comMatch[1]) {
                        actualBundleId = comMatch[1].trim();
                        // Final validation
                        if (actualBundleId.match(/^(?:com|org|net|io|edu|gov)\.[a-zA-Z0-9][a-zA-Z0-9.-]*[a-zA-Z0-9]$/)) {
                          console.log(`✅ [Server] Extracted Bundle ID (pattern 3): ${actualBundleId}`);
                        } else {
                          actualBundleId = null;
                        }
                      }
                    }
                  }
                  
                  if (actualBundleId) {
                    console.log(`✅ [Server] FINAL EXTRACTED Bundle ID: ${actualBundleId}`);
                  } else {
                    console.log(`⚠️ [Server] Could not extract Bundle ID from certificate extensions`);
                    console.log(`🔐 [Server] Full certificate text saved for manual inspection`);
                  }
                } catch (opensslError) {
                  console.log(`🔐 [Server] Could not extract Bundle ID via openssl: ${opensslError instanceof Error ? opensslError.message : String(opensslError)}`);
                } finally {
                  // Clean up temp file
                  try {
                    unlinkSync(tempFile);
                  } catch (e) {
                    // Ignore cleanup errors
                  }
                }
              } catch (extractError) {
                console.log(`🔐 [Server] Could not extract Bundle ID: ${extractError instanceof Error ? extractError.message : String(extractError)}`);
              }
              
              if (!actualBundleId) {
                console.log(`🔐 [Server] The node-app-attest library will extract it from extensions`);
              }
            } catch (certError) {
              console.log(`🔐 [Server] Could not parse certificate: ${certError instanceof Error ? certError.message : String(certError)}`);
            }
          }
        }
        
        // Check if there's a receipt field in the attestation
        if (decoded.receipt) {
          console.log(`🔐 [Server] Found receipt in attestation (may contain Bundle ID info)`);
        }
      }
    } catch (debugError) {
      // Ignore debug errors - this is just for logging
      console.log(`🔐 [Server] Could not decode attestation for debugging: ${debugError instanceof Error ? debugError.message : String(debugError)}`);
    }
    
    if (actualBundleId) {
      console.log(`🔐 [Server] ACTUAL Bundle ID from attestation: ${actualBundleId}`);
      console.log(`🔐 [Server] EXPECTED Bundle ID: ${BUNDLE_IDENTIFIER}`);
      if (actualBundleId !== BUNDLE_IDENTIFIER) {
        console.error(`❌ [Server] BUNDLE ID MISMATCH! Actual: "${actualBundleId}", Expected: "${BUNDLE_IDENTIFIER}"`);
        console.error(`⚠️ [Server] Verifying against the configured Bundle ID, so this attestation will be rejected`);
      }
    }
    
    if (actualTeamId) {
      console.log(`🔐 [Server] ACTUAL Team ID from attestation: ${actualTeamId}`);
      console.log(`🔐 [Server] EXPECTED Team ID: ${TEAM_IDENTIFIER}`);
      if (actualTeamId !== TEAM_IDENTIFIER) {
        console.error(`❌ [Server] TEAM ID MISMATCH! Actual: "${actualTeamId}", Expected: "${TEAM_IDENTIFIER}"`);
        console.error(`⚠️ [Server] CRITICAL: node-app-attest verifies SHA256(TeamID.BundleID)`);
        console.error(`⚠️ [Server] Verifying against the configured Team ID, so this attestation will be rejected`);
      }
    }

    // Always verify against the configured app identity. The IDs extracted above come from the
    // attestation itself, which any app on any team can produce, so they're only used for logging.
    // node-app-attest checks that the attestation's app ID hash is SHA256(TeamID.BundleID).
    const bundleIdToUse = BUNDLE_IDENTIFIER;
    const teamIdToUse = TEAM_IDENTIFIER;

    try {
      console.log(`🔐 [Server] Attempting verification with BundleID: "${bundleIdToUse}"`);
      console.log(`🔐 [Server] TeamID: "${teamIdToUse}"`);
      console.log(`🔐 [Server] KeyID: "${body.key_id}"`);
      console.log(`🔐 [Server] Challenge: "${body.challenge}"`);
      console.log(`🔐 [Server] Attestation length: ${body.attestation_base64.length} chars`);
      
      // Normalize Bundle ID (trim whitespace, ensure no hidden characters)
      const normalizedBundleId = bundleIdToUse.trim();
      console.log(`🔐 [Server] Normalized BundleID: "${normalizedBundleId}" (length: ${normalizedBundleId.length})`);
      console.log(`🔐 [Server] BundleID bytes: ${Buffer.from(normalizedBundleId).toString('hex')}`);
      
      const result = verifyAttestation({
        attestation: Buffer.from(body.attestation_base64, 'base64'),
        challenge: body.challenge,
        keyId: body.key_id,
        bundleIdentifier: normalizedBundleId,
        teamIdentifier: teamIdToUse.trim(),
        allowDevelopmentEnvironment: ALLOW_DEVELOPMENT_ENVIRONMENT,
      });

    console.log('✅ [Server] Attestation valid');
    console.log(`🔐 [Server] Public Key (first 50 chars): ${result.publicKey.substring(0, 50)}...`);
    
    // ============================================================================
    // STATELESS SERVICE - NO STORAGE
    // ============================================================================
    // This service does NOT store keys. Supabase stores the public key in its database.
    // We just verify the attestation and return the public key so Supabase can store it.
    
    console.log(`✅ [Server] Attestation verified successfully. KeyID: ${body.key_id}`);
    console.log(`✅ [Server] Returning public key for Supabase to store`);
    
    // Return the public key so Supabase can store it in its database
    return res.json({
      valid: true,
      publicKey: result.publicKey, // Return so Supabase can store it
      message: 'Device registered successfully'
    });

    } catch (verifyError) {
      // If verification fails with "appId does not match", try to find the actual Bundle ID
      // by attempting verification with common variations
      const errorMessage = verifyError instanceof Error ? verifyError.message : String(verifyError);
      if (errorMessage.includes('appId') || errorMessage.includes('does not match')) {
        console.error(`❌ [Server] Verification failed. Trying to detect actual Bundle ID...`);
        
        // Common Bundle ID variations to try
        const commonVariations = [
          BUNDLE_IDENTIFIER.replace('.tunetown', ''),
          BUNDLE_IDENTIFIER + '.dev',
          BUNDLE_IDENTIFIER.replace('com.liglius', 'com.liglius.dev'),
          'com.liglius.TuneTown',
          'com.liglius.tunetown.dev',
        ];
        
        for (const variation of commonVariations) {
          try {
            verifyAttestation({
              attestation: Buffer.from(body.attestation_base64, 'base64'),
              challenge: body.challenge,
              keyId: body.key_id,
              bundleIdentifier: variation,
              teamIdentifier: TEAM_IDENTIFIER,
              allowDevelopmentEnvironment: true,
            });
            // If we get here, this variation worked!
            console.error(`✅ [Server] FOUND ACTUAL BUNDLE ID: "${variation}"`);
            console.error(`❌ [Server] Your app was built with Bundle ID: "${variation}"`);
            console.error(`❌ [Server] But Fly.io is configured with: "${BUNDLE_IDENTIFIER}"`);
            console.error(`❌ [Server] To fix: fly secrets set BUNDLE_IDENTIFIER="${variation}"`);
            break;
          } catch (e) {
            // This variation didn't work, try next
          }
        }
      }
      // Re-throw to outer catch for better error handling
      throw verifyError;
    }
    } catch (error) {
      console.error('❌ [Server] Attestation failed:', error);
      const errorMessage = error instanceof Error ? error.message : String(error);
      const errorStack = error instanceof Error ? error.stack : undefined;
      console.error(`❌ [Server] Error details: ${errorMessage}`);
      if (errorStack) {
        console.error(`❌ [Server] Error stack: ${errorStack}`);
      }
      console.error(`❌ [Server] Expected BundleID: ${BUNDLE_IDENTIFIER}, TeamID: ${TEAM_IDENTIFIER}`);
      
      // If it's an "appId does not match" error, provide helpful message
      if (errorMessage.includes('appId') || errorMessage.includes('bundle') || errorMessage.includes('does not match')) {
        console.error(`❌ [Server] BUNDLE ID MISMATCH DETECTED!`);
        console.error(`❌ [Server] The node-app-attest library found a different Bundle ID in the certificate`);
        console.error(`❌ [Server] This means your iOS app was built with a different Bundle ID than: ${BUNDLE_IDENTIFIER}`);
        console.error(`❌ [Server] Possible causes:`);
        console.error(`❌ [Server]   1. Different Bundle ID in Xcode build settings`);
        console.error(`❌ [Server]   2. Development vs Production bundle ID variant`);
        console.error(`❌ [Server]   3. Different scheme/build configuration`);
        console.error(`❌ [Server]   4. App was signed with a different provisioning profile`);
        console.error(`❌ [Server] To fix: Check your app's actual Bundle ID in Xcode and update the BUNDLE_IDENTIFIER secret`);
      }
    
    return res.status(400).json({
      valid: false,
      error: errorMessage
    });
  }
});

/**
 * Verify Request Assertion
 * 
 * STATELESS SERVICE: This endpoint accepts public_key_pem and counter from Supabase
 * (trusted server), not from the client. Supabase validates device ownership and
 * looks up the key from its database before calling this endpoint.
 * 
 * This service only performs cryptographic verification - no storage.
 */
app.post('/verify/assertion', (req: Request, res: Response) => {
  try {
    console.log('🔐 [Server] Verifying assertion (stateless cryptographic verification)...');
    const body = req.body as AssertionBody;

    // Validate required fields
    if (!body.assertion_base64 || !body.payload_base64 || !body.public_key_pem || body.last_counter === undefined) {
      return res.status(400).json({ 
        valid: false,
        error: 'missing_fields',
        message: 'Required: assertion_base64, payload_base64, public_key_pem, last_counter'
      });
    }
    
    console.log(`🔐 [Server] Received public key from Supabase (trusted server)`);
    console.log(`🔐 [Server] Public key (first 50 chars): ${body.public_key_pem.substring(0, 50)}...`);
    console.log(`🔐 [Server] Last counter: ${body.last_counter}`);

    // Convert JWK to PEM if needed (handle migration from old format)
    let publicKeyPem = body.public_key_pem;
    try {
      // Check if it's JWK format (starts with { or is a JSON string)
      if (publicKeyPem.trim().startsWith('{') || publicKeyPem.trim().startsWith('"')) {
        console.log('⚠️ [Server] Detected JWK format - converting to PEM...');
        publicKeyPem = jwkToPem(publicKeyPem);
        console.log('✅ [Server] Successfully converted JWK to PEM');
      }
    } catch (conversionError) {
      console.error('❌ [Server] JWK to PEM conversion failed:', conversionError);
      return res.status(400).json({
        valid: false,
        error: `public_key_conversion_failed: ${conversionError instanceof Error ? conversionError.message : String(conversionError)}`
      });
    }

    // Decode payload from base64 to get exact bytes
    const payloadBuffer = Buffer.from(body.payload_base64, 'base64');

    // ============================================================================
    // VERIFY ASSERTION (Cryptographic Verification Only)
    // ============================================================================
    // Use the public key from Supabase (trusted server, not client).
    // Use the counter from Supabase (trusted server, not client).
    const result = verifyAssertion({
      assertion: Buffer.from(body.assertion_base64, 'base64'),
      payload: payloadBuffer,
      publicKey: publicKeyPem, // Use key from Supabase (trusted server)
      bundleIdentifier: BUNDLE_IDENTIFIER,
      teamIdentifier: TEAM_IDENTIFIER,
      signCount: body.last_counter // Use counter from Supabase (trusted server)
    });

    // ============================================================================
    // VALIDATE COUNTER (Replay Attack Prevention)
    // ============================================================================
    // Apple hardware increments the counter every time a key is used.
    // The new counter MUST be higher than the last counter.
    // If it's not, it could indicate a replay attack or cloned device.
    
    if (result.signCount <= body.last_counter) {
      console.error(`❌ [Server] Counter validation failed!`);
      console.error(`❌ [Server] Last counter: ${body.last_counter}, New counter: ${result.signCount}`);
      console.error(`❌ [Server] This could indicate a replay attack or cloned device`);
      return res.status(403).json({
        valid: false,
        error: 'counter_validation_failed',
        message: 'Counter validation failed. Possible replay attack.'
      });
    }
    
    console.log(`✅ [Server] Assertion valid. Counter: ${body.last_counter} -> ${result.signCount}`);
    console.log(`✅ [Server] Request authenticated as coming from verified device`);
    
    // ============================================================================
    // RETURN NEW COUNTER
    // ============================================================================
    // Return the new counter so Supabase can update it in its database.
    // Supabase manages the counter storage - we just verify and return the new value.
    
    return res.json({
      valid: true,
      newCounter: result.signCount, // Return new counter for Supabase to store
      message: 'Assertion verified successfully'
    });

  } catch (error) {
    console.error('❌ [Server] Assertion failed:', error);
    const errorMessage = error instanceof Error ? error.message : String(error);
    
    // Check for specific error types
    if (errorMessage.includes('counter') || errorMessage.includes('replay')) {
      return res.status(403).json({
        valid: false,
        error: 'verification_failed',
        message: 'Counter validation failed. Possible replay attack.'
      });
    }
    
    return res.status(400).json({
      valid: false,
      error: 'verification_failed',
      message: errorMessage
    });
  }
});

app.listen(PORT, () => {
  console.log(`🚀 Attestation Server running on port ${PORT}`);
  console.log(`Configuration: BundleID=${BUNDLE_IDENTIFIER}, TeamID=${TEAM_IDENTIFIER}`);
});


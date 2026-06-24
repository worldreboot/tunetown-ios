#!/bin/bash

# Quick Test Script for Attestation Flow
# This script helps verify the attestation service is working

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

echo "🧪 Testing TuneTown Attestation Flow"
echo "===================================="
echo ""

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test 1: Fly.io Service Health
echo "1️⃣ Testing Fly.io Service Health..."
HEALTH_RESPONSE=$(curl -s https://tunetown-attestation.fly.dev/)
if [[ "$HEALTH_RESPONSE" == *"TuneTown Attestation Service Running"* ]]; then
    echo -e "${GREEN}✅ Fly.io service is running${NC}"
else
    echo -e "${RED}❌ Fly.io service not responding correctly${NC}"
    echo "Response: $HEALTH_RESPONSE"
    exit 1
fi
echo ""

# Test 2: Check Supabase Functions
echo "2️⃣ Checking Supabase Functions..."
echo "   (Manual check required - visit Supabase Dashboard)"
echo "   - register-device function should be deployed"
echo "   - rhythm-game-submit-run function should be deployed"
echo ""

# Test 3: Database Check
echo "3️⃣ Database Check..."
echo "   Run this SQL query in Supabase SQL Editor:"
echo ""
echo "   SELECT COUNT(*) as total_keys,"
echo "          COUNT(DISTINCT user_id) as unique_users,"
echo "          MAX(created_at) as latest_registration"
echo "   FROM user_device_keys;"
echo ""

# Test 4: Invalid Request Test
echo "4️⃣ Testing Error Handling (Invalid Request)..."
ERROR_RESPONSE=$(curl -s -X POST https://tunetown-attestation.fly.dev/verify/attestation \
  -H "Content-Type: application/json" \
  -d '{"attestation_base64":"invalid","challenge":"test","key_id":"test"}')

if [[ "$ERROR_RESPONSE" == *"valid\":false"* ]] || [[ "$ERROR_RESPONSE" == *"error"* ]]; then
    echo -e "${GREEN}✅ Error handling works correctly${NC}"
    echo "   Response: $ERROR_RESPONSE"
else
    echo -e "${YELLOW}⚠️ Unexpected response: $ERROR_RESPONSE${NC}"
fi
echo ""

# Test 5: Logs Check
echo "5️⃣ Checking Fly.io Logs..."
echo "   Recent logs:"
fly logs --app tunetown-attestation 2>/dev/null | tail -5 || echo "   (Run 'fly logs --app tunetown-attestation' manually)"
echo ""

echo "===================================="
echo -e "${GREEN}✅ Basic tests complete!${NC}"
echo ""
echo "Next steps:"
echo "1. Test device registration from iOS app (real device)"
echo "2. Test score submission with attestation"
echo "3. Monitor logs in both Supabase and Fly.io"
echo ""
echo "See docs/security-attestation/ATTESTATION_TESTING_GUIDE.md for detailed instructions"


#!/bin/bash

# Test script for send-push Edge Function
# Usage: scripts/backend/test-send-push.sh YOUR_SERVICE_ROLE_KEY YOUR_USER_UUID

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

SUPABASE_URL="https://tpytbblqqibzpxdhkyat.supabase.co"
SERVICE_ROLE_KEY="${1:-YOUR_SERVICE_ROLE_KEY}"
USER_ID="${2:-03fd23fd-9952-4b82-9c97-b09413cf5f5f}"

if [ "$SERVICE_ROLE_KEY" = "YOUR_SERVICE_ROLE_KEY" ]; then
    echo "❌ Error: Please provide your Service Role Key as the first argument"
    echo "Usage: scripts/backend/test-send-push.sh YOUR_SERVICE_ROLE_KEY [USER_UUID]"
    echo ""
    echo "To get your Service Role Key:"
    echo "1. Go to Supabase Dashboard → Project Settings → API"
    echo "2. Copy the 'service_role' key (keep it secret!)"
    exit 1
fi

echo "🧪 Testing send-push Edge Function..."
echo "📤 Sending test notification to user: $USER_ID"
echo ""

RESPONSE=$(curl -s -w "\n%{http_code}" -X POST \
  "${SUPABASE_URL}/functions/v1/send-push" \
  -H "Authorization: Bearer ${SERVICE_ROLE_KEY}" \
  -H "Content-Type: application/json" \
  -d "{
    \"userIds\": [\"${USER_ID}\"],
    \"title\": \"🧪 Test Notification\",
    \"message\": \"This is a test push notification from TuneTown!\",
    \"data\": {
      \"drop_id\": 123,
      \"test\": true
    }
  }")

HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
BODY=$(echo "$RESPONSE" | sed '$d')

echo "📊 Response:"
echo "HTTP Status: $HTTP_CODE"
echo "Body:"
echo "$BODY" | jq '.' 2>/dev/null || echo "$BODY"
echo ""

if [ "$HTTP_CODE" = "200" ]; then
    echo "✅ Success! Notification sent. Check your device."
else
    echo "❌ Error: HTTP $HTTP_CODE"
    echo "Check the response body above for details."
fi

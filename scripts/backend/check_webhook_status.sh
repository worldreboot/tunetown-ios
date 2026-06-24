#!/bin/bash

# Quick diagnostic script to check webhook status
# Usage: scripts/backend/check_webhook_status.sh [user-uuid]

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

USER_UUID="${1:-}"

echo "🔍 Superwall Webhook Diagnostic Tool"
echo "====================================="
echo ""

# Check if user UUID provided
if [ -z "$USER_UUID" ]; then
    echo "⚠️  No user UUID provided."
    echo "Usage: scripts/backend/check_webhook_status.sh [user-uuid]"
    echo ""
    echo "To find your user UUID:"
    echo "1. Check Xcode console for: '✅ Superwall identified user: [uuid]'"
    echo "2. Or query Supabase: SELECT id FROM auth.users WHERE email = 'your@email.com';"
    echo ""
    exit 1
fi

echo "📋 Checking status for user: $USER_UUID"
echo ""

# Check if supabase CLI is available
if ! command -v supabase &> /dev/null; then
    echo "❌ Supabase CLI not found. Install from: https://supabase.com/docs/reference/cli/installing-the-cli"
    exit 1
fi

# Navigate to tune64 directory
if [ -d "tune64" ]; then
    cd tune64
else
    echo "⚠️  Not in project root. Run from project root directory."
    exit 1
fi

echo "📊 Checking Edge Function Logs..."
echo "-----------------------------------"
echo ""

# Get recent webhook logs
echo "Recent webhook events (last 50):"
supabase functions logs superwall-webhook --limit 50 | grep -E "(Webhook event|Updated entitlement|error|Error)" | tail -20 || echo "No recent logs found"

echo ""
echo ""

echo "💾 Checking Database Entitlements..."
echo "-------------------------------------"
echo ""

# Check user entitlements via SQL
echo "User entitlements:"
supabase db query "
SELECT 
    entitlement,
    status,
    product_id,
    expires_at,
    updated_at,
    created_at
FROM user_entitlements 
WHERE user_id = '$USER_UUID' 
ORDER BY updated_at DESC;
" 2>/dev/null || echo "⚠️  Could not query database. Check Supabase connection."

echo ""
echo ""

echo "👤 Checking Profiles Table Sync..."
echo "-----------------------------------"
echo ""

supabase db query "
SELECT 
    id,
    subscription_tier,
    pro_tier_expires_at,
    updated_at
FROM profiles 
WHERE id = '$USER_UUID';
" 2>/dev/null || echo "⚠️  Could not query database. Check Supabase connection."

echo ""
echo ""

echo "✅ Diagnostic Complete"
echo ""
echo "Next Steps:"
echo "1. Check Superwall Dashboard → Revenue → Transactions for your purchase"
echo "2. Check Superwall Dashboard → Integrations → Webhooks → Webhook Logs"
echo "3. Verify user was identified: Check iOS logs for '✅ Superwall identified user: [uuid]'"
echo "4. Verify product ID matches PRODUCT_MAP in webhook function"
echo ""
echo "See docs/integrations/WEBHOOK_TROUBLESHOOTING_GUIDE.md for detailed troubleshooting steps."

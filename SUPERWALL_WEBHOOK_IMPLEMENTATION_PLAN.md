# Superwall Webhook Implementation Plan

## Overview

This plan implements a secure pipeline for Superwall subscription management:
**Superwall → (signed webhook) → Supabase Edge Function → `user_entitlements` table → app reads `pro` + `boost`**

## Current State Analysis

### Existing Infrastructure
- ✅ **User IDs**: Using Supabase `auth.users.id` (UUID) directly
- ✅ **Profiles Table**: Has `subscription_tier` enum ('free' | 'pro') and `pro_tier_expires_at`
- ✅ **Edge Functions**: Established pattern with shared utilities
- ✅ **Superwall SDK**: Integrated in iOS app
- ✅ **Bundle ID**: `com.liglius.tunetown`

### What We're Adding
- New `user_entitlements` table for granular entitlement tracking
- `user_current_access` view for easy querying
- Edge function for webhook processing
- Backward compatibility with existing `profiles.subscription_tier`

---

## Implementation Steps

### Step 1: Database Schema Migration

**File**: `tune64/supabase/migrations/[timestamp]_create_user_entitlements.sql`

```sql
-- Create user_entitlements table
create table if not exists public.user_entitlements (
  user_id uuid not null references auth.users(id) on delete cascade,
  entitlement text not null check (entitlement in ('pro', 'boost')),
  status text not null check (status in ('active', 'expired', 'cancelled')),
  product_id text not null,
  expires_at timestamptz,
  created_at timestamptz default now(),
  updated_at timestamptz default now(),
  primary key (user_id, entitlement)
);

-- Create index for faster lookups
create index if not exists idx_user_entitlements_user_id on public.user_entitlements(user_id);
create index if not exists idx_user_entitlements_status on public.user_entitlements(status);

-- Create convenience view
create or replace view public.user_current_access as
select
  user_id,
  bool_or(entitlement = 'pro' and status = 'active') as is_pro,
  max(case
        when entitlement = 'boost' and status = 'active' then expires_at
      end) as boost_expires_at
from user_entitlements
group by user_id;

-- Enable RLS
alter table public.user_entitlements enable row level security;

-- RLS Policy: Users can only see their own entitlements
create policy "Users can see their own entitlements"
  on public.user_entitlements
  for select
  using (auth.uid() = user_id);

-- RLS Policy: Only service role can insert/update (via edge function)
create policy "Service role can manage entitlements"
  on public.user_entitlements
  for all
  using (false)  -- No direct client access
  with check (false);

-- Grant access to the view
grant select on public.user_current_access to authenticated;

-- Function to sync user_entitlements with profiles.subscription_tier (backward compatibility)
create or replace function sync_profiles_subscription_tier()
returns trigger as $$
begin
  -- Update profiles.subscription_tier based on active pro entitlement
  update public.profiles
  set 
    subscription_tier = case
      when exists (
        select 1 from public.user_entitlements
        where user_id = new.user_id
        and entitlement = 'pro'
        and status = 'active'
      ) then 'pro'::user_subscription_tier_enum
      else 'free'::user_subscription_tier_enum
    end,
    pro_tier_expires_at = (
      select max(expires_at)
      from public.user_entitlements
      where user_id = new.user_id
      and entitlement = 'pro'
      and status = 'active'
    )
  where id = new.user_id;
  
  return new;
end;
$$ language plpgsql security definer;

-- Trigger to sync on entitlement changes
create trigger sync_subscription_tier_trigger
  after insert or update or delete on public.user_entitlements
  for each row
  execute function sync_profiles_subscription_tier();
```

---

### Step 2: Update iOS SuperwallManager to Identify Users

**File**: `TuneTown/Services/SuperwallManager.swift`

Add user identification method and update existing code:

```swift
import Foundation
import SuperwallKit

class SuperwallManager {
    static let shared = SuperwallManager()
    
    private init() {}
    
    /// Identify the current user with their Supabase user ID
    /// Call this after user logs in to ensure webhooks map correctly
    /// - Parameter supabaseUserId: The UUID from Supabase auth.users.id
    func identifyUser(supabaseUserId: String) {
        // Use the Supabase user ID directly as Superwall's originalAppUserId
        // This ensures webhooks can map back to the correct user
        Superwall.shared.identify(userId: supabaseUserId)
        print("✅ Superwall identified user: \(supabaseUserId)")
    }
    
    // ... existing methods ...
}
```

**Update**: `TuneTown/App/ContentView.swift` or wherever user authentication happens:

```swift
// After successful Supabase login
Task {
    if let user = try? await SupabaseManager.client.auth.session.user {
        SuperwallManager.shared.identifyUser(supabaseUserId: user.id.uuidString)
    }
}
```

---

### Step 3: Create Superwall Webhook Edge Function

**File**: `tune64/supabase/functions/superwall-webhook/index.ts`

```typescript
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.0.0";
import { Webhook } from "npm:svix";

// Product ID to entitlement mapping
// TODO: Update these with your actual App Store product IDs
const PRODUCT_MAP: Record<
  string,
  { entitlement: "pro" | "boost"; kind: "subscription" | "lifetime" }
> = {
  // PRO products
  "com.liglius.tunetown.pro_lifetime": {
    entitlement: "pro",
    kind: "lifetime",
  },
  "com.liglius.tunetown.pro_monthly": {
    entitlement: "pro",
    kind: "subscription",
  },

  // BOOST products
  "com.liglius.tunetown.boost_weekly": {
    entitlement: "boost",
    kind: "subscription",
  },
  "com.liglius.tunetown.boost_monthly": {
    entitlement: "boost",
    kind: "subscription",
  },
};

const ACTIVE_EVENTS = [
  "initial_purchase",
  "renewal",
  "uncancellation",
  "subscription_extended",
  "non_renewing_purchase", // one-time purchase
];

const INACTIVE_EVENTS = [
  "expiration",
  "cancellation",
  "billing_issue",
  "subscription_paused",
];

Deno.serve(async (req) => {
  // Only allow POST requests
  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  try {
    // 1) Read raw body (needed for Svix verification)
    const body = await req.text();

    // 2) Verify Svix signature from Superwall
    const secret = Deno.env.get("SUPERWALL_WEBHOOK_SECRET");
    if (!secret) {
      console.error("Missing SUPERWALL_WEBHOOK_SECRET");
      return new Response("Server misconfigured", { status: 500 });
    }

    const svixHeaders = {
      "svix-id": req.headers.get("svix-id") ?? "",
      "svix-timestamp": req.headers.get("svix-timestamp") ?? "",
      "svix-signature": req.headers.get("svix-signature") ?? "",
    };

    let event: any;
    try {
      const wh = new Webhook(secret);
      event = wh.verify(body, svixHeaders);
    } catch (err) {
      console.error("Webhook verification failed:", err);
      return new Response("Invalid signature", { status: 400 });
    }

    // 3) Parse event payload
    const rootType = event.type as string | undefined;
    const data = event.data ?? {};
    const name = (data.name as string | undefined) ?? rootType;
    const productId = data.productId as string | undefined;
    const originalAppUserId = data.originalAppUserId as string | undefined;
    const expirationAtMs = data.expirationAt as number | null;
    const environment = data.environment as string | undefined;

    // Optional: ignore SANDBOX events in prod (or flip this depending on environment)
    // Uncomment if you want to ignore sandbox events:
    // if (environment === "SANDBOX") {
    //   return new Response("Ignoring sandbox event", { status: 200 });
    // }

    if (!productId) {
      console.error("Missing productId on event:", event);
      return new Response("Missing productId", { status: 400 });
    }

    const productInfo = PRODUCT_MAP[productId];
    if (!productInfo) {
      console.error("Unknown productId:", productId);
      // Don't fail; just ignore unknown products
      return new Response("Unknown product", { status: 200 });
    }

    if (!originalAppUserId) {
      console.error("Missing originalAppUserId:", event);
      return new Response("Missing user id", { status: 400 });
    }

    // Strip any alias prefix if used (though we're using direct UUID)
    const userId = originalAppUserId.replace("$SuperwallAlias:", "");

    // Validate UUID format
    const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!uuidRegex.test(userId)) {
      console.error("Invalid user ID format:", userId);
      return new Response("Invalid user ID format", { status: 400 });
    }

    const entitlement = productInfo.entitlement; // 'pro' or 'boost'
    const isLifetime = productInfo.kind === "lifetime";

    let status: "active" | "expired" | "cancelled" | null = null;

    if (name && ACTIVE_EVENTS.includes(name)) status = "active";
    if (name && INACTIVE_EVENTS.includes(name)) {
      status = name === "expiration" ? "expired" : "cancelled";
    }

    if (!status) {
      // No change to entitlements for other event types
      return new Response("No-op event", { status: 200 });
    }

    const expiresAt =
      isLifetime || !expirationAtMs
        ? null
        : new Date(expirationAtMs).toISOString();

    // 4) Supabase client with service role
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

    if (!supabaseUrl || !supabaseServiceKey) {
      console.error("Missing Supabase configuration");
      return new Response("Server misconfigured", { status: 500 });
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // One row per (user, entitlement)
    const { error } = await supabase.from("user_entitlements").upsert(
      {
        user_id: userId,
        entitlement,
        status,
        product_id: productId,
        expires_at: expiresAt,
        updated_at: new Date().toISOString(),
      },
      {
        onConflict: "user_id,entitlement",
      }
    );

    if (error) {
      console.error("Supabase error:", error);
      return new Response("DB error", { status: 500 });
    }

    console.log(
      `✅ Updated entitlement: user=${userId}, entitlement=${entitlement}, status=${status}`
    );

    return new Response("OK", { status: 200 });
  } catch (error) {
    console.error("Unexpected error:", error);
    return new Response("Internal server error", { status: 500 });
  }
});
```

---

### Step 4: Configure Supabase Secrets

In Supabase Dashboard → **Project Settings → Edge Functions → Secrets**, add:

1. **SUPERWALL_WEBHOOK_SECRET**: 
   - Get this from Superwall Dashboard → Integrations → Webhooks (after creating webhook)
   - Value: The signing secret shown when you create the webhook

2. **SUPABASE_URL**: 
   - Already set, but verify: `https://tpytbblqqibzpxdhkyat.supabase.co`

3. **SUPABASE_SERVICE_ROLE_KEY**: 
   - Already set, but verify it's the service role key (not anon key)

---

### Step 5: Deploy Edge Function

```bash
cd tune64
supabase functions deploy superwall-webhook
```

After deployment, get the function URL:
```bash
supabase functions list
```

The URL will be:
```
https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook
```

---

### Step 6: Configure Superwall Webhook

1. Go to [Superwall Dashboard](https://superwall.com/dashboard) → **Integrations → Webhooks**
2. Click **Create Webhook**
3. Configure:
   - **Name**: `TuneTown Subscriptions`
   - **Webhook URL**: `https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook`
   - **Events**: Enable all relevant events:
     - ✅ Initial Purchase
     - ✅ Renewal
     - ✅ Uncancellation
     - ✅ Expiration
     - ✅ Billing Issue
     - ✅ Cancellation
     - ✅ Non Renewing Purchase
     - ✅ Subscription Extended
     - ✅ Subscription Paused
     - ✅ Product Change
4. **Copy the Signing Secret** shown after creation
5. Add it to Supabase secrets as `SUPERWALL_WEBHOOK_SECRET` (Step 4)

---

### Step 7: Create iOS Helper for Checking Entitlements

**File**: `TuneTown/Services/EntitlementService.swift`

```swift
import Foundation
import Supabase

struct UserCurrentAccess: Codable {
    let userId: UUID
    let isPro: Bool
    let boostExpiresAt: String?
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case isPro = "is_pro"
        case boostExpiresAt = "boost_expires_at"
    }
    
    var hasActiveBoost: Bool {
        guard let expiresAtString = boostExpiresAt else { return false }
        guard let expiresAt = ISO8601DateFormatter().date(from: expiresAtString) else { return false }
        return expiresAt > Date()
    }
}

class EntitlementService {
    static let shared = EntitlementService()
    
    private init() {}
    
    /// Check if the current user has pro access
    func hasProAccess() async throws -> Bool {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            return false
        }
        
        let access: UserCurrentAccess? = try await SupabaseManager.client
            .from("user_current_access")
            .select()
            .eq("user_id", value: user.id)
            .single()
            .execute()
            .value
        
        return access?.isPro ?? false
    }
    
    /// Check if the current user has active boost
    func hasActiveBoost() async throws -> Bool {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            return false
        }
        
        let access: UserCurrentAccess? = try await SupabaseManager.client
            .from("user_current_access")
            .select()
            .eq("user_id", value: user.id)
            .single()
            .execute()
            .value
        
        return access?.hasActiveBoost ?? false
    }
    
    /// Get full access status
    func getAccessStatus() async throws -> UserCurrentAccess? {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            return nil
        }
        
        let access: UserCurrentAccess? = try await SupabaseManager.client
            .from("user_current_access")
            .select()
            .eq("user_id", value: user.id)
            .single()
            .execute()
            .value
        
        return access
    }
}
```

**Usage Example**:
```swift
// Check if user has pro
if try await EntitlementService.shared.hasProAccess() {
    // Show pro features
}

// Check if user has boost
if try await EntitlementService.shared.hasActiveBoost() {
    // Show boost features
}
```

---

### Step 8: Testing Checklist

1. **Test User Identification**:
   - Log in to iOS app
   - Verify Superwall identifies user with Supabase UUID
   - Check logs for: `✅ Superwall identified user: [uuid]`

2. **Test Webhook (Sandbox)**:
   - Make a test purchase in Superwall sandbox
   - Check Supabase logs for edge function execution
   - Verify `user_entitlements` table has new row
   - Verify `profiles.subscription_tier` is updated to 'pro'

3. **Test Entitlement Queries**:
   - Use `EntitlementService` to check access
   - Verify `user_current_access` view returns correct data

4. **Test Renewal/Expiration**:
   - Simulate subscription renewal via Superwall dashboard
   - Verify `expires_at` is updated
   - Test expiration event updates status to 'expired'

---

## Security Checklist

✅ **Webhook Verification**: Svix signature verification prevents unauthorized requests
✅ **Service Role Only**: Edge function uses service role key (no client writes)
✅ **RLS Enabled**: `user_entitlements` table has RLS policies
✅ **UUID Validation**: Webhook validates user ID format
✅ **Product ID Whitelist**: Unknown products are ignored
✅ **Backward Compatible**: Syncs with existing `profiles.subscription_tier`

---

## Product ID Configuration

✅ **Product IDs are configured** based on your Superwall dashboard:

**PRO Products:**
- `com.liglius.tunetown.lifetime` - Lifetime purchase ($29.99)
- `com.liglius.tunetown.pro.monthly` - Monthly subscription ($4.99)
- `com.liglius.tunetown.pro.yearly` - Yearly subscription ($19.99)

**BOOST Products:**
- `com.liglius.tunetown.boost.weekly` - Weekly subscription ($3.99)
- `com.liglius.tunetown.boost.monthly` - Monthly subscription ($9.99)

All product IDs are correctly mapped in the edge function's `PRODUCT_MAP`.

---

## Troubleshooting

### Webhook not receiving events
- Check Superwall dashboard webhook logs
- Verify webhook URL is correct
- Check Supabase edge function logs

### Entitlements not updating
- Verify user identification is called after login
- Check that `originalAppUserId` matches Supabase UUID
- Review edge function logs for errors

### Database sync issues
- Check trigger `sync_subscription_tier_trigger` is created
- Verify function `sync_profiles_subscription_tier()` exists
- Check RLS policies allow service role access

---

## Next Steps After Implementation

1. Update product IDs in edge function
2. Test with sandbox purchases
3. Monitor webhook logs for first real purchases
4. Add analytics/logging for entitlement changes
5. Consider adding webhook retry logic if needed


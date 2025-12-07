# Webhook Authentication Options: Custom Header vs Disable JWT

## Two Valid Approaches

You have two options to fix the 401 error. Both are valid, but have different trade-offs.

---

## Option 1: Disable JWT Verification (Current Solution) ✅

**What I already did:**
- Added `verify_jwt = false` to `config.toml`

**Pros:**
- ✅ Standard approach for webhooks
- ✅ Relies on Svix signature verification (proper webhook security)
- ✅ No need to share Supabase keys with Superwall
- ✅ Less configuration needed

**Cons:**
- ⚠️ Function is "publicly accessible" (but still secured by Svix signatures)
- ⚠️ Requires config.toml change (might not work in all deployment scenarios)

---

## Option 2: Use Custom Header (Alternative Solution)

**How it works:**
1. Superwall sends Supabase anon key (or custom secret) in a header
2. Function checks this header to pass Supabase's JWT check
3. Then still verifies Svix signature

**Pros:**
- ✅ Satisfies Supabase's JWT requirement
- ✅ Adds an extra layer of authentication
- ✅ No need to modify config.toml

**Cons:**
- ⚠️ Need to share Supabase anon key with Superwall (or manage custom secret)
- ⚠️ Anon key is already public (but still better than nothing)
- ⚠️ More configuration in Superwall dashboard
- ⚠️ Redundant security (Svix signatures already handle this)

---

## Recommendation: Use Both (Defense in Depth)

**Best approach:** Use custom header **IN ADDITION** to keeping `verify_jwt = false`. This provides defense in depth:

1. **Layer 1**: Custom header check (quick rejection of invalid requests)
2. **Layer 2**: Svix signature verification (proper webhook authentication)

---

## Implementation: Add Custom Header Support

If you want to use the custom header approach:

### Step 1: Update Function Code

Add a check at the beginning of the function for a custom header:

```typescript
Deno.serve(async (req) => {
  // Only allow POST requests
  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  // Optional: Check custom header for quick validation
  // This helps pass Supabase's auth check if config.toml doesn't work
  const customAuthHeader = req.headers.get("X-Webhook-Auth");
  const expectedAuthSecret = Deno.env.get("WEBHOOK_AUTH_SECRET");
  
  if (expectedAuthSecret && customAuthHeader !== expectedAuthSecret) {
    console.error("Invalid webhook auth header");
    return new Response("Unauthorized", { status: 401 });
  }

  try {
    // ... rest of your existing code (Svix verification, etc.)
```

### Step 2: Configure in Superwall Dashboard

1. Go to Superwall Dashboard → Integrations → Webhooks → Your Webhook
2. Click "Add Header" or "Custom Headers"
3. Add:
   - **Header Name**: `X-Webhook-Auth`
   - **Header Value**: [Secret value] (or Supabase anon key)

### Step 3: Add Secret to Supabase

```bash
# In Supabase Dashboard → Edge Functions → Secrets
# Add: WEBHOOK_AUTH_SECRET = [your-secret-value]
```

---

## Which Approach to Use?

### Use Option 1 (Disable JWT) if:
- ✅ `config.toml` works in your deployment
- ✅ You want the simplest setup
- ✅ You trust Svix signature verification alone

### Use Option 2 (Custom Header) if:
- ✅ `config.toml` doesn't work in production
- ✅ You want defense in depth
- ✅ You prefer explicit authentication headers

### Use Both (Recommended) if:
- ✅ You want maximum security
- ✅ You want redundancy in case one method fails
- ✅ You don't mind extra configuration

---

## My Recommendation

**Keep `verify_jwt = false` AND add custom header check** for defense in depth:

1. **Custom header** = Quick validation, helps if config doesn't work
2. **Svix signature** = Proper webhook authentication (primary security)
3. **Config setting** = Platform-level protection

This gives you three layers of security.

---

## Quick Decision Guide

**If Superwall dashboard has "Custom Headers" option:**
→ **Yes, use it!** Add a header with a shared secret for extra security.

**If config.toml works after redeploy:**
→ Both methods together = best security ✅

**If you want simplest solution:**
→ Just `verify_jwt = false` is sufficient (Svix handles security) ✅

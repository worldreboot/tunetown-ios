# Debugging send-push Authorization Issue

## Current Status
The function is returning 401 Unauthorized. I've added debug logging to help diagnose the issue.

## Next Steps

1. **Deploy the updated function** with debug logging:
   ```bash
   cd tune64
   supabase functions deploy send-push
   ```

2. **Run the test again**:
   ```bash
   scripts/backend/test-send-push.sh YOUR_SERVICE_ROLE_KEY 3c2c6ead-e4ce-427b-b3d7-0c7328e961f3
   ```

3. **Check the function logs** in Supabase Dashboard:
   - Go to Edge Functions → send-push → Logs
   - Look for the debug output showing:
     - Whether auth headers are present
     - Whether service role key is available
     - Key lengths (to see if they match)

## Possible Issues

### Issue 1: SUPABASE_SERVICE_ROLE_KEY not available
Supabase Edge Functions should automatically have access to `SUPABASE_SERVICE_ROLE_KEY`, but if it's not set, the function will fail authorization.

**Solution**: The key should be automatically available. If not, check Supabase project settings.

### Issue 2: Key mismatch
The provided key might not match the expected key exactly (whitespace, encoding, etc.).

**Solution**: The debug logs will show the first 20 characters of both keys to help identify mismatches.

### Issue 3: Header format
The Authorization header might not be in the expected format.

**Solution**: The updated code now handles both `Bearer TOKEN` and just `TOKEN` formats.

## Alternative: Temporarily Remove Authorization (For Testing Only)

If you want to test the OneSignal integration first, you can temporarily comment out the authorization check:

```typescript
// Temporarily disable for testing
// if (!SUPABASE_SERVICE_ROLE_KEY || !providedKey || providedKey !== SUPABASE_SERVICE_ROLE_KEY) {
//   return new Response(...);
// }
```

**⚠️ WARNING**: Only do this for testing! Re-enable authorization before production.

## Check Function Logs

After deploying and testing, check the logs to see what the debug output shows. This will help us identify the exact issue.

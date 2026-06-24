# Checking SUPABASE_SERVICE_ROLE_KEY

## The Issue
The `send-push` function is returning 401 Unauthorized. This might be because `SUPABASE_SERVICE_ROLE_KEY` is not available as an environment variable.

## Supabase Edge Functions and Service Role Key

In Supabase Edge Functions, `SUPABASE_SERVICE_ROLE_KEY` should be **automatically available** as an environment variable. However, if it's not working, you may need to verify:

1. **Check if it's set as a secret** (though it should be automatic):
   ```bash
   cd tune64
   supabase secrets list
   ```

2. **If it's not listed, you might need to set it** (though this is unusual):
   ```bash
   supabase secrets set SUPABASE_SERVICE_ROLE_KEY=your_service_role_key_here
   ```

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

3. **Check the response** - it will now include debug information showing:
   - Whether the service role key is available
   - Key lengths
   - First 20 characters of both keys (to help identify mismatches)

4. **If the service role key is empty**, you may need to set it as a secret manually.

## Alternative: Use Supabase Client Library

If the environment variable approach doesn't work, we could modify the function to use the Supabase client library's built-in authentication, but the current approach should work if the secret is properly configured.

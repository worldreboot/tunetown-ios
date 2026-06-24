# Deploy Updated send-push Function

The authorization check has been fixed. You need to deploy the updated function.

## Deploy Command

```bash
cd tune64
supabase functions deploy send-push
```

## What Was Fixed

The authorization check was updated to:
1. Check both `Authorization` header and `apikey` header (Supabase can send either)
2. Extract the key from either header
3. Compare directly to the service role key

This matches the pattern used in other Edge Functions like `rhythm-game-get-chart`.

## After Deployment

Once deployed, run the test again:

```bash
scripts/backend/test-send-push.sh YOUR_SERVICE_ROLE_KEY 3c2c6ead-e4ce-427b-b3d7-0c7328e961f3
```

The function should now accept your authorization and send the notification.

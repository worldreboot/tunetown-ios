# How to Get Your OneSignal REST API Key

**Verified with official OneSignal documentation** ✅

## Step-by-Step Instructions

### 1. Log In to OneSignal Dashboard

1. Go to [OneSignal Dashboard](https://app.onesignal.com/) or [onesignal.com](https://onesignal.com)
2. Sign in with your OneSignal account credentials

### 2. Select Your App

1. After logging in, you'll see a list of your applications
2. Click on your **TuneTown** app (or the app you want to configure)
3. If you only have one app, you may be taken directly to it

### 3. Navigate to Settings

1. In the **left-hand menu/sidebar**, click on **Settings**
2. From the Settings menu, select **Keys & IDs**

### 4. Find Your REST API Key

1. On the **Keys & IDs** page, you'll see several keys and IDs:
   - **REST API Key** ← This is what you need!
   - **OneSignal App ID** (you already have this: `e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a`)
   - Other keys (Web Push, etc.)

2. The **REST API Key** will be displayed on this page
   - It's a long alphanumeric string
   - Used for authenticating API requests

3. Click the **copy icon** (📋) or copy button next to the REST API Key to copy it

### 5. Additional Resources

- **Official Documentation**: [OneSignal Keys & IDs Guide](https://documentation.onesignal.com/docs/keys-and-ids)
- **Video Guide**: [How to Locate Your OneSignal Keys and IDs](https://www.youtube.com/watch?v=tFUAI4a8Ub0)

### 5. Use the Key

Once you have the REST API Key copied, use it to set your Supabase secret:

```bash
cd tune64
supabase secrets set ONESIGNAL_API_KEY=paste_your_key_here
```

**Important**: 
- Keep this key secure! Don't share it publicly or commit it to version control
- It's already set up to be stored as a Supabase secret (which is secure)
- The key allows full access to send notifications from your OneSignal app

## Visual Guide

The REST API Key is typically located at:
```
OneSignal Dashboard → Settings → Keys & IDs → REST API Key
```

## Troubleshooting

### Can't Find the REST API Key?

1. **Make sure you're logged in** to the correct OneSignal account
2. **Check you're viewing the correct app** (TuneTown)
3. **Look for "Settings" in the sidebar** - it might be collapsed
4. **Check if you have the right permissions** - you need to be an admin or owner of the app

### Key is Grayed Out or Not Visible?

- You might not have the right permissions for this app
- Ask the app owner to give you admin access
- Or create a new OneSignal app under your own account

## Alternative: Create a New App

If you can't access the existing app:

1. Click **New App/Website** in the OneSignal dashboard
2. Follow the setup process again
3. You'll see the REST API Key during or after setup
4. Note: You'll need to update the App ID in your `Info.plist` if you create a new app

## Security Note ⚠️

**Important**: Treat your REST API Key like a password!

According to OneSignal's official documentation:
- **Do NOT share it** with unauthorized persons
- **Do NOT expose it** in your app code
- **Do NOT store it** in public repositories or version control
- **Do NOT commit it** to git

The REST API Key grants full access to:
- Send notifications to all your users
- Access your OneSignal account data  
- Potentially incur charges on your account

**✅ Using Supabase secrets is the correct and secure approach!** This keeps the key out of your codebase and safely stored in Supabase's secure environment.

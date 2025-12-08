# Setting StoreKit Configuration to "None"

## Why This Matters

Setting StoreKit Configuration to "None" ensures that:
- ✅ The app uses **real StoreKit** (not local testing)
- ✅ Purchases go through **Apple's sandbox servers** (for TestFlight)
- ✅ **Webhooks will work** because transactions are real
- ✅ **No local StoreKit configuration file** interferes with testing

## Steps to Set StoreKit Configuration to "None"

### Method 1: In Xcode (Recommended)

1. **Open your Xcode project**
   ```bash
   open TuneTown.xcodeproj
   ```

2. **Select the Scheme**
   - At the top of Xcode, click on the scheme dropdown (next to the play/stop buttons)
   - It should show "TuneTown" or similar
   - Click on it and select **"Edit Scheme..."**

3. **Navigate to Options**
   - In the left sidebar, click on **"Run"** (under "Test" section)
   - Click on the **"Options"** tab at the top

4. **Set StoreKit Configuration**
   - Find **"StoreKit Configuration"** dropdown
   - Select **"None"** from the dropdown
   - (If it's already set to a `.storekit` file, change it to "None")

5. **Save**
   - Click **"Close"** to save the changes

### Method 2: Via Scheme File (If you want to automate it)

If you want to set this programmatically, you can edit the scheme file directly:

1. **Find the scheme file**
   - Location: `TuneTown.xcodeproj/xcshareddata/xcschemes/TuneTown.xcscheme`
   - Or: `TuneTown.xcodeproj/xcuserdata/[your-username]/xcschemes/TuneTown.xcscheme`

2. **Edit the scheme file**
   - Look for `<StoreKitConfigurationFileReference>` or similar
   - Remove or set it to empty/none

**Note**: If you regenerate the project with XcodeGen, you may need to set this again.

## Verify It's Set Correctly

1. **Run the app** in Xcode
2. **Check the console logs** - you should see real StoreKit transactions
3. **Make a test purchase** - it should go through Apple's sandbox
4. **Check webhooks** - they should fire because transactions are real

## What This Fixes

- ✅ Prevents local StoreKit configuration from interfering
- ✅ Ensures all purchases use real Apple servers
- ✅ Makes webhooks work properly
- ✅ Prevents old/anonymous user IDs from local testing

## Important Notes

- **For TestFlight**: StoreKit Configuration should be "None" (uses sandbox)
- **For Production**: StoreKit Configuration is automatically "None"
- **For Local Testing**: Only use StoreKit Configuration files if you're testing UI, not webhooks

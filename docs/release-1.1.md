# Release 1.1.0

Two release branches, one per repo, both named `release/1.1`:

- **iOS** (`worldreboot/tunetown-ios`): based on `main` (14054d6), version 1.1.0, build 9. Codemagic sets the real build number.
- **Backend** (`tune64`): based on `master` (c48b5d8).

## What's in it

### iOS

| Branch | What it does |
| --- | --- |
| `main` (already pushed) | Rhythm game runs on its own render thread, input timing is smoother, and the notes no longer jump when the countdown ends |
| `fix/attestation-app-identity` | Attestation server checks App Attest against the configured app identity |
| `feature/monetization-round1` | Coin shop, starter pack, crate odds sheet, and first-time Superwall placements (`first_crate_opened`, `first_run_finished`); referrals give a month of Pro |
| `fix/rhythm-run-integrity` | Requests a run token when the countdown starts, sends it with the score, and shows when the daily coin limit is reached |
| `ci/codemagic-windows-debugging` | Codemagic TestFlight pipeline, Sentry crash reporting (Debug/TestFlight only), device log streaming from Windows, iOS unit tests in CI |
| `perf/ui-cards-images` | Cheaper card grids and image loading: still cards are flattened, borders and badges stop redrawing, and long titles slide once while the grid is idle |
| `chore/remove-ai-card-images` | Removes the old AI card artwork; every card uses the standard card design |

### Backend

| Branch | What it does |
| --- | --- |
| `fix/rewards-and-function-auth` | Blocks rhythm reward replays, referral Pro farming and coin job abuse |
| `fix/crate-economy-security` | Crate prices are set server-side; crate opening is locked down |
| `fix/entitlements-and-claim-races` | Hardens Superwall entitlements; locks trade offers on accept |
| `feature/monetization-round1` | `redeem-coin-purchase`, coin purchase table, crate odds, monthly referral Pro |
| `feature/in-function-app-attest` | App Attest is verified inside the edge functions instead of on Fly.io |
| `fix/rhythm-run-integrity` | Scores against the full chart; adds run tokens and a daily coin cap |
| `fix/rhythm-chart-cache` | Stops regenerating charts by age and restarts stuck generations (**already live in prod**) |
| `chore/retire-ai-card-images` | AI card image functions return 410 (**already live in prod**) |
| `test/ci-and-db-tests` | Backend CI workflow, plus edge function and database tests |

## Left out

- `prototype/jewel-case-drops`: the 3D jewel-case drops.
- `codex/beatstar-rhythm-game`: ships assets taken from Beatstar.
- `xtool-port`: Windows/WSL dev-build tooling. Not needed in an App Store build.
- `perf-test/*`: measurement-only builds.

## Production state (checked 2026-11-05)

Already applied to the database:
- `20261029210000_rhythm_attestation_replay_protection`
- `20261105120000_rhythm_run_tokens_and_daily_cap`

Already deployed from these branches:
- `get-challenge`, `register-device`, `rhythm-game-submit-run`, `rhythm-game-get-chart`
- the four retired AI image functions

Still to do: the migrations and functions below.

## Deploy order

1. **Database migrations.** Run `supabase db push` from the backend release branch. It applies:
   - `20261029200000_server_side_crate_pricing`
   - `20261029200100_lock_down_lootbox_rpcs`
   - `20261029210100_referral_lifetime_pro_qualified_only`
   - `20261029210200_restrict_claim_coin_jobs`
   - `20261029220000_processed_webhook_events`
   - `20261029220100_lock_trade_offer_on_accept`
   - `20261104120000_referral_pro_months`
   - `20261104120100_coin_purchases_and_crate_odds`

   Run the database tests first, either in CI or with `scripts/ci/test-db.sh`. Two of these migrations were fixed after the tests caught them failing against the production schema.

2. **Edge functions.** Deploy these:
   - `crate-purchase`
   - `claim-appsflyer-referral`
   - `superwall-webhook`
   - `redeem-coin-purchase` (new)

   Re-deploy these from the release branch so prod matches git:
   - `get-challenge`
   - `register-device`
   - `rhythm-game-submit-run`
   - `rhythm-game-get-chart`

   Command for each:
   ```
   supabase functions deploy <name> --project-ref tpytbblqqibzpxdhkyat --use-api
   ```
   Add `--no-verify-jwt` only for functions that have JWT verification off today (`superwall-webhook`). The others listed have it on.

3. **App Store Connect.**
   - Coin packs, starter pack and `pro.annual` ($29.99) are created. Lifetime Pro was dropped.
   - Attach the in-app purchases to the 1.1.0 version so they go through review with it.

4. **iOS build.**
   - Merge `release/1.1` into `main` and push. Codemagic builds it and submits it to TestFlight.
   - Codemagic needs its `sentry` group (`SENTRY_DSN`, `SENTRY_AUTH_TOKEN`, `SENTRY_ORG`, `SENTRY_PROJECT`) and the App Store Connect API key set. The steps are in `docs/release-build/CODEMAGIC_SETUP.md`.

5. **Superwall.** Check that the `first_crate_opened` and `first_run_finished` placements have paywalls attached.

6. **Before submitting**, smoke-test the TestFlight build:
   - buy a coin pack in the sandbox
   - open a crate and check the odds sheet
   - finish a rhythm run and check the coins and the daily limit message
   - send a referral
   - scroll the library and check the card titles
   - open a card's focused view

## Leftovers after release

- The pg_cron job still calls `poll-kie-card-designs`, which now returns 410. It can be unscheduled.
- The Fly.io attestation server is no longer used once the edge functions verify App Attest. Shut it down after the release is stable.

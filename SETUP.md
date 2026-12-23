# Spin & Win Money Gift

A small Nuxt 4 + Supabase app with editable prize inventory and atomic prize claims. Default inventory: 2×₱20, 2×₱50, 1×₱100, 1×₱200, 1×₱500.

## 1. Create the Supabase project

1. Create a project at https://supabase.com/.
2. Open **SQL Editor**.
3. In `supabase/schema.sql`, replace `CHANGE-ME-TO-A-LONG-RANDOM-PASSWORD` in both places with a long private password you choose. Keep it private.
4. Run the full SQL script.
5. In **Project Settings → API**, copy the Project URL and anon/public key.

## 2. Run locally

```bash
npm install
cp .env.example .env
```

Put your Supabase Project URL and anon key into `.env`, then:

```bash
npm run dev
```

Player page: `http://localhost:3000/?game=birthday-gift`
Admin page: `http://localhost:3000/?game=birthday-gift&admin=1`

Enter the private admin password you used in the SQL script. Do not share the admin URL or password with players. The Copy player link button copies the non-admin URL.

## 3. Deploy to Vercel

1. Push this folder to a private or public GitHub repository.
2. Import the repository at https://vercel.com/new.
3. Add environment variables `NUXT_PUBLIC_SUPABASE_URL` and `NUXT_PUBLIC_SUPABASE_ANON_KEY` in Vercel project settings.
4. Deploy. Vercel should detect Nuxt automatically.
5. Open the deployed URL with `?game=birthday-gift&admin=1` to manage prizes; share the URL without `&admin=1` with players.

## Notes and limitations

- The SQL `claim_gift_prize` function locks the game row and claims/decrements a prize in one transaction, preventing two simultaneous players from claiming the same last prize.
- The prize result is selected and recorded by Supabase, not trusted from the browser.
- The UI refreshes shared inventory every 2.5 seconds so other players see claimed prizes disappear.
- This starter is a working foundation, not a payment processor. You still transfer the winning amount manually through MariBank or GoTyme.
- The Reset button restores each prize to the quantity last saved in the admin editor and clears the claim history.
- The wheel graphic is decorative in this first version; the prize is securely drawn by the database. The visual wheel does not yet label each segment with the current prize amounts.

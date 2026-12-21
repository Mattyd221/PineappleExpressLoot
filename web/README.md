# Pineapple Express Loot - website

Raiders look up their reserves, weeks and wins. Officers bring the addon's data in, settle differences, and send data back.
The addon stays the source of truth. No packages to install: it is Node 22 and SQLite (built in).

## What it does

- **Public pages (no sign-in):** look up a raider, reserves by item or raider, awards, roster. Roll ranges and win caps use the same maths as the addon.
- **Officers (Discord sign-in):**
  - **Sync:** paste an addon export (`/pxl`, Distribution, Sync). The first import loads it. Later imports show every difference with Site / Export buttons. Nothing changes until every row has an answer. "Replace everything" mirrors the addon exactly.
  - **Softres.it import:** counts the week once per raider and item, two reserves per raider.
  - **Send to the addon:** creates a string you paste into the addon's Sync tab.
  - **Manage:** fix class, name items the addon has not named.
  - **History:** every change, and a snapshot saved before each one that you can go back to.

## Set up

1. **Discord app.** At https://discord.com/developers/applications create an application. Under OAuth2 add the redirect `https://YOUR-SITE/auth/callback` (the same address as `BASE_URL`, plus `/auth/callback`). Copy the client id and secret.
2. **Settings.** `cp .env.example .env` and fill it in. Put your own Discord user id in `OFFICER_DISCORD_IDS`. To use a role instead, set `DISCORD_GUILD_ID` and `OFFICER_ROLE_IDS`.
3. **Run.** `docker compose up -d --build`. The site listens on port 3000. Put your HTTPS reverse proxy in front of it and point it at that port.
4. **First import.** Sign in, open Sync, paste the export from the addon.

## Updating and backing up

- Update: replace the files, then `docker compose up -d --build`. The data is in the `pineapple-data` volume and is kept.
- Back up: `docker run --rm -v pineapple-data:/data -v "$PWD":/backup alpine tar czf /backup/pineapple-data.tgz /data`
- The History page keeps the last 40 snapshots inside the database too.

## Without Docker

`node server/index.js` (Node 22.13 or newer). Settings come from the environment. `DB_FILE` sets where the database file goes.
For trying it out on your own machine set `DEV_LOGIN=1`: the sign-in link then signs you in as an officer with no Discord. Never use that on a server other people can reach.

## Tests

`npm test`


## Pages

Everyone (read only): **Raiders** (search, reserves, weeks, wins), **Reserves** (this week, by item or by raider), **Loot history** (everything awarded, filterable by raider) and **Armory** (gear and character render for any Forever character).

Officers (after Discord sign-in): **Roster** (import from Softres.it by raid id or paste, add, edit and remove raiders, change classes, specs and win counts, name items), **Sync** (addon export in, string back out with conflict review) and **History** (change log and snapshots).

## Armory setup

The Armory reads WoW Forever characters from the Battle.net profile API (`profile-forever-{region}`; characters are `{name}-{surname}`). Create a client at https://develop.battle.net, then set `BNET_CLIENT_ID` and `BNET_CLIENT_SECRET`. Without them the Armory page explains it is not set up. Battle.net only lists characters from level 10, after their first logout, and the render can lag by hours.

Officers can open "raw Battle.net response" at the bottom of any Armory page to see exactly what the API returned.

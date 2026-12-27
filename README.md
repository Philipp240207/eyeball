# Eyeball

A daily eye test for your sense of proportion. Five quick tests a day, the same five for everyone.

This is a static site with no build step and no server code:
- `index.html`: the whole game.
- `fonts`, `icons` and `og.jpg` (the link preview picture).
- `manifest.webmanifest` and `sw.js`: let players install Eyeball as an app and play offline.
- `reminders`: calendar files for the daily reminder, one per time of day.

## Publish with GitHub Pages

1. Put all of these files and folders in the root of a public repository.
2. In the repository, open Settings, then Pages.
3. Under "Build and deployment", choose "Deploy from a branch", pick the `main` branch and the `/ (root)` folder, and save.
4. The site appears at `https://<username>.github.io/<repository>/` after a minute or two.

## Today's numbers and friend groups

Both run on a free Supabase project. It is already set up and entered in `index.html`,
in the line that starts with `const BACKEND =`. That line holds the project URL and the project's
publishable key. The key is made to be public. Never put a secret key into this file.

To move to another Supabase project: run `backend/supabase.sql` once in its SQL Editor and replace
the URL and key in that line. With an empty URL the game still works and both stay hidden.

What gets stored:
- Today's numbers: for each finished Daily, a random id made fresh for that one Daily, the Daily's
  number, the total and the five test scores. No names, no accounts, and nothing that links two days.
  Players can keep their points out under "How it works", which also deletes what they sent before.
- Friend groups: the group's name and six-letter code, and for each member a random id that stays in
  their browser, the name they pick for the group and their daily totals. Only members can see a group.

## Notes

- Progress, streaks and settings are stored in the browser of each player (localStorage). The nerd stats on
  the star chart page are worked out there too, from that browser's own Dailies, and are never sent anywhere.
- Supabase pauses free projects whose database sees too little use for a week. The workflow
  `.github/workflows/keepalive.yml` asks the database for the day's totals three times a day to
  prevent that. If the database cannot be reached, the run fails and GitHub tells you. If it is
  paused anyway, restore the project in the Supabase dashboard.
- GitHub switches scheduled workflows off after 60 days without any change to a public repository
  and sends a warning first. "Enable workflow" in the Actions tab turns it back on.
- Fonts: Fraunces and Hanken Grotesk, both under the SIL Open Font License.

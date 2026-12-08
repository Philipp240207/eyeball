# Eyeball

A daily eye exam for your sense of proportion. Five quick tests a day, the same five for everyone.

This is a static site: `index.html` plus the `fonts` folder. No build step and no server code.

## Publish with GitHub Pages

1. Put `index.html` and the `fonts` folder in the root of a public repository.
2. In the repository, open Settings, then Pages.
3. Under "Build and deployment", choose "Deploy from a branch", pick the `main` branch and the `/ (root)` folder, and save.
4. The site appears at `https://<username>.github.io/<repository>/` after a minute or two.

## Comparison with other players (optional)

The comparison runs on a free Supabase project. It is already set up and entered in `index.html`,
in the line that starts with `const BACKEND =`. That line holds the project URL and the project's
publishable key. The key is made to be public. Never put a secret key into this file.

To move to another Supabase project: run `backend/supabase.sql` once in its SQL Editor and replace
the URL and key in that line. With an empty URL the game still works and the comparison stays hidden.

What gets stored when a player opts in: a random id per browser, the exam number, the total and the
five test scores. No names and no accounts. "Stop sharing" in the game deletes the player's rows.

## Notes

- Progress, streaks and settings are stored in the browser of each player (localStorage).
- Supabase pauses free projects whose database sees too little use for a week. The workflow
  `.github/workflows/keepalive.yml` asks the database for the day's totals three times a day to
  prevent that. If the database cannot be reached, the run fails and GitHub tells you. If it is
  paused anyway, restore the project in the Supabase dashboard.
- GitHub switches scheduled workflows off after 60 days without any change to a public repository
  and sends a warning first. "Enable workflow" in the Actions tab turns it back on.
- Fonts: Fraunces and Hanken Grotesk, both under the SIL Open Font License.

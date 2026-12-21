---
name: release
description: Ship a new NotchOne version (beta or release) - version bump, What's new, notarized build, website update and deploy. Use when the user asks to release, ship, cut a beta, or publish a version.
---

# Releasing NotchOne

Done means: a notarized, stapled build; `website/` pointing at it (download, `update.json`, hero note, Changes page); the user has approved the deploy; two commits like the earlier releases (`chore: Beta N (0.9.N, build B) and its notes`, then `feat(site): Beta N on the Changes page; point at Beta N`).

## Facts the scripts don't tell you

- Versions: betas are `0.9.N`, shown as "Beta N"; `1.0.0` is the launch. Bump `CFBundleShortVersionString` and `CFBundleVersion` (+1) in `project.yml`. `xcodegen generate` rewrites `NotchOne/Info.plist` from it, so commit both.
- What's new appears in the notch after an update: `NotchOne/Core/WhatsNew.swift` plus its strings in `Localizable.xcstrings`, in all four languages. The website's Changes page is `website/changelog.js`, also in four languages.
- The app's update check reads `https://notchone.one/update.json`, which the release script writes into `website/`.
- The notary keychain profile is `notchone`. The user stored it with `xcrun notarytool store-credentials`. Claude never types the app-specific password; if the profile is missing, ask the user to run that command.

## Build

```bash
NOTARY_PROFILE=notchone SITE_URL=https://notchone.one scripts/release.sh
```

Don't pipe it through `tail`, because that hides a failing exit code. With `SITE_URL` it also builds the DMG, copies the zip and DMG to `website/downloads/`, and writes `update.json`, the download links and the hero note.

Known failures (seen in December 2026):
- `notarytool --wait` can fail with HTTP 403 ("required agreement missing") right after Apple changes its agreement. Check `xcrun notarytool info <id> --keychain-profile notchone`. If it says Accepted, finish by hand: staple, `spctl`, zip, `scripts/make-dmg.sh`, then the script's `SITE_URL` block.
- The DMG step (Finder layout through AppleScript) once stopped silently on the first run, so `website/` wasn't updated. Running `scripts/make-dmg.sh` again worked; then run the `SITE_URL` block by hand. Check that `website/update.json` names the new version.

## Deploy

Deploying puts the site live, so ask the user first. `npx --no-install wrangler deploy` fails here (there is no local wrangler). The cached copy works with the stored login:

```bash
~/.npm/_npx/c943b712072b77c4/node_modules/.bin/wrangler deploy
```

After it runs, check that `https://notchone.one/update.json` serves the new version.

# NotchOne

What the code doesn't show. The README covers what the app does and where things live.

- Tests: `xcodegen generate && xcodebuild -project NotchOne.xcodeproj -scheme NotchOne -derivedDataPath build test`. A Stop hook (`.claude/hooks/check.sh`) runs this when Swift sources or `project.yml` have changed, so a turn that breaks the build comes back with the errors.
- Change the Xcode project in `project.yml`, not in `NotchOne.xcodeproj`: the project is generated and not in git, so edits there are lost on the next `xcodegen generate`.
- `scripts/`, `docs/` and `design/` are gitignored and stay on this Mac, so changes there never reach a commit. Say so when one matters.
- Ask before replacing `/Applications/NotchOne.app` or quitting the running NotchOne, because that is the user's own copy. Run what you build from `build/`.
- User-facing text ships in English, Turkish, German and Spanish (`Localizable.xcstrings`, `website/i18n.js`, `website/changelog.js`). Add all four when you add text, because a missing language shows English on a translated screen.
- Releases follow the `release` skill.

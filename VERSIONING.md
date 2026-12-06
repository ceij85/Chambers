# Chambers versioning

Visible versioning begins with **0.3.0 (Build 10) — OMEN Qwen4**. The current release identity is always in `VERSION.json` and the running app's Settings.

The installed Mac copy checked on December 5, 2026 was **0.2.0 (Build 8)**. The working source was previously **0.2.0 (Build 9)**. Rebuilding or changing source does not update the installed application; install the new signed build through Xcode or TestFlight to replace that copy.

The running version appears below the Chambers name and in **Settings → About Chambers**, with **Copy Build Info** for troubleshooting. The native Mac executable also shows it in window titles and **About Chambers**. The installed app's own bundle metadata takes precedence, so an old binary cannot inherit a new version label from the working folder.

`VERSION.json` is the version source. The version tool synchronizes Debug and Release Xcode metadata and the compiled fallback used by the native Swift Package executable. It changes no bundle identifiers, signing settings, Keychain items, conversations or archive files.

From the project folder, before distributing another build of this release:

```sh
python3 scripts/version.py bump-build
```

That increments Build 10 to Build 11 while keeping version 0.3.0. Every distributed rebuild receives a larger build number; development compiles can keep the same release identity.

For a feature release, increase the middle version number. For a bug-fix release, increase the last number. Build numbers keep increasing across all releases:

```sh
python3 scripts/version.py release 0.4.0 --name "Next feature update"
python3 scripts/version.py release 0.4.1 --name "Bug fixes"
```

Inspect or verify the identity before building or archiving:

```sh
python3 scripts/version.py show
python3 scripts/version.py check
```

If `VERSION.json` was edited manually, run `python3 scripts/version.py sync` before building. Keep the manifest, generated Swift metadata and project version changes together in the same source revision.

The 0.3.0 update includes live Law/Fast/Deep selection, cancellable streaming with separate Thinking, image attachments, Open WebUI document processing, and final-answer-only voice. See `OMEN_QWEN4_BUILD_NOTES.md` for device smoke tests and the limits of local validation.

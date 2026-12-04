# AAJ development and deployment

- The user authorized automatic deployment after future builds on 2026-12-04. The current preview.4 was installed manually; begin automatic deployment with the next requested gameplay update. Do not deploy merely to test the deployment tooling itself.
- Default release workflow: `python tools/build_and_deploy.py`. It validates, builds the explicitly versioned runtime ZIP, waits for Cyberpunk2077.exe to exit, then deploys and verifies. Use its live process/session output to tell the user when they can launch the game. No additional confirmation is needed for this authorized workflow.
- If the game is running, leave the script waiting and continue when it exits. Never kill the game or install over a running session. This is a foreground script, not a scheduled automation.
- Before the first direct installation, the user will remove AAJ from Vortex and deploy that removal. Other mods may remain Vortex-managed. If AAJ entries or hardlinks remain, stop and explain the specific condition; do not modify the Vortex manifest/database/staging or bypass the checks.
- Preserve runtime settings, prison/locations JSON, saves, CET bindings and other mods. Use the deployer's backup, receipt and hash verification. Resolve detected local source/config edits before deploying; do not force overwrite them.
- Packaging alone remains available via `tools/build.py` and `tools/package_vortex.py`; those commands do not install. `tools/release.py` selects the package version; update runtime version strings and release docs too when bumping a release.
- Deployment tests: `python -m unittest discover -s tests -p test_deploy.py`. Tests must use temporary fake game directories. Live inspection: `python tools/deploy.py --dry-run` (no writes/waits; rejection while AAJ is Vortex-managed is expected).
- Existing resource validation and runtime-test limitations still apply. Never equate an offline compile or a successful deployment with verified in-game AI behavior.

# ime-ci-bench

Scripted verification bench for an Android input method, running on a
GitHub Actions emulator (API 34, x86_64, KVM).

- Manual dispatch only (`ime-verify` workflow): pass an `apk_url`
  (public GET) and a comma-separated `checks` list.
- Each check is `scripts/check_<name>.sh`, driven by adb + uiautomator
  dumps + screenshots; verdicts land in `evidence/results.txt`.
- Evidence is uploaded as a workflow artifact and committed to the
  `results` branch under `runs/<run_id>/`.
- No secrets are required: the only credential used is the workflow's
  built-in `GITHUB_TOKEN` (contents: write, for the evidence push).

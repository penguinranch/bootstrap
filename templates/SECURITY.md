# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in this project, please report it responsibly.

**Do not open a public GitHub issue for security vulnerabilities.**

Instead, please send details to: **[SECURITY_EMAIL]**

Include as much of the following information as possible:

- A description of the vulnerability
- Steps to reproduce or proof of concept
- The potential impact
- Any suggested fixes (optional)

## Response Timeline

- **Acknowledgment:** Within 48 hours of receiving the report
- **Initial assessment:** Within 5 business days
- **Fix or mitigation:** Aimed for within 30 days, depending on complexity

## Supported Versions

| Version | Supported |
| ------- | --------- |
| Latest  | ✅ Yes    |

## Security Measures in This Project

This project includes several security-by-default features:

- `.env` (gitignored) holds every sensitive value. None goes in code.
- Commits get SSH-signed once you give `make setup` a key and an SSH agent is reachable. If the agent wasn't reachable at setup time, unlock it and run `make doctor`.
- Dependabot opens PRs to keep dependencies current (turn on GitHub's Dependabot alerts, a repo setting, for vulnerability monitoring).
- Trivy scans the repo filesystem for CRITICAL/HIGH vulnerabilities on pushes and PRs to `main`, and once a week, so an advisory published after the last push still gets reported.
- Trivy does not report advisories for every ecosystem. It reported none for Hex (Elixir) when checked on 2026-12-20. An Elixir project must add `mix hex.audit` to the security workflow.
- A failed scan blocks a merge only when its job is a required status check. `.github/rulesets/main.json` holds a ruleset that makes the CI, security scan and PR title jobs required on `main` and blocks force pushes and deletion. It does nothing until you import it: see "Protect `main`" in the README.
- Secret scanning and push protection are repo settings, and they are off until you turn them on (Settings → Advanced Security). The pre-commit secret scan runs only on a machine that has the hooks installed, and `git commit --no-verify` skips it.
- Pre-commit hooks scan for secrets and run lint before every commit.
- The devcontainer has no access to the host's Docker daemon. Adding the `docker-outside-of-docker` feature gives every process in the container, AI agents included, root on the host. See "Docker inside the container" in the README before you add it.

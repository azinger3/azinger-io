# Repository privacy

- Before publishing changes, check staged, unstaged, and untracked files for secrets and private information. Do not rely on ignore rules to protect already-tracked files.
- Never commit API keys, passwords, master keys, invitation links or tokens, databases, logs, or database query results. Keep runtime configuration and data outside the repository; use placeholders in examples and tests.
- Do not expose private off-source paths or secret values in documentation or responses.
- Encrypted credentials have existed in Git history. Keep their master keys private, and do not assume removing files from tracking or adding ignore rules removes their history.
- Channels is deployed for a limited public preview. Family sign-in uses a username without a passkey; parent mode requires a PIN. Invitations restrict registration, not subsequent access. See `channels/README.md` before changing or describing this flow.

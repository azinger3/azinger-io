# Repository privacy

- Before publishing changes, check staged, unstaged, and untracked files for secrets and private information. Do not rely on ignore rules to protect already-tracked files.
- Never commit API keys, passwords, master keys, invitation links or tokens, databases, logs, or database query results. Keep runtime configuration and data outside the repository; use placeholders in examples and tests.
- Do not expose private off-source paths or secret values in documentation or responses.
- `home/config/credentials.yml.enc` is already tracked even though encrypted credentials are now ignored. Keep its master key private, and do not assume adding an ignore rule removes tracked files or their history.
- Channels passkey authentication and invitations are for localhost development only, not production.

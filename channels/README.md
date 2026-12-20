# Channels

## Local preview

Channels includes a watcher library, video platform channel imports, channel
visibility settings, an installable-app shell, and device-lock instructions.
Sample videos are illustrations and cannot be played. The parent controls a
shared whitelist; the watcher can view it but cannot change settings or access
the admin console.

One-time invitations, separate family libraries, and read-only developer
support are available. Families sign in with a username; parent controls
require a PIN. Automated background sync is **not implemented**.
Development routes reject non-loopback clients and non-local hostnames;
production is restricted to `https://azinger.io` behind the configured tunnel.
The iframe sandbox and device pinning are not guarantees of kid safety.

To run locally:

```sh
cd channels
bin/rails db:prepare
bin/rails db:seed
bin/rails server -b 127.0.0.1 -p 3003
```

Open <http://localhost:3003/channels>. If port 3003 is occupied, choose a
different port. The seed is idempotent and only creates sample data in
development.

### Guided family setup

For the local preview, use `localhost` or `127.0.0.1`; other devices cannot
reach the local preview.
In production, use `https://azinger.io/channels`. At `/channels`, follow the
installation steps for your device: on Android use Chrome's **Install app**
or **Add to Home screen** menu, on iPhone use Safari's **Share → Add to Home
Screen**, or on desktop use Chrome's install icon or **Cast, save, and share →
Install page as app** menu. Open the installed app and
choose **Join waitlist**. Submit a family name and contact email; the
developer reviews waitlist entries and sends invitation codes manually. The
waitlist is at `/channels/waitlist`; the previous `/channels/request` link
continues to work.

The waitlist rename includes a database migration that preserves existing
entries and invitations. Back up the database before deploying; rolling back to
the previous app version also requires rolling back this migration.

Enter the code under **Register with an invitation code** and choose a username.
Select the parent, set a four-digit PIN, then add child profiles and choose
channels in Settings. Existing families without a PIN are prompted to set one
when they select the parent.
Channel search and imports require the video platform API key.
Settings uses `/channels/preferences`; its video platform tools use
`/channels/tools`.

After signing in with the username, select a child or parent on **Who's
watching?**. Children can watch without a PIN; parent mode requires the PIN
and expires after 15 minutes. Five incorrect PIN attempts lock further attempts
for 15 minutes. PIN reset is not currently available, so keep the PIN safe.

**Anyone who knows a registered family username can access that family's
library**, and can set its initial PIN if one has not yet been set.
The invitation controls registration, not subsequent sign-in. A four-digit PIN
is not a substitute for secure family authentication. Do not rely on family
accounts or child profiles to protect private information during this preview.
Developer access remains password-protected and separate.

The old authentication flow and its configuration flag are no longer used.
The registration migration preserves existing family registration and PINs.
The following cleanup migration deletes obsolete authentication records and
cannot be reversed; back up the database before deploying it. Rolling back to
the old sign-in system requires restoring that backup.

The development seed also creates the `testparentuser` family and a
`testkiduser` profile, preserving the old preview household's channels. If that
parent is not already registered, run this once after seeding:

```sh
../channels_parent_invite.sh
```

Alternatively, run `./channels_parent_invite.sh` from the repository root.
For another port, set `CHANNELS_PORT` when running the task. It only works in
development and refuses to replace a registered parent account. Existing
parents can sign in with their username; their PINs are retained.

### Developer access

Set `RJVCA_USER` and `RJVCA_PASS` in the private keyvault file or as environment
variables. Supply your own values; no default developer credentials are
included. In production the developer password must contain at least 15
characters; use a unique, randomly generated password. Environment variables
take precedence. Open `/channels/developer/login`
to sign in separately from a family. The developer console lists waitlist entries and
provides a one-use code and link to send manually. Issuing another invitation
revokes the earlier unused invitation. Registered families cannot be
re-invited through this console.

If sign-in reports a configuration error, update the private credentials;
changes to environment variables require restarting the container. Changes to
the private keyvault file are read on the next attempt when no environment
variable overrides them. After five attempts, wait 15 minutes before retrying.

The console also provides an audited, read-only snapshot of a family's
profiles, channels, and recent videos. It does not impersonate a family or
modify its settings. Sign out of developer access before signing in as your
family. Developer sign-in is limited to five attempts per 15 minutes globally.

Codes expire after 10 minutes; links expire after 24 hours. Either can be used
once and should be kept private. The app allows five code attempts per 15-minute
window across the app; links remain usable during this limit. Generating
another invitation for an account revokes its previous unused code and link.

## Inspect the development database

Install the VS Code [SQLite extension](https://marketplace.visualstudio.com/items?itemName=alexcvzz.vscode-sqlite).
Run **SQLite: Open Database** from the Command Palette, select **Choose database
from file**, and choose your development database. Open [db/overview.sql](db/overview.sql),
run **SQLite: Use Database**, and choose the same file again. Select a statement
and run **SQLite: Run Selected Query**. The file lists tables and shows up to 100
rows from each, ordered by the first column descending. SQLite uses `LIMIT 100`
rather than `TOP 100`. The Solid Queue, Cache, and Cable queries apply to their
separate production databases; select the appropriate database before running
them.

Database rows and query results can contain private information. Keep them out
of source control and use the development database, not production, for testing.

## Video platform imports

Put `VIDEO_PLATFORM_API_KEY=your-key-here` in the private keyvault file, or
provide the environment variable.
The app reads the file on each request; an environment variable takes
precedence. The key stays server-side. Restrict it to YouTube Data API v3 in
Google Cloud and do not commit it. The file accepts a literal key, optionally
single- or double-quoted; it does not evaluate variables or shell commands.
The existing `YOUTUBE_API_KEY` name is also supported for compatibility; the
new name takes precedence when both are set in the same location.

Set `VIDEO_PLATFORM_API_BASE_URL` and `VIDEO_PLATFORM_PLAYER_BASE_URL` in the
private application configuration file, or provide them as environment
variables. Both must be HTTPS URLs without credentials, a query, or a fragment.
The player URL is the embed base, excluding the video ID, and is visible to the
browser; do not put secrets in it. The server sends the API key to the configured
API address, so only use trusted endpoints.

The current integration still uses YouTube's API format, player, thumbnails,
and Shorts behavior. Changing the base URL alone does not add support for a
different provider.

In Settings, enter a channel's `@handle` to check its latest 50 uploads. Videos
owned by other channels are skipped and counted in the import result.
The admin page includes a request collection with editable Braves examples for
channel details, playlist uploads, video details, and channel-scoped search.
Select a request and send it without entering data; the public example video
may eventually become unavailable. Recent requests can be inspected or replayed,
and imported channels can be manually resynced.
A successful `channels.list` response with `part=snippet,contentDetails`
can import its first channel. Other response types are inspection-only.
There is no automatic polling yet.

Short embeddable videos are checked through YouTube's public `/shorts/` endpoint;
if that check fails or YouTube blocks it, the import fails without changing the
library. Non-embeddable videos are hidden. The request history retains the
latest 200 responses in the private database; quota counts are tracked
separately by Pacific day. The displayed limits are local estimates based on
the default Google quotas and do not include requests made outside this app.
Failed or timed-out calls count conservatively against the local estimate.

## Brand assets

The flat rainbow lightning mark is available as a transparent SVG in
`public/channels/channels-assets/mark.svg`; `public/channels/icon.svg` adds a dark background.
`public/channels/channels-assets/ui-icons.svg` contains reusable home, channels, shorts,
play, settings, and lock symbols; `app/assets/images/panel-icons.svg` contains the
additional settings-card symbols, served through `/channels/assets/`. The PWA and Apple home-screen PNGs are
generated from `public/channels/icon.svg`. On macOS, regenerate them after editing it:

```sh
sips -s format png --resampleHeightWidth 512 512 public/channels/icon.svg --out public/channels/icon.png
sips -s format png --resampleHeightWidth 192 192 public/channels/icon.svg --out public/channels/icon-192.png
sips -s format png --resampleHeightWidth 180 180 public/channels/icon.svg --out public/channels/apple-touch-icon.png
swift -e 'import CoreGraphics; import ImageIO; import Foundation; import UniformTypeIdentifiers; let s = CGImageSourceCreateWithURL(URL(fileURLWithPath:"public/channels/apple-touch-icon.png") as CFURL, nil)!; let i = CGImageSourceCreateImageAtIndex(s, 0, nil)!; let c = CGContext(data:nil, width:180, height:180, bitsPerComponent:8, bytesPerRow:0, space:CGColorSpaceCreateDeviceRGB(), bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!; c.setFillColor(red:20/255, green:23/255, blue:32/255, alpha:1); c.fill(CGRect(x:0,y:0,width:180,height:180)); c.draw(i, in:CGRect(x:0,y:0,width:180,height:180)); let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath:"public/channels/apple-touch-icon-v2.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!; CGImageDestinationAddImage(d, c.makeImage()!, nil); guard CGImageDestinationFinalize(d) else { fatalError("PNG export failed") }'
```

The public welcome page uses `public/channels/share-preview.png` for link
previews. After editing its SVG, regenerate the PNG on macOS with
`sips -s format png public/channels/share-preview.svg --out public/channels/share-preview.png`.
Rebuild the production image to publish it. Messaging apps and CDNs may cache
previews; allow crawlers to access both `/channels` and the preview PNG.

Keep the mark inside the center 80% of the square for maskable app icons.
The iPhone icon is opaque and uses a versioned URL; change its filename and the
layout link when updating it so devices do not keep an older cached icon.
An existing Home Screen installation may need to be removed and added again.

Runtime data and deployment configuration are private and live outside this
checkout. Back up the private credentials separately.

With Docker Desktop running, use these scripts from the repository root:

```sh
./channels_prod_start.sh          # build, start, and wait for health on port 3002
./channels_prod_stop.sh           # stop without deleting data
./channels_log_tail.sh            # follow the production Rails log
./channels_log_tail.sh development
./channels_log_clear.sh           # truncate the production Rails log
./channels_preview_start.sh       # development server on port 3003
```

The container listens on port 80 and binds host port 3002 to localhost;
`CHANNELS_PORT` changes the host port. The startup health check only verifies
that Rails is running.

Production expects an HTTPS-terminating Cloudflare Tunnel that forwards the
original host and `X-Forwarded-Proto`, and **must not** be exposed directly.
Enable Cloudflare's Always Use HTTPS, and route `/channels` and its descendants
to the container before the landing app's catch-all rule:

```yaml
ingress:
  - hostname: example.io
    path: ^/pathtoapp(/.*)?$
    service: http://localhost:3002
  - hostname: example.io
    service: http://localhost:3000
  - service: http_status:404
```

Allow `/channels/manifest`, `/channels/service-worker.js`, and
`/channels/assets/` through Cloudflare security rules. The production database
is separate from development; existing local family data is
not automatically copied. Back up the production database and private Rails
credentials together. Rotating the Rails secret invalidates sessions and the
parent PIN/invitation digests.

Import progress requests use `/channels/imports/:id` with an
`Accept: application/json` header, rather than a `.json` path, because the
documented edge rule blocks paths containing `.json`.

For the soft launch, waitlist submissions are limited to 10 per client and
100 total per hour; family preview sign-in and registration requests are
limited to 30 per client and 300 total per 15 minutes. These shared limits can temporarily block legitimate
users during an attack. Configure Cloudflare rate limiting and protect developer
access at the edge as well. Test the HTTPS tunnel, registration, sign-in, and
PWA on the real domain before inviting families.

For development, install the gems and run `bin/rails db:prepare` from
`channels/` first if needed. Pass `-p <port>` to the preview script to use a
different port. The production container also logs to Docker output.
Channel imports run in the background and display their progress under Settings.
Production runs the Solid Queue worker within Puma; back up the queue database
alongside the primary database. The health check does not verify the worker.

Set `CHANNELS_DATA_ROOT` to use another root. `CHANNELS_DB_DIR`,
`CHANNELS_FILES_DIR`, `CHANNELS_LOG_DIR`, and `CHANNELS_SECRETS_DIR` override
individual directories for local Rails; Compose uses the configured data root.
The test database is disposable; do not point it at
production data. A fresh checkout needs its own private Rails credentials;
never commit keys, encrypted credentials, databases, logs, or deployment state.

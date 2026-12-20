# PeerWords

A daily five-letter word game. You get six tries; green means the right letter in the right spot, yellow means the right letter in the wrong spot, gray means the letter is not in the word.

Belly's reactions, clues and word story run as real jobs on the live PeerBelly Alpha network. Guess scoring is not on the network yet: the page scores guesses itself and the terminal also shows a simulated node check (marked `sim`).

The game is one static file, `index.html`, with no build step.

## Run it

Open `index.html` in a browser, or serve the folder:

```
npm run serve     # http://localhost:8080
```

## How a guess is scored

1. The player submits a word that is in the word list.
2. `dispatch(job)` picks three healthy nodes (fewest jobs first) and sends each the same job.
3. Each node returns a tile pattern such as `BGBYB` plus a short signature over `jobId|nodeId|pattern`.
4. The coordinator keeps the pattern that at least two nodes agree on. If the first three all differ, it asks a fourth node as a tiebreaker. If there is still no majority, it scores locally and logs the result as unsigned.
5. Any node whose pattern lost the vote gets a strike. Two strikes quarantines the node.
6. Every third job also sends a canary (a job with a known answer) to a spare node. A wrong canary answer is a strike.
7. Every call and every quorum result is written to the terminal in the network panel.

Hints ("Ask PeerBelly for a hint") go through the same quorum.

## Belly on the PeerBelly network

Three extras come from an AI model on a real PeerBelly node, through the PeerBelly Game API:

- **Clue** (`words.generate_clue`): a one-line clue under the letter hint, in italics, saved with the daily game. The coordinator rejects any clue that contains the word.
- **Reactions** (`words.react_guess`): a short line from Belly in a speech bubble over the board, under the row just played, after each guess that doesn't end the round. It fades after a few seconds, or tap it to close it sooner. Only the guess and its tile pattern are sent, never the answer. A reaction that arrives after the next guess is dropped.
- **Word story** (`words.word_story`): once the round ends, what the word means and a fun fact, in the same bubble over the board until you tap it to close it. Saved with the daily game, and stays closed once closed.

None of them affect scoring, and the game never waits on them. Each one works like this:

1. The page gets a one-time token from Cloudflare Turnstile (invisible unless Cloudflare asks the player to tick a box), then `POST /v1/games/sessions` with `{gameId: 'peerwords', humanToken}` gets an anonymous session. The games API checks the token with Cloudflare, only allows this from `https://games.peerbelly.com`, and limits sessions and jobs per IP. Scripts without a real browser and player can't get a session.
2. `POST /v1/inference` submits the job with an `Idempotency-Key`.
3. `GET /v1/jobs/{jobId}` is polled until the job finishes.

If the network is busy or slow, the coordinator sends a simple fallback line instead. If the API cannot be reached at all, the extras are left out and the game plays exactly as before. A full game uses at most 7 requests.

The base URL is `https://gapi.peerbelly.com` (the games API on its own server, not the coordinator). Set `window.PEERBELLY_API` before the game script to use another server, or to `''` to turn the extras off. A page opened from `file://` skips them unless `window.PEERBELLY_API` is set. `TURNSTILE_SITEKEY` in `index.html` is the Turnstile widget's public site key (the games.peerbelly.com widget) (`window.PEERBELLY_TURNSTILE_SITEKEY` overrides it); with no site key the extras are off.

This follows the node enforcement idea in the PeerBelly blueprint: quorum agreement, canary jobs, strikes, and quarantine.

## API terminal

The PeerBelly Terminal panel shows a terminal in place of the node list. It logs every call as it happens: the real Belly Game API calls to `gapi.peerbelly.com` (method, path, status, timing, and the request and response JSON), and the simulated quorum jobs from the in-page nodes, marked `sim`. Job and request IDs are shown. Tokens, keys, the session ID and the answer word are shown as `[hidden]`. "Reset Terminal" also resets the simulated nodes and clears the terminal.

## What is simulated

The network panel folds away by tapping its title or its Hide button, so the board has the screen; folded, the logo and board line up in one centered column. It starts folded on every screen size, with the game centered, and the page remembers your choice once you open it.

The six scoring nodes run inside the page; only Belly's clue, reactions and word story contact a PeerBelly server.

The single place to replace with the real network is `dispatch()` in `index.html`. It needs to return `{ value, agree, total, degraded }` for a job `{ type: 'score' | 'hint', ... }`. The page does not yet define a wire format for the real network. The signatures are placeholders (FNV hash), not real cryptographic signatures.

## Deploy (PB Gaming server)

Files live in `/var/www/games/words`, served by Caddy under `/words/`, the same way as Belly Cart (`/racing/`). First time, as the admin user on the server:

```bash
git clone https://github.com/inrworx/PeerWords.git ~/peerwords
~/peerwords/deploy/deploy-words.sh
```

If `/words` is not in `/etc/caddy/Caddyfile` yet, add the block from `deploy/Caddyfile.words` inside the `games.peerbelly.com { ... }` site, then:

```bash
sudo caddy validate --config /etc/caddy/Caddyfile && sudo systemctl reload caddy
```

From the same Windows box that ships the website:

```powershell
cd C:\Users\krist\dev\PeerWords   # or wherever the clone lives
git pull origin main
powershell -ExecutionPolicy Bypass -File .\ship-alpha.ps1
```

That scp's `index.html`, `favicon.ico`, and `assets/` to `root@64.177.47.132:/var/www/games/words/`.

On the games VM itself: `~/peerwords/deploy/deploy-words.sh`.

GitHub Actions runs **Web build** on pull requests and on `main` (`npm run test:core`). A push to `main` also rsyncs the page to `/var/www/games/words` on `games.peerbelly.com` (`64.177.47.132`) when these repository secrets are set:

| Secret | |
|---|---|
| `GAMING_USER` | SSH user that can write `/var/www/games/words` |
| `GAMING_SSH_KEY` | Private key for that user |

Port 22 on that host has to accept GitHub Actions, and the matching public key has to be in that user's `authorized_keys`. Until then, publish from the box with `~/peerwords/deploy/deploy-words.sh`.

## Word lists

The answer list (643 words) and the extra accepted guesses (about 1,700 words in total) are written into `index.html`. Some real words will be rejected, and plurals are mostly missing. The daily word comes from a fixed shuffle of the answer list indexed by the day number since 2026-01-01.

## Tests

```
npm install
npm test
```

- `tests/core.test.js` runs the scoring, quorum voting, tamper, and word list logic with no browser. It covers repeated-letter cases such as `speed` against `erase`.
- `tests/e2e.test.js` plays the game in headless Chromium with Playwright: typing and rejecting words, tile colors, the hint, the AI clue, reactions and word story against a mocked Game API (including rate-limited and unreachable), winning, reload restore, stats, tamper detection and quarantine, the on-screen keyboard, the folding network panel, horizontal overflow at phone width, and that the board and keyboard fit on phone screens without scrolling.

## Files

- `index.html` the whole game (styles, script, and the logo embedded as a data URI)
- `assets/` the PeerWords logo with a transparent background
- `tests/` the two test files above
- `deploy/` the publish script and Caddy block for the PB Gaming server

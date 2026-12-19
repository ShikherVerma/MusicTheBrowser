# Bundled ad-block resources (Music Browser)

`adblock-resources.json` is Brave's own scriptlet and resource set, copied unmodified from
`dist/resources.json` of https://github.com/brave/adblock-resources at commit
`70528df4d81c381d5b8073eabe52f3a9ef64489c` (2026-12-18).
SHA-256: `c5ebf186df2490f85f13028ecd65de63277d53439be83870372a06ed004f6bb5`.

License: MPL-2.0 (same as brave-core, see the repository `LICENSE`). A few resources note their
upstream origin inside their own content: `brave-video-bg-play.js` and
`brave-video-bg-play-update.js` are based on mozilla/video-bg-play (MIT);
`brave-disable-pageview-api.js` is based on disable-page-visibility (BSD).

Why it is bundled: Brave delivers these resources through its component updater, which needs
Brave's services key, so this fork never receives them. `AdBlockGroupsManager` falls back to this
file whenever no downloaded resources component exists, so filter rules that call Brave's
scriptlets (`+js(brave-...)`, cookie-notice rejectors) work. A downloaded component always takes
precedence (this file reports version `0`).

It does NOT contain uBlock Origin's scriptlets (`set-constant`, `json-prune`, `trusted-*`, ...):
those are GPL-3.0 and Brave adds them only when it builds the component.

Piracy-name check: no name from `ios/tools/filter_top_domains.py` `EXCLUDED_DOMAIN_FRAGMENTS`
appears in the raw JSON, and no site name in the decoded scripts contains one (the only substring
matches are JS identifiers such as `movie_player` and `expirationTime`).

To update: download `dist/resources.json` from a newer adblock-resources commit, rerun that check
on the raw JSON and on every base64-decoded `content`, and update the commit and SHA-256 above.

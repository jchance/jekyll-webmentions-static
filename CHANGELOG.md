# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-11-28

### Fixed

- Mentions now actually load. The fetcher read `items`, but `mentions.jf2` returns `children`. (`items` still works as a fallback.)
- The `{% webmentions %}` tag and the README examples filtered on `type`, which is always `entry` in jf2. They now use `wm-property`.
- Mentions now match pages when the site URL and the mention target differ in scheme, `www.`, trailing slash or `baseurl`, and are injected into all collection documents and pages with output, not just posts.
- `domain` sent to the API is now the host only (no path or scheme).
- Blank author names and photos are treated as missing: no empty `<img src="">`, and the name falls back to the author's host.
- The tag no longer renders an empty `<section>` when there is nothing to show.
- A failed fetch (any network, HTTP or parse error) never aborts the build and falls back to the existing cache, even a stale one.

### Security

- Only `http` and `https` URLs are rendered into `href` and `src`. Other schemes such as `javascript:` are dropped.
- Outbound links have `rel="nofollow ugc noopener"`.
- The API token is sent as an `Authorization: Bearer` header instead of in the URL, and is never logged.

### Changed

- Results are fetched 100 at a time and paged until done (safety cap of 100 pages) instead of a single `per-page=500` request.
- Requests use open and read timeouts of 10 seconds.
- The cache file now records its domain and is ignored if `url` changes. Caches from 0.1.x are refetched once.
- `mention-of` entries render as a short list of links (first 20) instead of being dropped.
- A warning is logged (once) when the token comes from `_config.yml` instead of `WEBMENTION_TOKEN`.
- Requires Ruby 3.0 or newer.

### Added

- Test suite runs in CI on Ruby 3.1, 3.2 and 3.3 (`bundle exec rake`).

## [0.1.1] - 2026-08-21

### Changed

- Icons in the tag output are now inline SVG.
- README documents a scheduled rebuild to keep mentions fresh.

## [0.1.0] - 2026-08-21

### Added

- Initial release.
- `Jekyll::WebmentionsGenerator` fetches all mentions for a domain from Webmention.io at build time and injects them into `site.data["webmentions"]`.
- Per-post injection: matching posts get `page.webmentions` populated automatically.
- File-based JSON cache (`_webmentions_cache.json`) with configurable TTL (default 1 hour).
- `{% webmentions %}` Liquid tag renders likes, reposts, bookmarks, and replies as static HTML.
- Token resolution: `WEBMENTION_TOKEN` environment variable takes precedence over `_config.yml`.
- Graceful error handling — network failures warn and return empty data rather than crashing the build.

[0.2.0]: https://github.com/jchance/jekyll-webmentions-static/releases/tag/v0.2.0
[0.1.1]: https://github.com/jchance/jekyll-webmentions-static/releases/tag/v0.1.1
[0.1.0]: https://github.com/jchance/jekyll-webmentions-static/releases/tag/v0.1.0

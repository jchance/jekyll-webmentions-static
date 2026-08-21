# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2025-01-01

### Added

- Initial release.
- `Jekyll::WebmentionsStatic::Generator` fetches all mentions for a domain from Webmention.io at build time and injects them into `site.data["webmentions"]`.
- Per-post injection: matching posts get `page.webmentions` populated automatically.
- File-based JSON cache (`_webmentions_cache.json`) with configurable TTL (default 1 hour).
- `{% webmentions %}` Liquid tag renders likes, reposts, bookmarks, and replies as static HTML.
- Token resolution: `WEBMENTION_TOKEN` environment variable takes precedence over `_config.yml`.
- Graceful error handling — network failures warn and return empty data rather than crashing the build.

[0.1.0]: https://github.com/jchance/jekyll-webmentions-static/releases/tag/v0.1.0

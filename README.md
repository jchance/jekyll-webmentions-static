# jekyll-webmentions-static

[![Gem Version](https://badge.fury.io/rb/jekyll-webmentions-static.svg)](https://rubygems.org/gems/jekyll-webmentions-static)
[![Tests](https://github.com/jchance/jekyll-webmentions-static/actions/workflows/test.yml/badge.svg)](https://github.com/jchance/jekyll-webmentions-static/actions)

Fetch and render [Webmention.io](https://webmention.io) mentions as static HTML at Jekyll build time. No JavaScript, no runtime API calls — pure static output.

---

## How it works

During `jekyll build`, the plugin:

1. Fetches all webmentions for your domain from the Webmention.io API, 100 at a time, paging until it has them all.
2. Groups them by target URL and stores them in `site.data["webmentions"]`.
3. Matches each mention to a page (ignoring `http` vs `https`, `www.`, trailing slashes and `baseurl`) and sets `page.webmentions` on every post, collection document and page that has output.
4. Caches the API response locally so repeated builds don't hammer the API.

If Webmention.io is down or slow, the build carries on. The plugin falls back to the last cache file, even a stale one, and logs that it did.

---

## Installation

Add to your site's `Gemfile`:

```ruby
gem "jekyll-webmentions-static"
```

And to `_config.yml`:

```yaml
plugins:
  - jekyll-webmentions-static
```

Then run:

```sh
bundle install
```

---

## Configuration

Add to `_config.yml`:

```yaml
webmentions:
  token: YOUR_TOKEN        # or use WEBMENTION_TOKEN env var (preferred for CI/CD)
  cache: true              # default: true — cache API responses locally
  cache_ttl: 3600          # default: 3600 — seconds before the cache is considered stale
```

### Getting a token

1. Go to [webmention.io](https://webmention.io) and sign in with your domain (using GitHub, email `rel=me`, or another IndieAuth provider).
2. Once authenticated, your API token is shown in your [settings](https://webmention.io/settings).
3. Add the token to your `_config.yml` **or** (strongly preferred) set it as an environment variable:

```sh
export WEBMENTION_TOKEN=your-token-here
```

The environment variable always takes precedence over the config file value. This keeps secrets out of version control. If the token comes from `_config.yml`, the plugin logs a warning (once per build).

The token is sent in an `Authorization: Bearer` header and is never written to the build log or the cache file.

### Add the `rel="webmention"` link to your `<head>`

Webmention.io needs to know your site is using it. Add these two tags to your HTML `<head>`:

```html
<link rel="webmention" href="https://webmention.io/yourdomain.com/webmention" />
<link rel="pingback" href="https://webmention.io/xmlrpc" />
```

---

## Usage in templates

### Option 1 — Liquid tag (built-in template)

Place `{% webmentions %}` anywhere in a post or page layout to render a minimal, accessible webmentions section:

```liquid
{% webmentions %}
```

This renders likes, reposts, and bookmarks as counts, replies as individual cards with author name, avatar, and content, and plain `mention-of` links as a short list of the pages that mention yours (the first 20, then "and N more"). If a page has nothing to show, the tag renders nothing at all.

Every link and image URL must be `http` or `https`. Anything else (`javascript:`, `data:` and so on) is dropped, and the author's name is shown as plain text. Outbound links get `rel="nofollow ugc noopener"`.

### Option 2 — Manual template with `page.webmentions`

For full control over markup, iterate over `page.webmentions` directly:

```liquid
{% if page.webmentions %}
  <section class="webmentions">
    {% assign likes   = page.webmentions | where: "wm-property", "like-of" %}
    {% assign replies = page.webmentions | where: "wm-property", "in-reply-to" %}

    {% if likes.size > 0 %}
      <p>{{ likes.size }} like{% if likes.size != 1 %}s{% endif %}</p>
    {% endif %}

    {% for mention in replies %}
      <article>
        <strong>{{ mention.author.name }}</strong>
        {% if mention.content.text %}
          <p>{{ mention.content.text }}</p>
        {% endif %}
        <a href="{{ mention.url }}">{{ mention.published | date: "%B %-d, %Y" }}</a>
      </article>
    {% endfor %}
  </section>
{% endif %}
```

### Accessing all webmentions in any template

The full hash is available at `site.data.webmentions`:

```liquid
{% assign mentions = site.data.webmentions[page.url | prepend: site.url] %}
```

The keys are the target URLs exactly as Webmention.io reports them, so this lookup only works when they match your page URL character for character. `page.webmentions` is more forgiving, because the plugin normalizes both sides before matching.

---

## Caching

The plugin writes fetched data to `_webmentions_cache.json` in your site source directory, along with the domain it was fetched for. Subsequent builds within the TTL window (default: 1 hour) read from this file instead of calling the API. If you change `url` in `_config.yml`, the old cache is ignored.

If a fetch fails (network error, timeout, HTTP error or a bad response), the plugin uses the cache even when it's older than the TTL. Requests time out after 10 seconds. Cache files written by 0.1.x are in an older format and are refetched once.

**Add the cache file to your `.gitignore`:**

```
_webmentions_cache.json
```

To force a fresh fetch, delete the cache file or set `cache: false` in your config.

---

## GitHub Actions setup

Store your token as a [repository secret](https://docs.github.com/en/actions/security-guides/encrypted-secrets) named `WEBMENTION_TOKEN`, then expose it in your workflow:

```yaml
- name: Build Jekyll site
  run: bundle exec jekyll build
  env:
    WEBMENTION_TOKEN: ${{ secrets.WEBMENTION_TOKEN }}
```

Because the cache file is in `.gitignore`, each CI build fetches fresh data. To cache across CI runs, add `_webmentions_cache.json` to your Actions cache key. Without CI caching you'll make one API call per build, which is fine for most sites.

### Keeping mentions fresh with a scheduled rebuild

Webmentions only update when your site is rebuilt. If your site doesn't publish frequently, add a `schedule` trigger to your GitHub Pages workflow so mentions stay current automatically:

```yaml
on:
  push:
    branches: [main]
  schedule:
    - cron: '0 */6 * * *'   # rebuild every 6 hours
```

Adjust the cron interval to taste — daily (`0 0 * * *`) is reasonable for most sites. Each scheduled run fetches any new mentions from Webmention.io and publishes the updated site.

---

## Webmention types

Webmention.io gives every entry `type: "entry"`. The kind of mention is in `wm-property`:

| `wm-property`   | Meaning                          |
|-----------------|----------------------------------|
| `like-of`       | Someone liked your post          |
| `repost-of`     | Someone reposted / boosted it    |
| `in-reply-to`   | A reply with content             |
| `bookmark-of`   | Someone bookmarked it            |
| `mention-of`    | A generic link mention           |
| `rsvp`          | An RSVP (available in `page.webmentions`, not rendered by the tag) |

---

## Styling

The `{% webmentions %}` tag outputs unstyled semantic HTML. All elements use BEM class names:

```css
/* Outer section */
.webmentions { }

/* Reaction count pills */
.webmentions__counts { }
.webmentions__likes { }
.webmentions__reposts { }
.webmentions__bookmarks { }

/* Plain "mentioned on" link list */
.webmentions__mentions { }
.webmentions__mentions-heading { }
.webmentions__mentions-list { }
.webmentions__mentions-more { }

/* Replies section */
.webmentions__replies { }
.webmentions__replies-heading { }

/* Individual reply card */
.webmention__reply { }
.webmention__author { }
.webmention__avatar { }        /* circular avatar img */
.webmention__author-name { }   /* name, linked when the URL is safe */
.webmention__date { }
.webmention__content { }
```

The count pills include a `title` attribute (e.g. `title="2 likes"`) for native browser tooltip text on hover.

---

## Requirements

- Ruby >= 3.0
- Jekyll >= 4.0
- No additional gems required — uses Ruby's built-in `net/http`

---

## License

[MIT](LICENSE.txt) © 2025 Jason Chance

require "jekyll"
require_relative "../jekyll-webmentions-static/fetcher"

module Jekyll
  class WebmentionsGenerator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      token = resolve_token(site)

      if token.nil? || token.strip.empty?
        Jekyll.logger.info "Webmentions:", "No token configured — skipping"
        return
      end

      domain = extract_domain(site.config["url"])

      if domain.nil? || domain.empty?
        Jekyll.logger.warn "Webmentions:", "site.url not set — skipping"
        return
      end

      cfg       = site.config.fetch("webmentions", {})
      cache     = cfg.fetch("cache", true)
      cache_ttl = cfg.fetch("cache_ttl", Jekyll::WebmentionsStatic::Fetcher::DEFAULT_TTL)

      fetcher = Jekyll::WebmentionsStatic::Fetcher.new(
        token:       token,
        domain:      domain,
        site_source: site.source,
        cache:       cache,
        cache_ttl:   cache_ttl
      )

      grouped = fetcher.fetch_and_group

      site.data["webmentions"] = grouped

      inject_into_posts(site, grouped)

      total = grouped.values.sum(&:length)
      Jekyll.logger.info "Webmentions:", "Loaded #{total} mention(s) across #{grouped.keys.length} URL(s)"
    end

    private

    def resolve_token(site)
      env_token = ENV["WEBMENTION_TOKEN"]
      return env_token unless env_token.nil? || env_token.strip.empty?

      site.config.dig("webmentions", "token")
    end

    def extract_domain(url)
      return nil if url.nil? || url.strip.empty?

      url.strip
         .sub(%r{\Ahttps?://}, "")
         .sub(%r{/+\z}, "")
    end

    def inject_into_posts(site, grouped)
      base_url = site.config["url"].to_s.sub(%r{/+\z}, "")

      site.posts.docs.each do |post|
        full_url = base_url + post.url
        mentions = grouped[full_url]
        post.data["webmentions"] = mentions if mentions
      end
    end
  end
end

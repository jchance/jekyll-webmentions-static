require "jekyll"
require_relative "../jekyll-webmentions-static/fetcher"
require_relative "../jekyll-webmentions-static/url_helpers"

module Jekyll
  module WebmentionsStatic
    @config_token_warned = false

    class << self
      def warn_config_token_once
        return if @config_token_warned

        @config_token_warned = true
        Jekyll.logger.warn "Webmentions:", "Using the token from _config.yml. Set the WEBMENTION_TOKEN " \
                                           "environment variable instead so the token stays out of version control."
      end

      def reset_token_warning!
        @config_token_warned = false
      end
    end
  end

  class WebmentionsGenerator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      token, from_env = resolve_token(site)

      if token.nil? || token.empty?
        Jekyll.logger.info "Webmentions:", "No token configured — skipping"
        return
      end

      Jekyll::WebmentionsStatic.warn_config_token_once unless from_env

      domain = Jekyll::WebmentionsStatic::UrlHelpers.host_of(site.config["url"])

      if domain.nil?
        Jekyll.logger.warn "Webmentions:", "site.url not set — skipping"
        return
      end

      cfg       = site.config["webmentions"]
      cfg       = {} unless cfg.is_a?(Hash)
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

      inject_mentions(site, grouped)

      total = grouped.values.sum(&:length)
      Jekyll.logger.info "Webmentions:", "Loaded #{total} mention(s) across #{grouped.keys.length} URL(s)"
    end

    private

    # Returns [token, from_env].
    def resolve_token(site)
      env_token = ENV["WEBMENTION_TOKEN"].to_s.strip
      return [env_token, true] unless env_token.empty?

      cfg = site.config["webmentions"]
      cfg_token = cfg.is_a?(Hash) ? cfg["token"].to_s.strip : ""
      [cfg_token, false]
    end

    # Adds page.webmentions to every document (posts and other collections)
    # and page that has output and whose URL matches a mention target.
    def inject_mentions(site, grouped)
      helpers = Jekyll::WebmentionsStatic::UrlHelpers
      index   = Hash.new { |h, k| h[k] = [] }
      grouped.each { |target, mentions| index[helpers.normalize(target)].concat(mentions) }

      site_url = site.config["url"].to_s.sub(%r{/+\z}, "")
      baseurl  = site.config["baseurl"].to_s.strip.gsub(%r{\A/+|/+\z}, "")
      baseurl  = baseurl.empty? ? "" : "/#{baseurl}"

      targets = Array(site.documents).select { |d| document_written?(d) } + Array(site.pages)
      targets.each do |item|
        path = item.url.to_s
        next if path.empty?

        # Jekyll's url omits baseurl, but accept either form.
        keys = ["#{site_url}#{baseurl}#{path}", "#{site_url}#{path}"].map { |u| helpers.normalize(u) }.uniq
        mentions = keys.flat_map { |k| index.key?(k) ? index[k] : [] }
        item.data["webmentions"] = mentions unless mentions.empty?
      end
    end

    def document_written?(doc)
      doc.respond_to?(:write?) ? doc.write? : true
    end
  end
end

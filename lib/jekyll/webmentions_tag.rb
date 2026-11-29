require "jekyll"
require "cgi"
require_relative "../jekyll-webmentions-static/url_helpers"

module Jekyll
  class WebmentionsTag < Liquid::Tag

    ICON_HEART = '<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>'.freeze
    ICON_REPOST = '<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 7h10v3l4-4-4-4v3H5v6h2V7zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2v4z"/></svg>'.freeze
    ICON_BOOKMARK = '<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M17 3H7c-1.1 0-2 .9-2 2v16l7-3 7 3V5c0-1.1-.9-2-2-2z"/></svg>'.freeze

    MAX_LISTED_MENTIONS = 20
    REL = "nofollow ugc noopener".freeze

    def render(context)
      page     = context["page"]
      mentions = page && page["webmentions"]

      return "" unless mentions.respond_to?(:select) && !mentions.empty?

      mentions  = mentions.select { |m| m.respond_to?(:key?) }
      likes     = of_kind(mentions, "like-of")
      reposts   = of_kind(mentions, "repost-of")
      replies   = of_kind(mentions, "in-reply-to")
      bookmarks = of_kind(mentions, "bookmark-of")
      links     = of_kind(mentions, "mention-of")

      return "" if [likes, reposts, replies, bookmarks, links].all?(&:empty?)

      html = []
      html << '<section class="webmentions" aria-label="Webmentions">'

      if likes.any? || reposts.any? || bookmarks.any?
        html << '  <div class="webmentions__counts">'
        html << "    <span class=\"webmentions__likes\" title=\"#{likes.length} #{likes.length == 1 ? "like" : "likes"}\">#{ICON_HEART} #{likes.length}</span>" if likes.any?
        html << "    <span class=\"webmentions__reposts\" title=\"#{reposts.length} #{reposts.length == 1 ? "repost" : "reposts"}\">#{ICON_REPOST} #{reposts.length}</span>" if reposts.any?
        html << "    <span class=\"webmentions__bookmarks\" title=\"#{bookmarks.length} #{bookmarks.length == 1 ? "bookmark" : "bookmarks"}\">#{ICON_BOOKMARK} #{bookmarks.length}</span>" if bookmarks.any?
        html << "  </div>"
      end

      if links.any?
        html << '  <div class="webmentions__mentions">'
        html << '    <h3 class="webmentions__mentions-heading">Mentioned on</h3>'
        html << "    <ul class=\"webmentions__mentions-list\">"
        links.first(MAX_LISTED_MENTIONS).each do |m|
          html << "      <li>#{link_to(m["url"], link_label(m))}</li>"
        end
        html << "    </ul>"
        extra = links.length - MAX_LISTED_MENTIONS
        html << "    <p class=\"webmentions__mentions-more\">and #{extra} more</p>" if extra.positive?
        html << "  </div>"
      end

      if replies.any?
        html << '  <div class="webmentions__replies">'
        html << "    <h3 class=\"webmentions__replies-heading\">Replies</h3>"
        replies.each { |reply| html << render_reply(reply) }
        html << "  </div>"
      end

      html << "</section>"
      html.join("\n")
    end

    private

    # The kind of mention. webmention.io's jf2 output gives every entry
    # type "entry" and puts the kind in "wm-property"; older data carried it
    # in "type".
    def mention_kind(mention)
      prop = mention["wm-property"].to_s
      return prop unless prop.empty?

      type = mention["type"].to_s
      type == "entry" ? "" : type
    end

    def of_kind(mentions, kind)
      mentions.select { |m| mention_kind(m) == kind }
    end

    def h(value)
      CGI.escapeHTML(value.to_s)
    end

    def safe_url(value)
      Jekyll::WebmentionsStatic::UrlHelpers.safe_http_url(value)
    end

    def host_of(value)
      Jekyll::WebmentionsStatic::UrlHelpers.host_of(safe_url(value))
    end

    def link_to(url, label, css = nil)
      href = safe_url(url)
      return h(label) unless href

      klass = css ? " class=\"#{css}\"" : ""
      "<a href=\"#{h(href)}\"#{klass} rel=\"#{REL}\" target=\"_blank\">#{h(label)}</a>"
    end

    def blank_str?(value)
      value.to_s.strip.empty?
    end

    def author_of(mention)
      mention["author"].is_a?(Hash) ? mention["author"] : {}
    end

    # Author name, or failing that the host of their site, or of the
    # mentioning page.
    def author_name(mention)
      author = author_of(mention)
      return author["name"].to_s.strip unless blank_str?(author["name"])

      host_of(author["url"]) || host_of(mention["url"]) || "Anonymous"
    end

    def link_label(mention)
      return mention["name"].to_s.strip unless blank_str?(mention["name"])

      host_of(mention["url"]) || author_name(mention)
    end

    def render_reply(reply)
      author  = author_of(reply)
      name    = author_name(reply)
      photo   = safe_url(author["photo"])
      href    = reply["url"] if safe_url(reply["url"])
      href  ||= author["url"]
      content = reply["content"].is_a?(Hash) ? reply["content"]["text"].to_s : ""
      content = "#{content[0, 300]}…" if content.length > 300
      date    = format_date(reply["published"])

      html = []
      html << '    <article class="webmention__reply">'
      html << '      <header class="webmention__author">'
      html << "        <img src=\"#{h(photo)}\" alt=\"#{h(name)}\" class=\"webmention__avatar\" width=\"40\" height=\"40\" loading=\"lazy\">" if photo
      if safe_url(href)
        html << "        #{link_to(href, name, "webmention__author-name")}"
      else
        html << "        <span class=\"webmention__author-name\">#{h(name)}</span>"
      end
      html << "        <time class=\"webmention__date\" datetime=\"#{h(reply["published"])}\">#{h(date)}</time>" if date
      html << "      </header>"
      html << "      <p class=\"webmention__content\">#{h(content)}</p>" unless content.strip.empty?
      html << "    </article>"
      html.join("\n")
    end

    def format_date(iso_str)
      return nil if iso_str.nil? || iso_str.to_s.strip.empty?

      Time.parse(iso_str.to_s).strftime("%B %-d, %Y")
    rescue ArgumentError
      nil
    end
  end
end

Liquid::Template.register_tag("webmentions", Jekyll::WebmentionsTag)

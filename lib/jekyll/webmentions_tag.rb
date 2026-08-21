require "jekyll"

module Jekyll
  class WebmentionsTag < Liquid::Tag

    ICON_HEART = '<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>'.freeze
    ICON_REPOST = '<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 7h10v3l4-4-4-4v3H5v6h2V7zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2v4z"/></svg>'.freeze
    ICON_BOOKMARK = '<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M17 3H7c-1.1 0-2 .9-2 2v16l7-3 7 3V5c0-1.1-.9-2-2-2z"/></svg>'.freeze

    def render(context)
      page      = context["page"]
      mentions  = page["webmentions"]

      return "" if mentions.nil? || mentions.empty?

      likes    = mentions.select { |m| m["type"] == "like-of" }
      reposts  = mentions.select { |m| m["type"] == "repost-of" }
      replies  = mentions.select { |m| m["type"] == "in-reply-to" }
      bookmarks = mentions.select { |m| m["type"] == "bookmark-of" }

      html = []
      html << '<section class="webmentions" aria-label="Webmentions">'

      if likes.any? || reposts.any? || bookmarks.any?
        html << '  <div class="webmentions__counts">'
        html << "    <span class=\"webmentions__likes\" title=\"#{likes.length} #{likes.length == 1 ? "like" : "likes"}\">#{ICON_HEART} #{likes.length}</span>" if likes.any?
        html << "    <span class=\"webmentions__reposts\" title=\"#{reposts.length} #{reposts.length == 1 ? "repost" : "reposts"}\">#{ICON_REPOST} #{reposts.length}</span>" if reposts.any?
        html << "    <span class=\"webmentions__bookmarks\" title=\"#{bookmarks.length} #{bookmarks.length == 1 ? "bookmark" : "bookmarks"}\">#{ICON_BOOKMARK} #{bookmarks.length}</span>" if bookmarks.any?
        html << "  </div>"
      end

      if replies.any?
        html << '  <div class="webmentions__replies">'
        html << "    <h3 class=\"webmentions__replies-heading\">Replies</h3>"
        replies.each do |reply|
          author  = reply["author"] || {}
          name    = CGI.escapeHTML(author["name"].to_s.then { |n| n.empty? ? "Anonymous" : n })
          photo   = author["photo"]
          url     = CGI.escapeHTML(reply["url"].to_s)
          text    = reply.dig("content", "text").to_s
          content = CGI.escapeHTML(text.length > 300 ? "#{text[0, 300]}…" : text)
          date    = format_date(reply["published"])

          html << '    <article class="webmention__reply">'
          html << '      <header class="webmention__author">'
          if photo
            html << "        <img src=\"#{CGI.escapeHTML(photo)}\" alt=\"#{name}\" class=\"webmention__avatar\" width=\"40\" height=\"40\" loading=\"lazy\">"
          end
          if url.empty?
            html << "        <span class=\"webmention__author-name\">#{name}</span>"
          else
            html << "        <a href=\"#{url}\" class=\"webmention__author-name\" rel=\"nofollow noopener noreferrer\" target=\"_blank\">#{name}</a>"
          end
          html << "        <time class=\"webmention__date\" datetime=\"#{CGI.escapeHTML(reply["published"].to_s)}\">#{date}</time>" if date
          html << "      </header>"
          html << "      <p class=\"webmention__content\">#{content}</p>" unless content.empty?
          html << "    </article>"
        end
        html << "  </div>"
      end

      html << "</section>"
      html.join("\n")
    end

    private

    def format_date(iso_str)
      return nil if iso_str.nil? || iso_str.strip.empty?

      Time.parse(iso_str).strftime("%B %-d, %Y")
    rescue ArgumentError
      nil
    end
  end
end

Liquid::Template.register_tag("webmentions", Jekyll::WebmentionsTag)

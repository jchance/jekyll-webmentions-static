require_relative "test_helper"

class WebmentionsTagTest < Minitest::Test
  def render(mentions)
    Liquid::Template.parse("{% webmentions %}").render("page" => { "webmentions" => mentions })
  end

  def entry(property, extra = {})
    {
      "type" => "entry", "wm-property" => property, "wm-id" => rand(1_000_000),
      "wm-target" => "https://example.com/post/",
      "url" => "https://friend.example/note/1",
      "author" => { "type" => "card", "name" => "Alice", "photo" => "https://friend.example/a.jpg",
                    "url" => "https://friend.example/" },
      "published" => "2026-11-25T23:09:43+00:00"
    }.merge(extra)
  end

  def reply(extra = {})
    entry("in-reply-to", { "content" => { "text" => "Nice post" } }.merge(extra))
  end

  # 2. wm-property ----------------------------------------------------------
  def test_counts_likes_reposts_and_bookmarks_by_wm_property
    html = render([entry("like-of"), entry("like-of"), entry("repost-of"), entry("bookmark-of")])
    assert_includes html, 'title="2 likes"'
    assert_includes html, 'title="1 repost"'
    assert_includes html, 'title="1 bookmark"'
  end

  def test_renders_replies_from_wm_property_when_type_is_entry
    html = render([reply])
    assert_includes html, "webmention__reply"
    assert_includes html, "Nice post"
    assert_includes html, "Alice"
  end

  def test_falls_back_to_type_when_there_is_no_wm_property
    legacy = { "type" => "like-of", "wm-target" => "https://example.com/post/" }
    assert_includes render([legacy]), 'title="1 like"'
  end

  def test_mention_of_entries_are_listed_not_dropped
    html = render(load_fixture("mentions_jf2.json")["children"].select { |c| c["wm-property"] == "mention-of" })
    assert_includes html, "webmentions__mentions"
    assert_equal 3, html.scan("<li").length
  end

  def test_mention_list_links_use_the_mentioning_page
    html = render([entry("mention-of", "url" => "https://blog.example/a-post")])
    assert_includes html, 'href="https://blog.example/a-post"'
  end

  def test_mention_list_is_capped
    many = Array.new(25) { |i| entry("mention-of", "url" => "https://blog.example/#{i}") }
    html = render(many)
    assert_equal 20, html.scan("<li").length
    assert_includes html, "5 more"
  end

  def test_real_fixture_renders_replies_and_mentions
    html = render(load_fixture("mentions_jf2.json")["children"])
    assert_includes html, "webmention__reply"
    assert_includes html, "webmentions__mentions"
  end

  def test_no_section_when_nothing_to_show
    assert_equal "", render(nil)
    assert_equal "", render([])
    assert_equal "", render([entry("rsvp")])
    assert_equal "", render([entry("something-new")])
  end

  # 3. security -------------------------------------------------------------
  def test_javascript_reply_url_is_not_linked
    html = render([reply("url" => "javascript:alert(1)", "author" => { "name" => "Eve" })])
    refute_includes html.downcase, "javascript:"
    assert_includes html, "Eve"
    refute_includes html, "<a "
  end

  def test_javascript_urls_in_every_href_and_src_are_dropped
    bad = ["javascript:alert(1)", " JaVaScRiPt:alert(1)", "data:text/html,<script>alert(1)</script>",
           "vbscript:msgbox(1)", "//evil.example/x", "/relative", "ftp://x.example/f"]
    bad.each do |u|
      m = reply("url" => u, "author" => { "name" => "Eve", "photo" => u, "url" => u })
      html = render([m])
      refute_match(/(href|src)="[^"]*"/, html.gsub(/(href|src)="https?:\/\/[^"]*"/, ""), "url #{u.inspect} leaked into #{html}")
      assert_includes html, "Eve"
    end
  end

  def test_javascript_url_in_mention_list_is_not_linked
    html = render([entry("mention-of", "url" => "javascript:alert(1)")])
    refute_includes html.downcase, "javascript:"
  end

  def test_text_is_escaped
    html = render([reply("content" => { "text" => "<script>alert(1)</script>" },
                         "author" => { "name" => "<img src=x onerror=alert(1)>" })])
    refute_includes html, "<script>"
    refute_includes html, "<img src=x"
    assert_includes html, "&lt;script&gt;"
  end

  def test_attribute_values_cannot_break_out
    m = reply("url" => 'https://x.example/"onmouseover="alert(1)', "author" => { "name" => "A", "photo" => 'https://x.example/a.jpg" onerror="alert(1)' })
    html = render([m])
    refute_match(/\sonmouseover=/, html)
    refute_match(/\sonerror=/, html)
  end

  def test_outbound_links_have_safe_rel
    html = render([reply, entry("mention-of")])
    links = html.scan(/<a [^>]*>/)
    refute_empty links
    links.each { |a| assert_includes a, 'rel="nofollow ugc noopener"' }
  end

  # 8. blank author fields --------------------------------------------------
  def test_blank_photo_renders_no_img
    html = render([reply("author" => { "name" => "Alice", "photo" => "", "url" => "https://friend.example/" })])
    refute_includes html, "<img"
  end

  def test_blank_name_falls_back_to_author_host
    html = render([reply("author" => { "name" => "  ", "photo" => "", "url" => "https://www.friend.example/me" })])
    assert_includes html, "www.friend.example"
    refute_includes html, "Anonymous"
  end

  def test_blank_name_and_no_author_url_falls_back_to_source_host
    html = render([reply("author" => { "name" => "" }, "url" => "https://other.example/n/1")])
    assert_includes html, "other.example"
  end

  def test_missing_author_renders_without_error
    m = reply
    m.delete("author")
    assert_includes render([m]), "webmention__reply"
  end

  def test_nothing_to_name_says_anonymous
    html = render([reply("author" => { "name" => "" }, "url" => "")])
    assert_includes html, "Anonymous"
  end
end

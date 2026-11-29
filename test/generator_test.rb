require_relative "test_helper"

class GeneratorMatchingTest < Minitest::Test
  TARGET = "https://example.com/blog/post/".freeze

  def setup
    ENV.delete("WEBMENTION_TOKEN")
    Jekyll::WebmentionsStatic.reset_token_warning! if Jekyll::WebmentionsStatic.respond_to?(:reset_token_warning!)
    @mention = { "wm-id" => 1, "wm-property" => "like-of", "wm-target" => TARGET }
  end

  def run_generator(site, grouped = { TARGET => [@mention] }, captured: nil)
    fake = Object.new
    fake.define_singleton_method(:fetch_and_group) { grouped }
    logger = CaptureLogger.new
    with_logger(logger) do
      Jekyll::WebmentionsStatic::Fetcher.stub(:new, ->(**kw) { captured&.update(kw); fake }) do
        Jekyll::WebmentionsGenerator.new.generate(site)
      end
    end
    logger
  end

  def site(config = {})
    FakeSite.new({ "url" => "https://example.com", "webmentions" => { "token" => "tok" } }.merge(config))
  end

  # 7. matching -------------------------------------------------------------
  def test_matches_regardless_of_scheme
    s = site("url" => "https://example.com")
    s.posts.docs << (post = FakePost.new("/blog/post/"))
    run_generator(s, { "http://example.com/blog/post/" => [@mention] })
    assert_equal [@mention], post.data["webmentions"]
  end

  def test_matches_regardless_of_www
    s = site("url" => "https://example.com")
    s.posts.docs << (post = FakePost.new("/blog/post/"))
    run_generator(s, { "https://www.example.com/blog/post/" => [@mention] })
    assert_equal [@mention], post.data["webmentions"]
  end

  def test_matches_regardless_of_trailing_slash
    s = site
    s.posts.docs << (post = FakePost.new("/blog/post"))
    run_generator(s)
    assert_equal [@mention], post.data["webmentions"]
  end

  def test_matches_when_site_url_has_trailing_slash
    s = site("url" => "https://example.com/")
    s.posts.docs << (post = FakePost.new("/blog/post/"))
    run_generator(s)
    assert_equal [@mention], post.data["webmentions"]
  end

  def test_matches_with_baseurl
    s = site("url" => "https://example.com", "baseurl" => "/blog")
    s.posts.docs << (post = FakePost.new("/post/"))
    run_generator(s)
    assert_equal [@mention], post.data["webmentions"]
  end

  def test_matches_with_baseurl_lacking_leading_slash
    s = site("url" => "https://example.com", "baseurl" => "blog/")
    s.posts.docs << (post = FakePost.new("/post/"))
    run_generator(s)
    assert_equal [@mention], post.data["webmentions"]
  end

  def test_matches_index_html_urls
    s = site
    s.posts.docs << (post = FakePost.new("/blog/post/index.html"))
    run_generator(s)
    assert_equal [@mention], post.data["webmentions"]
  end

  def test_merges_http_and_https_targets_for_one_page
    s = site
    s.posts.docs << (post = FakePost.new("/blog/post/"))
    other = { "wm-id" => 2, "wm-property" => "repost-of", "wm-target" => "http://example.com/blog/post" }
    run_generator(s, { TARGET => [@mention], "http://example.com/blog/post" => [other] })
    assert_equal [@mention, other], post.data["webmentions"]
  end

  def test_does_not_match_a_different_page
    s = site
    s.posts.docs << (post = FakePost.new("/blog/other/"))
    run_generator(s)
    assert_nil post.data["webmentions"]
  end

  def test_injects_into_non_post_collection_documents
    s = site
    project = FakePost.new("/blog/post/")
    s.documents = [project]
    run_generator(s)
    assert_equal [@mention], project.data["webmentions"]
  end

  def test_skips_documents_that_are_not_written
    s = site
    draft = FakePost.new("/blog/post/", write: false)
    s.documents = [draft]
    run_generator(s)
    assert_nil draft.data["webmentions"]
  end

  def test_injects_into_pages
    s = site
    page = FakePage.new("/blog/post/")
    s.pages = [page]
    run_generator(s)
    assert_equal [@mention], page.data["webmentions"]
  end

  def test_site_data_keeps_raw_targets
    s = site
    run_generator(s)
    assert_equal({ TARGET => [@mention] }, s.data["webmentions"])
  end

  def test_domain_sent_to_fetcher_is_host_only
    {
      "https://example.com" => "example.com",
      "https://example.com/" => "example.com",
      "https://example.com/blog" => "example.com",
      "http://www.example.com/blog/" => "www.example.com",
      "https://example.com:8443/x" => "example.com"
    }.each do |url, expected|
      captured = {}
      run_generator(site("url" => url), {}, captured: captured)
      assert_equal expected, captured[:domain], "domain for #{url}"
    end
  end

  # 4. token warning --------------------------------------------------------
  def test_warns_once_when_token_comes_from_config
    logger1 = run_generator(site)
    logger2 = run_generator(site)
    assert_equal 1, logger1.warnings.grep(/WEBMENTION_TOKEN/).length
    assert_equal 0, logger2.warnings.grep(/WEBMENTION_TOKEN/).length
  end

  def test_no_warning_when_token_comes_from_env
    ENV["WEBMENTION_TOKEN"] = "env-token"
    logger = run_generator(site)
    assert_empty logger.warnings.grep(/WEBMENTION_TOKEN/)
  ensure
    ENV.delete("WEBMENTION_TOKEN")
  end

  def test_warning_never_contains_the_token
    logger = run_generator(site("webmentions" => { "token" => "cfg-secret-123" }))
    refute_includes logger.text, "cfg-secret-123"
  end

  def test_blank_env_token_falls_back_to_config
    ENV["WEBMENTION_TOKEN"] = "  "
    s = site
    run_generator(s)
    refute_nil s.data["webmentions"]
  ensure
    ENV.delete("WEBMENTION_TOKEN")
  end
end

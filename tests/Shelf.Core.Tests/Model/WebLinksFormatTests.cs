using Shelf.Core.Model;
using Xunit;

namespace Shelf.Core.Tests.Model;

public sealed class WebLinksFormatTests
{
    private static WorkSidecar Work(params WebLink[] links) => new()
    {
        Id = Ulid.New(),
        Title = "T",
        Authors = ["A"],
        Files = [new SidecarFile("a.pdf")],
        WebLinks = links,
    };

    [Fact]
    public void Web_links_keep_their_order_and_the_address_as_given()
    {
        var text = SidecarFormat.Serialize(Work(new WebLink("https://b.example/x?utm_source=y#part", "blog"), new WebLink("http://a.example/")));

        var parsed = SidecarFormat.Parse(text, "book.json");

        Assert.Equal(["https://b.example/x?utm_source=y#part", "http://a.example/"], parsed.WebLinks.Select(l => l.Url));
        Assert.Equal("blog", parsed.WebLinks[0].Note);
        Assert.Null(parsed.WebLinks[1].Note);
    }

    [Fact]
    public void A_work_without_web_links_has_no_field()
    {
        Assert.DoesNotContain("webLinks", SidecarFormat.Serialize(Work()), StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("https://k8spatterns.io/", true)]
    [InlineData("http://example.org/book#chapter-3", true)]
    [InlineData("https://", false)]
    [InlineData("ftp://example.org/book", false)]
    [InlineData("javascript:alert(1)", false)]
    [InlineData("mailto:me@example.org", false)]
    [InlineData("example.org", false)]
    [InlineData("", false)]
    public void Only_an_http_or_https_address_is_a_web_link(string url, bool valid)
    {
        Assert.Equal(valid, WebLink.IsAddress(url));
    }

    [Fact]
    public void An_address_that_is_no_web_address_is_refused()
    {
        Assert.Throws<SidecarException>(() => SidecarFormat.Validate(Work(new WebLink("file:///etc/passwd")), "book.json"));
    }

    [Fact]
    public void The_same_address_twice_is_refused()
    {
        Assert.Throws<SidecarException>(() => SidecarFormat.Validate(Work(new WebLink("https://a.example/"), new WebLink("https://a.example/", "x")), "book.json"));
    }

    [Fact]
    public void A_note_is_one_line_of_at_most_200_characters()
    {
        SidecarFormat.Validate(Work(new WebLink("https://a.example/", new string('x', 200))), "book.json");
        Assert.Throws<SidecarException>(() => SidecarFormat.Validate(Work(new WebLink("https://a.example/", new string('x', 201))), "book.json"));
        Assert.Throws<SidecarException>(() => SidecarFormat.Validate(Work(new WebLink("https://a.example/", "two\nlines")), "book.json"));
    }

    [Theory]
    [InlineData("""{ "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "T", "authors": ["A"], "files": [{ "name": "a.pdf" }], "webLinks": ["https://a.example/"] }""")]
    [InlineData("""{ "schema": 1, "id": "01J9Z3K0000000000000000001", "title": "T", "authors": ["A"], "files": [{ "name": "a.pdf" }], "webLinks": [{ "note": "x" }] }""")]
    public void A_web_link_that_is_not_an_object_with_an_address_is_refused(string text)
    {
        Assert.Throws<SidecarException>(() => SidecarFormat.Parse(text, "book.json"));
    }
}

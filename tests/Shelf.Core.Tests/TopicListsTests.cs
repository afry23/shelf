using Shelf.Core.Model;
using Xunit;

namespace Shelf.Core.Tests;

public class TopicListsTests
{
    private static readonly Ulid A = Ulid.Create(1, new byte[10]);
    private static readonly Ulid B = Ulid.Create(2, new byte[10]);
    private static readonly Ulid C = Ulid.Create(3, new byte[10]);

    [Theory]
    [InlineData("  Go Programmieren  ", "Go Programmieren")]
    [InlineData("Architektur", "Architektur")]
    public void A_name_is_trimmed(string text, string expected) => Assert.Equal(expected, new TopicLists().Create(text).Name);

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("two\nlines")]
    [InlineData("reading LIST")]
    [InlineData("ARCHITEKTUR")]
    public void A_name_that_cannot_be_kept_is_refused(string name)
    {
        var lists = new TopicLists();
        lists.Create("Architektur");

        Assert.Throws<TopicListException>(() => lists.Create(name));
    }

    [Fact]
    public void A_list_may_change_the_case_of_its_own_name()
    {
        var lists = new TopicLists();
        lists.Create("go");

        Assert.Equal("Go", lists.Rename("go", "Go").Name);
    }

    [Theory]
    [InlineData(1, "CAHB")] // to the front
    [InlineData(2, "AHCB")]
    [InlineData(3, "AHBC")] // behind the last work that is shown
    [InlineData(9, "AHBC")]
    public void A_position_counts_the_works_that_are_shown(int position, string expected)
    {
        var hidden = Ulid.Create(4, new byte[10]);
        var lists = new TopicLists([new TopicList(Ulid.New(), "Go", [A, C, hidden, B])]);
        var names = new Dictionary<Ulid, char> { [A] = 'A', [B] = 'B', [C] = 'C', [hidden] = 'H' };

        lists.Move("Go", C, position, w => w != hidden);

        Assert.Equal(expected, string.Concat(lists.Get("Go").Works.Select(w => names[w])));
    }

    [Fact]
    public void Replacing_a_work_keeps_the_first_of_the_two_places()
    {
        var lists = new TopicLists([new TopicList(Ulid.New(), "Go", [A, B, C])]);

        Assert.True(lists.Replace(C, A));
        Assert.Equal([A, B], lists.Get("Go").Works);
    }
}

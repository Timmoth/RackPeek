using RackPeek.Domain.Persistence.Yaml;

namespace Tests.Yaml;

public class RackingMigrationTests {
    [Fact]
    public async Task V5_document_migrates_to_v6_unchanged_in_shape() {
        var server = new Dictionary<object, object> {
            ["kind"] = "Server",
            ["name"] = "web-01"
        };
        var root = new Dictionary<object, object> {
            ["version"] = 5,
            ["resources"] = new List<object> { server }
        };

        await RackPeekConfigMigrationDeserializer.AddRackingV6(null!, root);

        Assert.Equal(6, root["version"]);
        Assert.False(server.ContainsKey("rackPlacement"));
        Assert.Same(server, Assert.Single((List<object>)root["resources"]));
    }
}

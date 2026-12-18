using Json.Schema;
using ModelContextProtocol;
using ModelContextProtocol.Client;
using ModelContextProtocol.Protocol;
using RackPeek.Mcp.Tools;

namespace Tests.Mcp;

/// <summary>
///     The protocol surface itself: the handshake identifies the server, every tool is
///     advertised with enough description for an agent to use it unseen, and a bad tool
///     name is an error rather than a hang or a crash.
/// </summary>
public class ProtocolTests {
    /// <summary>Every tool the server ships. A rename here is a breaking change for clients.</summary>
    public static readonly string[] ExpectedTools = [
        "list_resources", "get_resource", "search_resources", "get_summary", "get_tree",
        "list_connections", "get_subnets", "get_schema",
        "upsert_resources", "delete_resource", "rename_resource", "clone_resource",
        "edit_tags", "edit_labels", "add_connection", "remove_connection",
        "export_ansible_inventory", "export_ssh_config", "export_hosts_file", "export_topology_mermaid",
        "git_status", "git_commit"
    ];

    [Fact]
    public async Task The_handshake_identifies_the_server_by_name_and_version() {
        using var api = new McpFixture();
        await using McpClient client = await api.ConnectAsync();

        Assert.NotNull(client.ServerInfo);
        Assert.Equal("rackpeek", client.ServerInfo!.Name);
        Assert.False(string.IsNullOrWhiteSpace(client.ServerInfo!.Version));
    }

    [Fact]
    public async Task Every_expected_tool_is_advertised_and_nothing_else() {
        using var api = new McpFixture();
        await using McpClient client = await api.ConnectAsync();

        IList<McpClientTool> tools = await client.ListToolsAsync();

        Assert.Equal(
            ExpectedTools.OrderBy(t => t, StringComparer.Ordinal),
            tools.Select(t => t.Name).OrderBy(t => t, StringComparer.Ordinal));
    }

    [Fact]
    public async Task Every_tool_carries_a_description_an_agent_can_act_on() {
        using var api = new McpFixture();
        await using McpClient client = await api.ConnectAsync();

        IList<McpClientTool> tools = await client.ListToolsAsync();

        foreach (McpClientTool tool in tools)
            Assert.False(
                string.IsNullOrWhiteSpace(tool.Description),
                $"Tool '{tool.Name}' has no description.");
    }

    [Fact]
    public async Task Calling_a_tool_that_does_not_exist_is_a_clean_error() {
        using var api = new McpFixture();
        await using McpClient client = await api.ConnectAsync();

        await Assert.ThrowsAnyAsync<McpException>(async () =>
            await client.CallToolAsync("does_not_exist"));
    }

    [Theory]
    [InlineData("discover_docker")]
    [InlineData("discover_proxmox")]
    public async Task Discovery_tools_are_not_available_over_mcp(string toolName) {
        using var api = new McpFixture();
        await using McpClient client = await api.ConnectAsync();

        IList<McpClientTool> tools = await client.ListToolsAsync();
        Assert.DoesNotContain(tools, tool => tool.Name == toolName);

        await Assert.ThrowsAnyAsync<McpException>(async () =>
            await client.CallToolAsync(toolName));
    }

    [Fact]
    public async Task Two_clients_can_talk_to_the_same_server_at_once() {
        // Stateless streamable HTTP: no session to collide on.
        using var api = new McpFixture();
        await using McpClient first = await api.ConnectAsync();
        await using McpClient second = await api.ConnectAsync();

        await Task.WhenAll(
            first.CallOkAsync<ResourceList>("list_resources"),
            second.CallOkAsync<ResourceList>("list_resources"));
    }

    [Fact]
    public async Task Every_structured_answer_matches_the_output_schema_its_tool_advertises() {
        // A client may check structured content against the tool's output schema and refuse
        // an answer that doesn't match; the TypeScript SDK's client does. Git is on, so that
        // git_status answers from a real repository.
        using var api = new McpFixture(TestData.Seed, new Dictionary<string, string?> {
            ["GIT_TOKEN"] = "dummy-token-for-local-repo"
        });
        await using McpClient client = await api.ConnectAsync();

        // One call for every tool that advertises an output schema. A new one fails the
        // first assertion until it is added here.
        var calls = new Dictionary<string, Dictionary<string, object?>> {
            ["list_resources"] = new(),
            ["get_resource"] = new() { ["name"] = "rack-server" },
            ["search_resources"] = new() { ["query"] = "rack" },
            ["get_summary"] = new(),
            ["get_tree"] = new(),
            ["list_connections"] = new(),
            ["get_subnets"] = new(),
            ["get_schema"] = new(),
            ["upsert_resources"] = new() {
                ["yaml"] = "version: 5\nresources:\n  - kind: Server\n    name: spare-server\n",
                ["dryRun"] = true
            },
            ["edit_tags"] = new() { ["name"] = "rack-switch", ["add"] = new[] { "audited" } },
            ["edit_labels"] = new() {
                ["name"] = "rack-switch",
                ["set"] = new Dictionary<string, string> { ["row"] = "a" }
            },
            ["export_ansible_inventory"] = new() { ["groupByTags"] = new[] { "prod" } },
            ["export_ssh_config"] = new(),
            ["export_hosts_file"] = new(),
            ["git_status"] = new()
        };

        IList<McpClientTool> tools = await client.ListToolsAsync();
        var withSchema = tools.Where(t => t.ProtocolTool.OutputSchema != null).ToList();

        Assert.Equal(
            calls.Keys.OrderBy(t => t, StringComparer.Ordinal),
            withSchema.Select(t => t.Name).OrderBy(t => t, StringComparer.Ordinal));

        var mismatches = new List<string>();

        foreach (McpClientTool tool in withSchema) {
            CallToolResult result = await client.CallToolAsync(tool.Name, calls[tool.Name]);

            Assert.False(result.IsError == true, $"'{tool.Name}' failed: {McpTestExtensions.Text(result)}");
            Assert.NotNull(result.StructuredContent);

            EvaluationResults check = JsonSchema
                .FromText(tool.ProtocolTool.OutputSchema!.Value.GetRawText())
                .Evaluate(result.StructuredContent.Value, new EvaluationOptions { OutputFormat = OutputFormat.List });

            foreach (EvaluationResults node in (check.Details ?? []).Prepend(check))
                if (node.Errors != null)
                    foreach (KeyValuePair<string, string> error in node.Errors)
                        mismatches.Add($"{tool.Name} {node.InstanceLocation}: {error.Value}");
        }

        Assert.True(mismatches.Count == 0, string.Join(Environment.NewLine, mismatches));
    }
}

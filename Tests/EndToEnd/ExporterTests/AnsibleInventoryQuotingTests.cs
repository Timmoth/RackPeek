using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.ExporterTests;

/// <summary>
///     Ansible reads YAML 1.1, where an unquoted <c>52:54:00:11:22:33</c> is a base-60
///     integer and <c>Reboot: 2am</c> breaks the file (#347). The YAML inventory types a
///     value the way Ansible types the same value in the INI inventory: integers,
///     decimals and True/False keep their type, everything else is a string.
/// </summary>
[Collection("Process-wide static state")]
public class AnsibleInventoryQuotingTests(
    TempYamlCliFixture fs,
    ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private const string _config = """
        version: 1
        resources:
          - kind: Server
            name: "@web"
            tags: ["on"]
            labels:
              ansible_host: 10.0.0.5
              ansible_var_mac: "52:54:00:11:22:33"
              ansible_var_window: "12:30"
              ansible_var_note: "Reboot: 2am"
              ansible_var_fqdn: "{{ inventory_hostname }}.lan"
              ansible_var_wildcard: "*.example.com"
              ansible_var_tag: "#prod"
              ansible_var_quote: 'say "hi"'
              ansible_var_mode: "0755"
              ansible_var_answer: "yes"
              ansible_var_number: "42"
              ansible_var_ratio: "1.5"
              ansible_var_enabled: "True"
        """;

    private async Task<string> InventoryAsync(string format) {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), _config);

        string[] args = ["ansible", "inventory", "--group-tags", "on", "--format", format];
        outputHelper.WriteLine($"rpk {string.Join(" ", args)}");

        var output = await YamlCliTestHost.RunAsync(args, fs.Root, outputHelper, "config.yaml");
        outputHelper.WriteLine(output);
        return output;
    }

    [Theory]
    [InlineData("\"on\":")]
    [InlineData("mac: \"52:54:00:11:22:33\"")]
    [InlineData("window: \"12:30\"")]
    [InlineData("note: \"Reboot: 2am\"")]
    [InlineData("fqdn: \"{{ inventory_hostname }}.lan\"")]
    [InlineData("wildcard: \"*.example.com\"")]
    [InlineData("tag: \"#prod\"")]
    [InlineData("quote: \"say \\\"hi\\\"\"")]
    [InlineData("mode: \"0755\"")]
    [InlineData("answer: \"yes\"")]
    [InlineData("ansible_host: \"10.0.0.5\"")]
    [InlineData("\"@web\":")]
    public async Task Yaml_inventory_quotes_values_ansible_would_otherwise_misread(string expectedLine) =>
        Assert.Contains(expectedLine, await InventoryAsync("yaml"));

    [Theory]
    [InlineData("number: 42")]
    [InlineData("ratio: 1.5")]
    [InlineData("enabled: true")]
    public async Task Yaml_inventory_keeps_the_types_the_ini_inventory_gives(string expectedLine) =>
        Assert.Contains(expectedLine, await InventoryAsync("yaml"));

    [Fact]
    public async Task Ini_inventory_quotes_a_value_starting_a_comment() {
        var output = await InventoryAsync("ini");

        Assert.Contains("tag=\"#prod\"", output);
    }
}

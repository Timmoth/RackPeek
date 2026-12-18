using System.Collections.ObjectModel;
using System.Collections.Specialized;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using RackPeek.Domain.Discovery;
using RackPeek.Domain.Helpers;
using RackPeek.Domain.Resources.AccessPoints;
using RackPeek.Domain.Resources.Connections;
using RackPeek.Domain.Resources.Desktops;
using RackPeek.Domain.Resources.Firewalls;
using RackPeek.Domain.Resources.Hardware;
using RackPeek.Domain.Resources.Laptops;
using RackPeek.Domain.Resources.OtherHardware;
using RackPeek.Domain.Resources.Routers;
using RackPeek.Domain.Resources.Servers;
using RackPeek.Domain.Resources.Services;
using RackPeek.Domain.Resources.SystemResources;
using RackPeek.Domain.Resources.UpsUnits;
using RackPeek.Domain.Resources;
using Switch = RackPeek.Domain.Resources.Switches.Switch;
using YamlDotNet.Serialization.NamingConventions;
using YamlDotNet.Serialization;

namespace RackPeek.Domain.Persistence.Yaml;

public class ResourceCollection {
    public SemaphoreSlim FileLock { get; } = new(1, 1);
    private InventoryState _inventory = new(new List<Resource>(), new List<Connection>());

    public List<Resource> Resources {
        get => _inventory.Resources;
        set => _inventory = _inventory with { Resources = value };
    }

    public List<Connection> Connections {
        get => _inventory.Connections;
        set => _inventory = _inventory with { Connections = value };
    }

    public (List<Resource> Resources, List<Connection> Connections) GetInventorySnapshot() {
        InventoryState inventory = _inventory;
        return (inventory.Resources, inventory.Connections);
    }

    public void ReplaceInventory(List<Resource> resources, List<Connection> connections) =>
        _inventory = new InventoryState(resources, connections);

    /// <summary>
    ///     Whether the store has ever been read successfully. Guarded by
    ///     <see cref="FileLock" />. Write paths check it so a boot that survived an
    ///     unreadable config cannot later persist the empty in-memory collection over
    ///     the user's file.
    /// </summary>
    public bool Loaded { get; set; }

    /// <summary>
    ///     Set when the config exists but could not be understood — damaged, truncated,
    ///     or not YAML. The process is still allowed to boot (the web UI is how someone
    ///     fixes the file), but every read and write must fail loudly rather than serve
    ///     or persist an empty inventory (#337).
    /// </summary>
    public ConfigLoadException? LoadFailure { get; set; }

    /// <summary>
    ///     A hash of the config as this process last read or wrote it. Guarded by
    ///     <see cref="FileLock" />. The CLI in the container edits the same file as the
    ///     running server, so a write path that finds the file different reloads it
    ///     before applying its change, rather than saving a stale copy over the other
    ///     process's edit (#357).
    /// </summary>
    public string? Fingerprint { get; set; }

    private sealed record InventoryState(List<Resource> Resources, List<Connection> Connections);
}

public sealed class YamlResourceCollection(
    string filePath,
    ITextFileStore fileStore,
    ResourceCollection resourceCollection,
    IResourceYamlMigrationService migrationService)
    : IResourceCollection {
    // Bump this when your YAML schema changes, and add a migration step below.
    private static readonly int _currentSchemaVersion = RackPeekConfigMigrationDeserializer.ListOfMigrations.Count;

    public Task<bool> Exists(string name) {
        ThrowIfLoadFailed();
        return Task.FromResult(resourceCollection.Resources.Exists(r =>
            r.Name.Equals(name, StringComparison.OrdinalIgnoreCase)));
    }

    public Task<string?> GetKind(string? name) {
        ThrowIfLoadFailed();
        return Task.FromResult(resourceCollection.Resources.FirstOrDefault(r =>
            r.Name.Equals(name, StringComparison.OrdinalIgnoreCase))?.Kind);
    }

    public Task<IReadOnlyList<(Resource, string)>> GetByLabelAsync(string name) {
        ThrowIfLoadFailed();
        ReadOnlyCollection<(Resource r, string)> result = resourceCollection.Resources
            .Where(r => r.Labels != null && r.Labels.TryGetValue(name, out _))
            .Select(r => (r, r.Labels![name]))
            .ToList()
            .AsReadOnly();

        return Task.FromResult<IReadOnlyList<(Resource, string)>>(result);
    }

    public Task<Dictionary<string, int>> GetLabelsAsync() {
        ThrowIfLoadFailed();
        var result = resourceCollection.Resources
            .SelectMany(r => r.Labels ?? Enumerable.Empty<KeyValuePair<string, string>>())
            .Where(kvp => !string.IsNullOrWhiteSpace(kvp.Key))
            .GroupBy(kvp => kvp.Key)
            .ToDictionary(g => g.Key, g => g.Count());

        return Task.FromResult(result);
    }

    public Task<IReadOnlyList<(Resource, string)>> GetResourceIpsAsync() {
        ThrowIfLoadFailed();
        var result = new List<(Resource, string)>();

        List<Resource> allResources = resourceCollection.Resources;

        // Build fast lookup for systems
        var systemsByName = allResources
            .OfType<SystemResource>()
            .ToDictionary(s => s.Name, StringComparer.OrdinalIgnoreCase);

        // Cache resolved system IPs (prevents repeated recursion)
        var resolvedSystemIps = new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase);

        foreach (Resource resource in allResources)
            switch (resource) {
                case SystemResource system: {
                        var ip = ResolveSystemIp(system, systemsByName, resolvedSystemIps);
                        if (!string.IsNullOrWhiteSpace(ip))
                            result.Add((system, ip));
                        break;
                    }

                case Service service: {
                        var ip = ResolveServiceIp(service, systemsByName, resolvedSystemIps);
                        if (!string.IsNullOrWhiteSpace(ip))
                            result.Add((service, ip));
                        break;
                    }
            }

        return Task.FromResult((IReadOnlyList<(Resource, string)>)result);
    }

    public Task<Dictionary<string, int>> GetTagsAsync() {
        ThrowIfLoadFailed();
        var result = resourceCollection.Resources
            .SelectMany(r => r.Tags) // flatten all tag arrays
            .Where(t => !string.IsNullOrWhiteSpace(t))
            .GroupBy(t => t)
            .ToDictionary(g => g.Key, g => g.Count());

        return Task.FromResult(result);
    }

    public Task<IReadOnlyList<T>> GetAllOfTypeAsync<T>() {
        ThrowIfLoadFailed();
        return Task.FromResult<IReadOnlyList<T>>(resourceCollection.Resources.OfType<T>().ToList());
    }

    public Task<(IReadOnlyList<Resource> Resources, IReadOnlyList<Connection> Connections)>
        GetInventorySnapshotAsync() {
        ThrowIfLoadFailed();
        (List<Resource> resources, List<Connection> connections) = resourceCollection.GetInventorySnapshot();
        return Task.FromResult<(IReadOnlyList<Resource>, IReadOnlyList<Connection>)>((resources, connections));
    }

    public Task<IReadOnlyList<Resource>> GetDependantsAsync(string name) {
        ThrowIfLoadFailed();
        var result = resourceCollection.Resources
            .Where(r => r.RunsOn.Any(p => p.Equals(name, StringComparison.OrdinalIgnoreCase)))
            .ToList();

        return Task.FromResult<IReadOnlyList<Resource>>(result);
    }

    public async Task Merge(string incomingYaml, MergeMode mode) {
        if (string.IsNullOrWhiteSpace(incomingYaml))
            return;

        await resourceCollection.FileLock.WaitAsync();
        try {
            await EnsureLoadedAsync();

            YamlRoot incomingRoot = await migrationService.DeserializeAsync(incomingYaml);

            List<Resource> incomingResources = incomingRoot.Resources ?? new List<Resource>();
            List<Resource> existingResources = ResourceCollectionMerger.DeepCloneResources(
                resourceCollection.Resources);
            var existingConnections = resourceCollection.Connections
                .Select(CloneConnection)
                .ToList();

            DiscoveryIdResolver.ResolveNames(
                existingResources,
                incomingResources,
                incomingRoot.Connections,
                existingConnections,
                true);

            List<Resource> merged = ResourceCollectionMerger.Merge(
                existingResources,
                incomingResources,
                mode);

            List<Connection>? mergedConnections = ConnectionMerger.Merge(
                existingConnections,
                incomingRoot.Connections,
                mode);

            resourceCollection.ReplaceInventory(merged, mergedConnections ?? existingConnections);

            var rootToSave = new YamlRoot {
                Version = RackPeekConfigMigrationDeserializer.ListOfMigrations.Count,
                Resources = resourceCollection.Resources,
                Connections = resourceCollection.Connections
            };

            await SaveRootAsync(rootToSave);
        }
        finally {
            resourceCollection.FileLock.Release();
        }
    }

    private static Connection CloneConnection(Connection connection) => new() {
        A = new PortReference {
            Resource = connection.A.Resource,
            PortGroup = connection.A.PortGroup,
            PortIndex = connection.A.PortIndex
        },
        B = new PortReference {
            Resource = connection.B.Resource,
            PortGroup = connection.B.PortGroup,
            PortIndex = connection.B.PortIndex
        },
        Label = connection.Label,
        Notes = connection.Notes
    };

    public Task<IReadOnlyList<Resource>> GetByTagAsync(string name) {
        ThrowIfLoadFailed();
        return Task.FromResult<IReadOnlyList<Resource>>(
            resourceCollection.Resources
                .Where(r => r.Tags.Contains(name))
                .ToList()
        );
    }

    public IReadOnlyList<Hardware> HardwareResources {
        get {
            ThrowIfLoadFailed();
            return resourceCollection.Resources.OfType<Hardware>().ToList();
        }
    }

    public IReadOnlyList<SystemResource> SystemResources {
        get {
            ThrowIfLoadFailed();
            return resourceCollection.Resources.OfType<SystemResource>().ToList();
        }
    }

    public IReadOnlyList<Service> ServiceResources {
        get {
            ThrowIfLoadFailed();
            return resourceCollection.Resources.OfType<Service>().ToList();
        }
    }

    public Task<Resource?> GetByNameAsync(string name) {
        ThrowIfLoadFailed();
        return Task.FromResult(resourceCollection.Resources.FirstOrDefault(r =>
            r.Name.Equals(name, StringComparison.OrdinalIgnoreCase)));
    }

    public Task<T?> GetByNameAsync<T>(string name) where T : Resource {
        ThrowIfLoadFailed();
        Resource? resource =
            resourceCollection.Resources.FirstOrDefault(r => r.Name.Equals(name, StringComparison.OrdinalIgnoreCase));
        return Task.FromResult(resource as T);
    }

    public Resource? GetByName(string name) {
        ThrowIfLoadFailed();
        return resourceCollection.Resources.FirstOrDefault(r =>
            r.Name.Equals(name, StringComparison.OrdinalIgnoreCase));
    }

    public async Task LoadAsync() {
        // Routes.razor calls LoadAsync on every Blazor circuit init, so
        // multiple tabs / fresh page loads can run this concurrently. Without
        // the lock, two callers can interleave Resources.Clear() and
        // AddRange() and corrupt the List<T>'s internal _size, producing
        // "Index was outside the bounds of the array" out of List.Clear.
        await resourceCollection.FileLock.WaitAsync();
        try {
            await LoadUnderLockAsync();
        }
        finally {
            resourceCollection.FileLock.Release();
        }
    }

    private async Task LoadUnderLockAsync() {
        var yaml = await fileStore.ReadAllTextAsync(filePath);
        resourceCollection.Fingerprint = Fingerprint(yaml);

        YamlRoot root;

        try {
            root = await migrationService.DeserializeAsync(
                yaml,
                async originalYaml => await BackupOriginalAsync(originalYaml),
                async migratedRoot => {
                    if (migratedRoot.Version > 0)
                        await SaveRootAsync(migratedRoot);
                }
            );
        }
        catch (Exception ex) when (ex is not ConfigLoadException
                                       and not IOException
                                       and not UnauthorizedAccessException) {
            // A file that exists but cannot be understood. Record it so that every
            // later read and write refuses, rather than quietly serving — and then
            // persisting — an empty inventory over a recoverable file (#337).
            resourceCollection.LoadFailure = new ConfigLoadException(
                $"The config at {filePath} could not be read: {ex.Message} " +
                "Fix or restore the file (recent schema migrations leave .bak copies " +
                "beside it); nothing has been changed.",
                ex);

            throw resourceCollection.LoadFailure;
        }

        // A RackPeek document always carries a schema version. Its absence means the
        // file was cut before the version line was written, or is not a RackPeek
        // config at all — either way the parse "succeeding" with an empty document is
        // not evidence of an empty inventory.
        if (!string.IsNullOrWhiteSpace(yaml) && root.Version <= 0) {
            resourceCollection.LoadFailure = new ConfigLoadException(
                $"The config at {filePath} is missing its schema version, so it is " +
                "incomplete or not a RackPeek config. Fix or restore the file; " +
                "nothing has been changed.");

            throw resourceCollection.LoadFailure;
        }

        resourceCollection.ReplaceInventory(root.Resources ?? [], root.Connections ?? []);

        resourceCollection.LoadFailure = null;
        resourceCollection.Loaded = true;
    }

    /// <summary>
    ///     Called at the top of every read path. When the config exists but could not be
    ///     understood, the in-memory collection is empty for a reason that has nothing to
    ///     do with the user's inventory — serving it would report "0 resources" for a
    ///     recoverable file, and scripted consumers would treat that as the truth (#337).
    /// </summary>
    private void ThrowIfLoadFailed() {
        if (resourceCollection.LoadFailure != null)
            throw resourceCollection.LoadFailure;
    }

    /// <summary>
    ///     Called at the top of every write path, under the lock, so a change is always
    ///     applied to what is on disk. Both the CLI and the web host load at startup;
    ///     this reloads when that load failed (unreadable or malformed file, tolerated
    ///     so the process can boot) or when another process has changed the file since
    ///     (#357). If the store cannot be read, the write fails HERE, before the
    ///     in-memory collection can be persisted over the user's config.
    /// </summary>
    private async Task EnsureLoadedAsync() {
        if (!resourceCollection.Loaded || await ChangedOnDiskAsync())
            await LoadUnderLockAsync();
    }

    private async Task<bool> ChangedOnDiskAsync() {
        if (!await fileStore.ExistsAsync(filePath))
            return false;

        var yaml = await fileStore.ReadAllTextAsync(filePath);
        return Fingerprint(yaml) != resourceCollection.Fingerprint;
    }

    private static string Fingerprint(string yaml) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(yaml)));

    public Task AddAsync(Resource resource) {
        return UpdateWithLockAsync(list => {
            if (list.Any(r => r.Name.Equals(resource.Name, StringComparison.OrdinalIgnoreCase)))
                throw new InvalidOperationException($"'{resource.Name}' already exists.");

            resource.Kind = GetKind(resource);
            list.Add(resource);
        });
    }

    public Task UpdateAsync(Resource resource) {
        return UpdateWithLockAsync(list => {
            var index = list.FindIndex(r => r.Name.Equals(resource.Name, StringComparison.OrdinalIgnoreCase));
            if (index == -1) throw new InvalidOperationException("Not found.");

            resource.Kind = GetKind(resource);
            list[index] = resource;
        });
    }

    public Task DeleteAsync(string name) {
        return UpdateWithLockAsync(list =>
            list.RemoveAll(r => r.Name.Equals(name, StringComparison.OrdinalIgnoreCase)));
    }

    public Task AddConnectionAsync(Connection connection) => UpdateConnectionsWithLockAsync(list => { list.Add(connection); });

    public Task RemoveConnectionAsync(Connection connection) {
        return UpdateConnectionsWithLockAsync(list => {
            list.RemoveAll(c =>
                (PortsMatch(c.A, connection.A) && PortsMatch(c.B, connection.B)) ||
                (PortsMatch(c.A, connection.B) && PortsMatch(c.B, connection.A)));
        });
    }

    public Task RemoveConnectionsForPortAsync(PortReference port) {
        return UpdateConnectionsWithLockAsync(list => {
            list.RemoveAll(c =>
                PortsMatch(c.A, port) ||
                PortsMatch(c.B, port));
        });
    }

    public Task<IReadOnlyList<Connection>> GetConnectionsAsync() {
        ThrowIfLoadFailed();
        IReadOnlyList<Connection> result =
            resourceCollection.Connections
                .ToList()
                .AsReadOnly();

        return Task.FromResult(result);
    }

    public Task<IReadOnlyList<Connection>> GetConnectionsForResourceAsync(string resource) {
        ThrowIfLoadFailed();
        IReadOnlyList<Connection> result =
            resourceCollection.Connections
                .Where(c =>
                    c.A.Resource.Equals(resource, StringComparison.OrdinalIgnoreCase) ||
                    c.B.Resource.Equals(resource, StringComparison.OrdinalIgnoreCase))
                .ToList()
                .AsReadOnly();

        return Task.FromResult(result);
    }

    public Task<Connection?> GetConnectionForPortAsync(PortReference port) {
        ThrowIfLoadFailed();
        Connection? connection =
            resourceCollection.Connections
                .FirstOrDefault(c =>
                    PortsMatch(c.A, port) ||
                    PortsMatch(c.B, port));

        return Task.FromResult(connection);
    }

    private static string? ResolveSystemIp(
        SystemResource system,
        Dictionary<string, SystemResource> systemsByName,
        Dictionary<string, string?> cache) {
        // Return cached result if already resolved
        if (cache.TryGetValue(system.Name, out var cached))
            return cached;

        // Direct IP wins
        if (!string.IsNullOrWhiteSpace(system.Ip)) {
            cache[system.Name] = system.Ip;
            return system.Ip;
        }

        // Must have exactly one parent
        if (system.RunsOn?.Count != 1) {
            cache[system.Name] = null;
            return null;
        }

        var parentName = system.RunsOn.First();

        if (!systemsByName.TryGetValue(parentName, out SystemResource? parent)) {
            cache[system.Name] = null;
            return null;
        }

        var resolved = ResolveSystemIp(parent, systemsByName, cache);
        cache[system.Name] = resolved;

        return resolved;
    }

    private static string? ResolveServiceIp(
        Service service,
        Dictionary<string, SystemResource> systemsByName,
        Dictionary<string, string?> cache) {
        // Direct IP wins
        if (!string.IsNullOrWhiteSpace(service.Network?.Ip))
            return service.Network!.Ip;

        // Must have exactly one parent
        if (service.RunsOn?.Count != 1)
            return null;

        var parentName = service.RunsOn.First();

        if (!systemsByName.TryGetValue(parentName, out SystemResource? parent))
            return null;

        return ResolveSystemIp(parent, systemsByName, cache);
    }

    private async Task UpdateWithLockAsync(Action<List<Resource>> action) {
        await resourceCollection.FileLock.WaitAsync();
        try {
            await EnsureLoadedAsync();

            action(resourceCollection.Resources);

            // Always write current schema version when app writes the file.
            var root = new YamlRoot {
                Version = _currentSchemaVersion,
                Resources = resourceCollection.Resources,
                Connections = resourceCollection.Connections
            };

            await SaveRootAsync(root);
        }
        finally {
            resourceCollection.FileLock.Release();
        }
    }

    // ----------------------------
    // Versioning + migration
    // ----------------------------

    private async Task BackupOriginalAsync(string originalYaml) {
        // Timestamped backup for safe rollback
        var backupPath = $"{filePath}.bak.{DateTime.UtcNow:yyyyMMddHHmmss}";
        await fileStore.WriteAllTextAsync(backupPath, originalYaml);
    }

    private async Task SaveRootAsync(YamlRoot? root) {
        var contents = SerializeRootAsync(root);
        await fileStore.WriteAllTextAsync(filePath, contents);
        resourceCollection.Fingerprint = Fingerprint(contents);
    }

    public static string SerializeRootAsync(YamlRoot? root) {
        ISerializer serializer = new SerializerBuilder()
            .WithNamingConvention(CamelCaseNamingConvention.Instance)
            .WithTypeConverter(new StorageSizeYamlConverter())
            .WithTypeConverter(new NotesStringYamlConverter())
            .ConfigureDefaultValuesHandling(
                DefaultValuesHandling.OmitNull |
                DefaultValuesHandling.OmitEmptyCollections
            )
            .Build();

        // Preserve ordering: version first, then resources
        Debug.Assert(root != null, nameof(root) + " != null");

        var payload = new OrderedDictionary {
            ["version"] = root.Version,
            ["resources"] = (root.Resources ?? new List<Resource>()).Select(SerializeResource).ToList(),
            ["connections"] = root.Connections ?? new List<Connection>()
        };

        return serializer.Serialize(payload);
    }


    private static string GetKind(Resource resource) {
        return resource switch {
            Server => "Server",
            Switch => "Switch",
            Firewall => "Firewall",
            Router => "Router",
            Desktop => "Desktop",
            Laptop => "Laptop",
            AccessPoint => "AccessPoint",
            Ups => "Ups",
            Other => "Other",
            SystemResource => "System",
            Service => "Service",
            _ => throw new InvalidOperationException($"Unknown resource type: {resource.GetType().Name}")
        };
    }

    public static OrderedDictionary SerializeResource(Resource resource) {
        var map = new OrderedDictionary {
            ["kind"] = GetKind(resource)
        };

        ISerializer serializer = new SerializerBuilder()
            .WithNamingConvention(CamelCaseNamingConvention.Instance)
            .WithTypeConverter(new NotesStringYamlConverter())
            .ConfigureDefaultValuesHandling(
                DefaultValuesHandling.OmitNull |
                DefaultValuesHandling.OmitEmptyCollections
            )
            .Build();

        var yaml = serializer.Serialize(resource);

        Dictionary<string, object?> props = new DeserializerBuilder()
            .Build()
            .Deserialize<Dictionary<string, object?>>(yaml);

        foreach ((var key, var value) in props)
            if (!string.Equals(key, "kind", StringComparison.OrdinalIgnoreCase))
                map[key] = value;

        return map;
    }

    private static bool PortsMatch(PortReference a, PortReference b) {
        return a.Resource.Equals(b.Resource, StringComparison.OrdinalIgnoreCase)
               && a.PortGroup == b.PortGroup
               && a.PortIndex == b.PortIndex;
    }

    private async Task UpdateConnectionsWithLockAsync(Action<List<Connection>> action) {
        await resourceCollection.FileLock.WaitAsync();
        try {
            await EnsureLoadedAsync();

            action(resourceCollection.Connections);

            var root = new YamlRoot {
                Version = _currentSchemaVersion,
                Resources = resourceCollection.Resources,
                Connections = resourceCollection.Connections
            };

            await SaveRootAsync(root);
        }
        finally {
            resourceCollection.FileLock.Release();
        }
    }
}

public class YamlRoot {
    public int Version { get; set; }
    public List<Resource>? Resources { get; set; }

    public List<Connection>? Connections { get; set; }
}

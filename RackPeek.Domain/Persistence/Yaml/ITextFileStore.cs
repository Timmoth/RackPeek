using System.Text;

namespace RackPeek.Domain.Persistence.Yaml;

public interface ITextFileStore {
    Task<bool> ExistsAsync(string path);
    Task<string> ReadAllTextAsync(string path);
    Task WriteAllTextAsync(string path, string contents);
}

public sealed class PhysicalTextFileStore : ITextFileStore {
    public Task<bool> ExistsAsync(string path) => Task.FromResult(File.Exists(path));

    public Task<string> ReadAllTextAsync(string path) => File.ReadAllTextAsync(path);

    /// <summary>
    ///     Atomic and durable replacement for File.WriteAllTextAsync, which truncates
    ///     the destination before writing and never flushes to disk — so a crash or
    ///     power loss mid-save could leave a truncated config, and a save that had
    ///     "succeeded" could still be lost (#337). The content is written to a
    ///     temporary file in the same directory, flushed to disk, then moved over the
    ///     destination — a rename, so readers only ever see the old or the new file,
    ///     never a partial one.
    ///     Some files can be written but not replaced: a file that is itself a bind
    ///     mount, or one in a directory the user cannot write to. Those are
    ///     overwritten in place, which is durable but not atomic.
    /// </summary>
    public async Task WriteAllTextAsync(string path, string contents) {
        // Moving over a symbolic link would replace the link and leave its target stale.
        var fullPath = new FileInfo(path) is { LinkTarget: not null } link
            ? link.ResolveLinkTarget(true)!.FullName
            : Path.GetFullPath(path);
        var directory = Path.GetDirectoryName(fullPath)
                        ?? throw new IOException($"'{path}' has no parent directory.");

        var tempPath = Path.Combine(
            directory,
            $"{Path.GetFileName(fullPath)}.tmp-{Guid.NewGuid():N}");
        var bytes = Encoding.UTF8.GetBytes(contents);

        // The move carries the mode of the temporary file, so it needs the one the
        // destination has. Creating it that way never exposes a private config.
        var options = new FileStreamOptions {
            Mode = FileMode.CreateNew,
            Access = FileAccess.Write,
            Share = FileShare.None
        };
        UnixFileMode? mode = null;
        if (!OperatingSystem.IsWindows() && File.Exists(fullPath))
            options.UnixCreateMode = mode = File.GetUnixFileMode(fullPath);

        try {
            FileStream stream;

            try {
                stream = new FileStream(tempPath, options);
            }
            catch (Exception ex) when (CanOverwrite(ex, fullPath)) {
                await OverwriteAsync(fullPath, bytes);
                return;
            }

            await using (stream) {
                await stream.WriteAsync(bytes);

                // Flush through the OS cache to the disk itself, so the rename
                // below never publishes a file whose bytes could still vanish.
                stream.Flush(true);
            }

            try {
                // The umask may have removed bits on creation.
                if (!OperatingSystem.IsWindows() && mode != null)
                    File.SetUnixFileMode(tempPath, mode.Value);

                File.Move(tempPath, fullPath, true);
            }
            catch (Exception ex) when (CanOverwrite(ex, fullPath)) {
                await OverwriteAsync(fullPath, bytes);
            }
        }
        finally {
            // Never leave temp files behind when the move did not happen.
            try {
                File.Delete(tempPath);
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) {
                // Best effort — the stray temp file is harmless.
            }
        }
    }

    private static bool CanOverwrite(Exception ex, string path) =>
        ex is IOException or UnauthorizedAccessException && File.Exists(path);

    private static async Task OverwriteAsync(string path, byte[] bytes) {
        var original = await File.ReadAllBytesAsync(path);

        try {
            await WriteInPlaceAsync(path, bytes);
        }
        catch {
            // For example a full disk. The original still fits where it was.
            await WriteInPlaceAsync(path, original);
            throw;
        }
    }

    private static async Task WriteInPlaceAsync(string path, byte[] bytes) {
        await using var stream = new FileStream(path, FileMode.Open, FileAccess.Write, FileShare.Read);
        await stream.WriteAsync(bytes);
        stream.SetLength(bytes.Length);
        stream.Flush(true);
    }
}

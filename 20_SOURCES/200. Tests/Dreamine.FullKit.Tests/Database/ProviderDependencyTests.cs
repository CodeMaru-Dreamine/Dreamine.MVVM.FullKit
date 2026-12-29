using System.Text.Json;
using Microsoft.Data.Sqlite;

namespace Dreamine.FullKit.Tests.Database;

/// <summary>Checks the security floors in the runtime graph shared by database and PLC consumers.</summary>
public sealed class ProviderDependencyTests
{
    /// <summary>Verifies the resolved transitive packages even when their version differs from the parent request.</summary>
    /// <param name="package">Package ID in the consumer dependency manifest.</param>
    /// <param name="minimum">First permitted stable patch on the supported .NET 8 line.</param>
    [Theory]
    [InlineData("System.Security.Cryptography.Pkcs", "8.0.2")]
    [InlineData("System.Security.Cryptography.Xml", "8.0.5")]
    public void ConsumerManifestContainsPatchedDependency(string package, string minimum)
    {
        var path = Path.ChangeExtension(typeof(ProviderDependencyTests).Assembly.Location, ".deps.json");
        using var manifest = JsonDocument.Parse(File.ReadAllBytes(path));
        var key = Assert.Single(manifest.RootElement.GetProperty("libraries").EnumerateObject(),
            item => item.Name.StartsWith(package + "/", StringComparison.OrdinalIgnoreCase)).Name;
        var actual = key[(package.Length + 1)..];
        Assert.True(Version.TryParse(actual, out var version) && version >= Version.Parse(minimum),
            $"Expected {package} >= {minimum}, found {actual}.");
    }

    /// <summary>Checks the native library loaded by the managed provider and a grouped query in memory.</summary>
    [Fact]
    public void SqliteLoadsPatchedNativeRuntimeAndExecutesAggregates()
    {
        using var connection = new SqliteConnection("Data Source=:memory:;Pooling=False");
        connection.Open();
        using var command = connection.CreateCommand();
        command.CommandText = """
            WITH sales(region, amount) AS (VALUES ('A', 2), ('A', 4), ('B', 12))
            SELECT sqlite_version(), count(*), sum(amount) FROM sales GROUP BY region ORDER BY region
            """;
        using var reader = command.ExecuteReader();
        Assert.True(reader.Read());
        var actual = Version.Parse(reader.GetString(0));
        Assert.True(actual >= new Version(3, 50, 2), $"SQLite {actual} predates the security fix.");
        Assert.Equal(2L, reader.GetInt64(1));
        Assert.Equal(6L, reader.GetInt64(2));
        Assert.True(reader.Read());
        Assert.Equal(1L, reader.GetInt64(1));
        Assert.Equal(12L, reader.GetInt64(2));
        Assert.False(reader.Read());
    }
}

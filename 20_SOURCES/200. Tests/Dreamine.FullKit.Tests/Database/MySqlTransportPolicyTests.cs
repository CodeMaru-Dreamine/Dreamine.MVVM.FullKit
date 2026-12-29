using System.Reflection;
using Dreamine.Database.MySql;
using MySqlConnector;

namespace Dreamine.FullKit.Tests.Database;

/// <summary>Checks the resolved MySQL client and the provider's verified TLS configuration without connecting.</summary>
public sealed class MySqlTransportPolicyTests
{
    /// <summary>Fail if a transitive dependency reintroduces GHSA-473q-m89c-ghf8.</summary>
    [Fact]
    public void LoadedDriverContainsTheCertificateValidationFix()
    {
        var assembly = typeof(MySqlConnection).Assembly;
        var version = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>();
        Assert.NotNull(version);
        var build = version.InformationalVersion.Split('+')[0];
        Assert.True(Version.TryParse(build, out var resolved), $"Expected a stable driver, found {build}.");
        Assert.True(resolved >= new Version(2, 6, 1), $"MySqlConnector {resolved} is below the fixed version.");
    }

    /// <summary>Both verification modes must survive provider creation without a private CA or a live server.</summary>
    [Theory]
    [InlineData(MySqlSslMode.VerifyCA)]
    [InlineData(MySqlSslMode.VerifyFull)]
    public void ProviderPreservesVerifiedTransport(MySqlSslMode mode)
    {
        var options = new MySqlConnectionStringBuilder
        {
            Server = "mysql.example.invalid",
            Database = "catalog",
            SslMode = mode
        };
        var provider = new MySqlDatabaseProvider(options.ConnectionString);
        using var connection = new MySqlConnection(provider.ConnectionString);
        var effective = new MySqlConnectionStringBuilder(connection.ConnectionString);
        Assert.Equal(mode, effective.SslMode);
        Assert.Equal(options.Server, effective.Server);
        Assert.Equal(options.Database, effective.Database);
        Assert.True(string.IsNullOrEmpty(effective.SslCa));
        Assert.Equal(System.Data.ConnectionState.Closed, connection.State);
    }
}

using System.Windows;
using Dreamine.Hybrid.Wpf.Hosting;
using Microsoft.Extensions.Hosting;

namespace Dreamine.FullKit.Wpf.Tests.Hybrid;

/// <summary>Checks host ownership when application startup fails.</summary>
public sealed class HostLifetimeTests
{
    /// <summary>Preserves the startup error and releases the host exactly once.</summary>
    [Fact]
    public void StartupFailureDisposesHostAndPreservesException()
    {
        var host = new FailingHost();

        var exception = Assert.Throws<InvalidOperationException>(() => host.RunDreamineWpfApp<Application>());

        Assert.Same(host.Failure, exception);
        Assert.True(host.Disposed);
        Assert.False(host.Stopped);
    }

    private sealed class FailingHost : IHost
    {
        public InvalidOperationException Failure { get; } = new("Startup failed.");
        public bool Disposed { get; private set; }
        public bool Stopped { get; private set; }
        public IServiceProvider Services => throw new InvalidOperationException("Startup did not complete.");
        public Task StartAsync(CancellationToken cancellationToken = default) => Task.FromException(Failure);
        public Task StopAsync(CancellationToken cancellationToken = default) { Stopped = true; return Task.CompletedTask; }
        public void Dispose() => Disposed = true;
    }
}

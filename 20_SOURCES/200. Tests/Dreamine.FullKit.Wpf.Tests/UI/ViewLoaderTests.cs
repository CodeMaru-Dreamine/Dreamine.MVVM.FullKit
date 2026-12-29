using System.Windows.Controls;
using Dreamine.MVVM.Core;
using Dreamine.MVVM.ViewModels;
using Dreamine.UI.Wpf.Controls.ViewRegion;

namespace Dreamine.FullKit.Wpf.Tests.UI;

/// <summary>Serializes tests using the process-wide container.</summary>
[CollectionDefinition("ViewLoader container", DisableParallelization = true)]
public sealed class ViewLoaderContainerCollection { }

/// <summary>Verifies constructor injection and failed view factories on STA.</summary>
[Collection("ViewLoader container")]
public sealed class ViewLoaderTests
{
    /// <summary>Multiple view models share their dependency but keep separate identities.</summary>
    /// <returns>The test completion task.</returns>
    [Fact]
    public async Task MultipleInstancesReceiveConstructorDependencies()
    {
        await OnStaThread(() =>
        {
            var dependency = new LoaderDependency();
            DMContainer.RegisterSingleton(dependency);
            var name = typeof(InjectedLoaderView).FullName!;

            var first = ViewLoader.LoadViewWithViewModel(name, false);
            var second = ViewLoader.LoadViewWithViewModel(name, false);

            var firstVm = Assert.IsType<InjectedLoaderViewModel>(first.FrameworkView!.DataContext);
            var secondVm = Assert.IsType<InjectedLoaderViewModel>(second.FrameworkView!.DataContext);
            Assert.Same(dependency, firstVm.Dependency);
            Assert.Same(dependency, secondVm.Dependency);
            Assert.NotSame(firstVm, secondVm);
        });
    }

    /// <summary>A failed registration must not be masked by a default constructor.</summary>
    /// <returns>The test completion task.</returns>
    [Fact]
    public async Task FailedRegisteredViewFactoryDoesNotFallBackToDefaultConstructor()
    {
        await OnStaThread(() =>
        {
            FailingLoaderView.ConstructionCount = 0;
            DMContainer.Register<FailingLoaderView>(() => throw new InvalidOperationException("View dependency failed."));

            var result = ViewLoader.LoadViewWithViewModel(typeof(FailingLoaderView).FullName!, true);

            Assert.Equal(0, FailingLoaderView.ConstructionCount);
            var error = Assert.IsType<TextBlock>(result.FrameworkView);
            Assert.Contains("View dependency failed.", error.Text);
        });
    }

    private static Task OnStaThread(Action action)
    {
        var completion = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var thread = new Thread(() =>
        {
            try
            {
                DMContainer.Reset();
                try { action(); }
                finally { DMContainer.Reset(); }
                completion.SetResult();
            }
            catch (Exception exception) { completion.SetException(exception); }
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        return completion.Task;
    }
}

/// <summary>Shared dependency for the view loader fixture.</summary>
public sealed class LoaderDependency { }
/// <summary>View resolved by the naming convention.</summary>
public sealed class InjectedLoaderView : UserControl { }
/// <summary>View model with a required dependency.</summary>
public sealed class InjectedLoaderViewModel(LoaderDependency dependency) : ViewModelBase
{
    /// <summary>Gets the dependency injected into this view model.</summary>
    public LoaderDependency Dependency { get; } = dependency;
}
/// <summary>Detects fallback construction after a factory failure.</summary>
public sealed class FailingLoaderView : UserControl
{
    /// <summary>Counts constructor calls.</summary>
    public static int ConstructionCount { get; set; }
    /// <summary>Detects fallback construction after a factory failure.</summary>
    public FailingLoaderView() => ConstructionCount++;
}

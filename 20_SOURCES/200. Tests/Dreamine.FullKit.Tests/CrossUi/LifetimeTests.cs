using System.ComponentModel;
using System.Runtime.CompilerServices;
using SampleCrossUi.Shared.Services;
using SampleCrossUi.Shared.ViewModels;
using Xunit;

namespace Dreamine.FullKit.Tests.CrossUi;

/// <summary>Checks subscriber lifetime with independently rooted publishers.</summary>
public sealed class LifetimeTests
{
    private static object Publisher(int kind) => kind switch
    {
        0 => new CounterEvent(new CounterService()),
        1 => new LightBulbEvent(new LightBulbModel()),
        _ => new ControlsEvent()
    };

    private static INotifyPropertyChanged Subscribe(object source) => source switch
    {
        CounterEvent c => new CounterViewModel(c),
        LightBulbEvent l => new LightBulbViewModel(l),
        _ => new ControlsViewModel((ControlsEvent)source)
    };

    private static void Publish(object source)
    {
        switch (source)
        {
            case CounterEvent c: c.Increment(); break;
            case LightBulbEvent l: l.Toggle(); break;
            case ControlsEvent f: f.ClickMe(); break;
        }
    }

    [MethodImpl(MethodImplOptions.NoInlining)]
    private static WeakReference Create(object source, bool close)
    {
        var vm = Subscribe(source);
        if (close && vm is IDisposable owner)
        {
            owner.Dispose();
            owner.Dispose();
        }
        return new WeakReference(vm);
    }

    /// <summary>Releases only the subscriber and retains a positive control.</summary>
    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(3)]
    [InlineData(4)]
    public void RootedPublisher(int group)
    {
        var roots = Enumerable.Range(0, 12).Select(i =>
            Publisher(group switch { 3 => 1 + i % 2, 4 => i % 3, _ => group })).ToArray();
        var held = roots.Select(source => Create(source, false)).ToArray();
        var released = roots.Select(source => Create(source, true)).ToArray();
        GC.Collect();
        GC.WaitForPendingFinalizers();
        GC.Collect();
        int alive = released.Count(w => w.IsAlive);
        int control = held.Count(w => w.IsAlive);
        GC.KeepAlive(roots);
        Assert.True(control == 12 && alive == 0, $"group={group} held={control}/12 retained={alive}/12");
    }

    /// <summary>Disposing one VM must preserve its sibling and the notification sequence.</summary>
    [Theory]
    [InlineData(0, "Count")]
    [InlineData(1, "IsOn,ToggleCount,StatusText")]
    [InlineData(2, "ClickCount,StatusMessage,SelectedRadio,LedIsOn,LedIsPulse,TextInput,Password")]
    public void SharedPublisher(int kind, string expected)
    {
        object source = Publisher(kind);
        var a = Subscribe(source);
        var b = Subscribe(source);
        var first = new List<string?>();
        var second = new List<string?>();
        a.PropertyChanged += (_, e) => first.Add(e.PropertyName);
        b.PropertyChanged += (_, e) => second.Add(e.PropertyName);
        Publish(source);
        Assert.Equal(expected, string.Join(",", first));
        first.Clear();
        second.Clear();
        (a as IDisposable)?.Dispose();
        (a as IDisposable)?.Dispose();
        Publish(source);
        Assert.Empty(first);
        Assert.Equal(expected, string.Join(",", second));
        (b as IDisposable)?.Dispose();
        GC.KeepAlive(a);
    }
}

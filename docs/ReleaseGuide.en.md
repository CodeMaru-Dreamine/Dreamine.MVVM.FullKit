# Supported release scope and installation

[한국어](ReleaseGuide.ko.md) · [Release notes](ReleaseNotes.en.md)

## Release boundary

This source integration pins seven already published library revisions. It does not publish another NuGet version. The Windows-oriented Dreamine.MVVM.FullKit metapackage remains 1.0.9; it is not a Unity package and its historical dependencies are not silently rewritten.

| Package | Version | Released source commit |
|---|---|---|
|[Dreamine.MVVM.Interfaces](https://www.nuget.org/packages/Dreamine.MVVM.Interfaces/1.1.0)|1.1.0|[52a2503b0b38](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Interfaces/commit/52a2503b0b38fed961d824bcbabd3bb988d81f8c)|
|[Dreamine.MVVM.ViewModels](https://www.nuget.org/packages/Dreamine.MVVM.ViewModels/1.1.0)|1.1.0|[de490a0494f1](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.ViewModels/commit/de490a0494f1c1e5de78b3bd8a0c67b1cf0978fd)|
|[Dreamine.MVVM.Generators](https://www.nuget.org/packages/Dreamine.MVVM.Generators/1.1.0)|1.1.0|[71ad51ec25b5](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Generators/commit/71ad51ec25b53b80933bf536efb6905a42bce5e9)|
|[Dreamine.MVVM.Locators](https://www.nuget.org/packages/Dreamine.MVVM.Locators/1.1.0)|1.1.0|[1f42a7ba3269](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Locators/commit/1f42a7ba3269bded1efeff7ca99b82028ef7d3fe)|
|[Dreamine.MVVM.Core](https://www.nuget.org/packages/Dreamine.MVVM.Core/1.1.0)|1.1.0|[69fe251f6dfd](https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.Core/commit/69fe251f6dfd5d80e432f50c3fe6f7afa5ce7361)|
|[Dreamine.Hybrid.Wpf](https://www.nuget.org/packages/Dreamine.Hybrid.Wpf/1.0.4)|1.0.4|[6732a11fe90d](https://github.com/CodeMaru-Dreamine/Dreamine.Hybrid.Wpf/commit/6732a11fe90d0e828b724c8a718764edf745ea72)|
|[Dreamine.UI.Wpf.Controls](https://www.nuget.org/packages/Dreamine.UI.Wpf.Controls/1.1.0)|1.1.0|[41664ba870f6](https://github.com/CodeMaru-Dreamine/Dreamine.UI.Wpf.Controls/commit/41664ba870f6da74575bec585953ab13af65188c)|

## Platform and validation scope

| Area | Release disposition | Evidence boundary |
|---|---|---|
| Portable interfaces, ViewModels, locator and core | Released versions above | Individual net8.0/netstandard2.1 assemblies, .NET 8/9 consumers and stable SDK 10 validation. A compatible TFM does not certify every runtime. |
| Source generator | Released 1.1.0 | Existing generator/output compatibility checks; no new lifecycle generator. |
| WPF / Hybrid.Wpf / WPF controls | Released desktop scope | Windows Release builds, product tests and integration regressions. Requires the corresponding runtime and WebView2 where applicable. |
| WinForms / Blazor | Existing adapters retained | CrossUi ownership changes and existing regression/build checks; no blanket version bump for unrelated libraries. |
| MAUI | Existing adapter retained | Earlier Release build and 17 tests. No claim of physical Android/iOS application validation. |
| Unity uGUI / UI Toolkit | Deferred; no GA package | PoC excluded. Intermittent Mono/IL2CPP retention and engine reference roots remain cause unknown. |
| Unity Android | Deferred | Default GameActivity instability unresolved; ARM64 physical device unverified. ARM64 translation on an x86_64 emulator is not physical-device verification. |

The earlier representative record is 897 passing tests (558 FullKit, 303 individual libraries, 17 MAUI, 19 Unity). Unity tests are historical evidence, not Unity GA approval. Remote CI and repeated memory cycles overlap other records and must not be added to this total. The current integration must pass existing CI and Sonar Quality Gate before merge/release.

The recorded FullKit Sonar baseline is reliability/security/maintainability A and 85.8% coverage. Separate product DLL coverage was Hybrid.Wpf 339/371 lines (91.37%) and Controls 3111/3447 (90.25%); these scopes differ. Gate thresholds and analysis exclusions are unchanged.

## Install and pin

Install required individual packages. Do not install the WPF FullKit bundle into Unity or other non-Windows targets.

    dotnet add YourApp.csproj package Dreamine.MVVM.Core --version 1.1.0
    dotnet add YourApp.csproj package Dreamine.MVVM.Generators --version 1.1.0

For Windows WPF applications only, when required:

    dotnet add YourApp.csproj package Dreamine.Hybrid.Wpf --version 1.0.4
    dotnet add YourApp.csproj package Dreamine.UI.Wpf.Controls --version 1.1.0
    dotnet restore YourApp.csproj

Keep generators as build-time analyzers using the existing package/project reference pattern; do not copy them into runtime plugin folders. Use a consistent tested portable dependency set. Do not mix the experimental merged Bridge DLL with individual Dreamine assemblies defining the same types.

For source, clone recursively and select the published source-release tag shown on GitHub Releases. Keep pinned gitlinks, without blanket submodule remote updates:

    git clone --recursive https://github.com/CodeMaru-Dreamine/Dreamine.MVVM.FullKit.git
    cd Dreamine.MVVM.FullKit
    git switch --detach <source-release-tag>
    git submodule update --init --recursive

GitHub automatic source archives do not embed submodule contents. Use the recursive checkout. CI uses stable SDK 8.0.428, 9.0.315 and 10.0.405; no preview SDK is required. Follow existing CI for ontology/documentation prerequisites and regression commands.

## Upgrade and rollback

1. Preserve application source revision, package references/lock file and deployed artifacts.
2. Pin selected versions above, restore, build and run application regressions. Retain platform-specific dispatcher/binding and DI ownership policies.
3. CrossUi CounterViewModel, LightBulbViewModel and ControlsViewModel now implement IDisposable. Their direct owner disposes them at final teardown. Hiding/disabling only detaches bindings. A view must not dispose a borrowed shared ViewModel/service/event. Framework DI-container lifetime policy is unchanged.
4. Roll back to recorded application/package revisions, restore and redeploy previous artifacts. Do not overwrite/delete public packages or tags. For source rollback restore the exact older gitlinks too.

## Known limitations

Long-lived Event subscriptions in the three sample ViewModels were a sample ownership defect; explicit unsubscribe/Dispose fixes were validated. This does not establish the cause of separate intermittent Unity retention. Initial Mono six-object and later Native observations remain distinct.

Memory API differences remain failed measurement observations. Non-atomic sampling is a limitation, not a proved explanation of every discrepancy. Captured profiler/native graphs neither establish the missing runtime root nor prove an engine/framework defect. No extra GC workaround, weak-reference workaround or relaxed criterion is included.

PoC/reproduction sources, logs, dumps, snapshots, IDs and failed run records are preserved privately, not shipped as production binaries. Additional patch comparisons, root tracing and repeated experiments were stopped at closure. Separate HighPerformance research is unshipped and excluded from product release totals.

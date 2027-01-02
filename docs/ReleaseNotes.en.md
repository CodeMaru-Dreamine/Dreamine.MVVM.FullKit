# FullKit supported-source integration — 2027-01-02

[한국어](ReleaseNotes.ko.md) · [Scope and installation](ReleaseGuide.en.md)

This is a source release, distinct from NuGet versions. Existing NuGet packages are not republished.

- Pin seven independently released libraries to their published revisions.
- Integrate previously validated CrossUi ownership changes: final Dispose unsubscribes Counter/LightBulb/Controls events; direct desktop owners clean up, while temporary view detachment retains shared ViewModels.
- Preserve independent portable assemblies, framework public APIs and source-generator behavior.
- Include existing WPF regressions and ontology/graph corrections. Historical failure records remain preserved.
- Retain selective FullKit ci.yml OIDC publishing. Source tags do not bulk-publish packages. No secret, gate, exclusion or package version changes.
- Exclude experimental Unity. Intermittent retention, API differences, unknown runtime roots, default Android GameActivity stability and physical ARM64 verification remain unresolved/deferred.
- Exclude separate HighPerformance research.

The guide records exact package commits, platforms, install/upgrade/rollback. Normal GitHub checks record required integration CI and Sonar. Complete source reproduction requires recursive submodule checkout.

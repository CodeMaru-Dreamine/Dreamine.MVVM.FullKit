using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Xml.Linq;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;

/// <summary>Creates the deterministic structural input for the existing bilingual enrichment pipeline.</summary>
internal sealed class RepositoryScan
{
    private readonly List<object> _nodes = [];
    private readonly List<object> _edges = [];
    private readonly List<object> _files = [];
    private readonly Dictionary<string, object> _fingerprints = new(StringComparer.Ordinal);
    private readonly Dictionary<string, string> _projects = new(StringComparer.OrdinalIgnoreCase);
    private readonly List<object> _domains = [];
    private readonly List<object> _references = [];
    private readonly List<string> _ids = [];
    private readonly string _root;
    private readonly Func<string, string, bool> _generated;

    internal RepositoryScan(string root, Func<string, string, bool> generated)
    {
        _root = Path.GetFullPath(root);
        _generated = generated;
    }

    internal async Task RunAsync(Func<string, bool> excluded)
    {
        var input = Path.Combine(_root, "20_SOURCES");
        var output = Path.Combine(_root, ".ua");
        var paths = Directory.EnumerateFiles(input, "*", new EnumerationOptions
            {
                RecurseSubdirectories = true, AttributesToSkip = FileAttributes.ReparsePoint,
                IgnoreInaccessible = false
            })
            .Select(Relative)
            .Where(item => !excluded(item) && !IsOutput(item) && IsSource(item))
            .Order(StringComparer.Ordinal).ToArray();

        var projects = paths.Where(item => item.EndsWith(".csproj", StringComparison.OrdinalIgnoreCase)).ToArray();
        foreach (var file in projects)
            _projects[file] = Path.GetFileNameWithoutExtension(file);
        foreach (var file in projects)
            ReadProject(file);
        foreach (var file in paths)
            await ReadInputAsync(file);

        var project = new
        {
            name = "Dreamine.MVVM.FullKit",
            languages = new[] { "C#", "XAML", "Razor" },
            frameworks = new[] { ".NET" },
            description = "Project references, source declarations and containment from a repository scan.",
            analyzedAt = DateTimeOffset.UtcNow, gitCommitHash = Environment.GetEnvironmentVariable("GITHUB_SHA") ?? ""
        };
        Directory.CreateDirectory(Path.Combine(output, "intermediate"));
        var layers = new[] { new { id = "repository", name = "Source", description = project.description, nodeIds = _ids } };
        await SaveAsync(Path.Combine(output, "intermediate", "scan-result.json"), new { files = _files });
        await SaveAsync(Path.Combine(output, "fingerprints.json"), new { files = _fingerprints });
        await SaveAsync(Path.Combine(output, "knowledge-graph.json"),
            new { version = "1.0.0", project, nodes = _nodes, edges = _edges, layers, tour = Array.Empty<object>() });
        await SaveAsync(Path.Combine(output, "domain-graph.json"),
            new { version = "1.0.0", project, nodes = _domains, edges = _references, layers = Array.Empty<object>(), tour = Array.Empty<object>() });
        Console.WriteLine($"Inventory files={_files.Count} nodes={_nodes.Count} projectReferences={_references.Count}");
    }

    private static bool IsOutput(string path) =>
        path.Split('/').Any(segment => segment is "Library" or "Builds" or "Temp" or "Logs" or "wwwroot" or "UserSettings");

    private static bool IsSource(string path) =>
        Path.GetExtension(path).ToLowerInvariant() is ".cs" or ".csproj" or ".razor" or ".xaml" or ".md";

    private string Relative(string path) => Path.GetRelativePath(_root, path).Replace('\\', '/');

    private void ReadProject(string file)
    {
        string fullPath = Path.Combine(_root, file);
        var xml = XDocument.Load(fullPath);
        var name = _projects[file];
        var words = name.Split('.', '-', '_');
        string summary = xml.Descendants().FirstOrDefault(item => item.Name.LocalName == "Description")?.Value
            ?? $"{name} project in {file.Split('/')[1]}.";
        _domains.Add(new { id = $"domain:{file}", type = "domain", name, summary, tags = words, complexity = "simple" });
        foreach (var reference in xml.Descendants().Where(item => item.Name.LocalName == "ProjectReference"))
        {
            var include = reference.Attribute("Include")?.Value;
            if (string.IsNullOrWhiteSpace(include) || include.Contains('$')) continue;
            string other = Relative(Path.GetFullPath(include.Replace('\\', '/'), Path.GetDirectoryName(fullPath)!));
            if (_projects.ContainsKey(other))
                _references.Add(Edge($"domain:{file}", $"domain:{other}", "depends_on", "MSBuild ProjectReference"));
        }
    }

    private async Task ReadInputAsync(string file)
    {
        var name = Path.GetFileName(file);
        var extension = Path.GetExtension(file).ToLowerInvariant();
        string type = extension switch { ".csproj" => "config", ".md" => "document", _ => "file" };
        var fileId = $"{type}:{file}";
        var source = await File.ReadAllTextAsync(Path.Combine(_root, file));
        string language = extension switch { ".cs" => "csharp", ".xaml" => "xaml", ".razor" => "razor", _ => extension[1..] };
        _files.Add(new { path = file, language, lines = source.Count(ch => ch == '\n') + 1 });
        string category = file.Split('/')[1];
        string summary = file.Contains("/010. App/", StringComparison.Ordinal)
            ? $"{name} 파일은 애플리케이션 프로젝트의 {language} 소스입니다."
            : $"{name} 파일은 {category} 영역에 속합니다.";
        AddNode(fileId, type, name, file, summary, []);
        var methods = new List<object>();
        _fingerprints[file] = new { hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(source))), functions = methods };
        if (extension != ".cs" || _generated(file, source)) return;

        var tree = CSharpSyntaxTree.ParseText(source, new CSharpParseOptions(LanguageVersion.Latest), file);
        var root = await tree.GetRootAsync();
        foreach (var member in root.DescendantNodes().OfType<MemberDeclarationSyntax>())
        {
            if (member is BaseTypeDeclarationSyntax declaration and not ExtensionBlockDeclarationSyntax)
            {
                AddMember(declaration, file, fileId, "class", declaration.Identifier.ValueText);
            }
            else if (member is MethodDeclarationSyntax or ConstructorDeclarationSyntax)
            {
                var method = (BaseMethodDeclarationSyntax)member;
                string identifier = method is MethodDeclarationSyntax normal
                    ? normal.Identifier.ValueText : ((ConstructorDeclarationSyntax)method).Identifier.ValueText;
                methods.Add(new { name = identifier, @params = method.ParameterList.Parameters.Select(p => p.Identifier.ValueText).ToArray() });
                AddMember(member, file, fileId, "function", identifier);
            }
        }
    }

    private void AddMember(MemberDeclarationSyntax member, string path, string parent, string type, string name)
    {
        FileLinePositionSpan location = member.GetLocation().GetLineSpan();
        int start = location.StartLinePosition.Line + 1;
        int end = location.EndLinePosition.Line + 1;
        var id = $"{type}:{path}:{name}:{start}:{location.StartLinePosition.Character}";
        var summary = type == "function" ? $"{name} 메서드 선언" : $"{name} 형식 선언";
        AddNode(id, type, name, path, summary, [start, end]);
        _edges.Add(Edge(parent, id, "contains", "Roslyn declaration"));
    }

    private void AddNode(string id, string type, string name, string filePath, string summary, int[] lineRange)
    {
        _ids.Add(id);
        _nodes.Add(new { id, type, name, filePath, lineRange, summary, tags = Array.Empty<string>(), complexity = "moderate" });
    }

    private static object Edge(string source, string target, string type, string description) =>
        new { source, target, type, description, direction = "forward", weight = 1 };

    private static async Task SaveAsync(string path, object graph)
    {
        await using Stream file = File.Create(path);
        await JsonSerializer.SerializeAsync(file, graph);
    }
}

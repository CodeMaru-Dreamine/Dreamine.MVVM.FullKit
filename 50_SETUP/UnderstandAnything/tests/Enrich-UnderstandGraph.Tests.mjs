// Run with the same Node executable as Build-RepositoryEvidence.ps1.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const tool = fileURLToPath(new URL("../Enrich-UnderstandGraph.mjs", import.meta.url));
const files = [];
const graph = { project: {}, nodes: [], edges: [] };

// Line ranges model the input produced by the source scanner, including a
// historical anonymous wrapper. No repository artifacts are required.
function source(filePath, lines, declarations) {
  files.push({ path: filePath, text: lines.join("\n") });
  graph.nodes.push({ id: filePath, name: path.basename(filePath), filePath, type: "file" });
  for (const [id, type, name, start, end = start] of declarations) {
    graph.nodes.push({ id, type, name, filePath, lineRange: [start, end] });
  }
}

const cls = "class", fn = "function";
source("Model/Server.cs", [
  "public class Server {",
  "    private TcpListener client;",
  "    private event System.Action Disconnected;",
  "    public void Send() => Disconnected?.Invoke();",
  "    public void Reset() => Clear();",
  "    private void Clear() { }",
  "}",
], [
  ["server", cls, "Server", 1, 7],
  ["dispatch", fn, "Send", 4],
  ["reset", fn, "Reset", 5],
  ["clear", fn, "Clear", 6],
]);
source("998. DEMO/UI/Display.cs", [
  "public class Display {",
  "    public sealed class Listener {",
  "        public void Invoke() { }",
  "        public void Flush() { }",
  "        public void Dispose() { }",
  "    }",
  "}",
], [
  ["display", cls, "Display", 1, 7],
  ["displayListener", cls, "Listener", 2, 6],
  ["invoke", fn, "Invoke", 3],
  ["flush", fn, "Flush", 4],
  ["dispose", fn, "Dispose", 5],
]);
source("200. Tests/LocalTests.cs", [
  "public class LocalTests {",
  "    private sealed class Listener {",
  "        public void Dispose() { }",
  "    }",
  "    public void Publish(System.Action signal) => signal?.Invoke();",
  "}",
], [
  ["tests", cls, "LocalTests", 1, 6],
  ["other", cls, "Listener", 2, 4],
  ["otherDispose", fn, "Dispose", 3],
  ["publish", fn, "Publish", 5],
]);
source("200. Tests/ValidTests.cs", [
  "public class ValidTests {",
  "    public void CanFlush(Display.Listener active) => active.Flush();",
  "    public void CanInvoke(Display.Listener active) => active.Invoke();",
  "}",
], [
  ["valid", cls, "ValidTests", 1, 4],
  ["vflush", fn, "CanFlush", 2],
  ["vinvoke", fn, "CanInvoke", 3],
]);
source("Model/Anonymous.cs", [
  "extension(string s) {",
  "    public void Clear() { }",
  "}",
], [
  ["no-name", cls, "", 1, 3],
  ["clearanon", fn, "Clear", 2],
]);
source("Other/Counter.cs", [
  "public class Counter {",
  "    public void ClearList(System.Collections.Generic.List<int> list) => list.Clear();",
  "}",
], [
  ["counter", cls, "Counter", 1, 3],
  ["list", fn, "ClearList", 2],
]);
source("Model/Panel.cs", [
  "public partial class Panel {",
  "    private void Initialize() { }",
  "}",
], [
  ["panel", cls, "Panel", 1, 3],
  ["initialize", fn, "Initialize", 2],
]);
source("Model/Panel.Other.cs", [
  "public partial class Panel {",
  "    public void Load() => Initialize();",
  "}",
], [
  ["part", cls, "Panel", 1, 3],
  ["load", fn, "Load", 2],
]);
source("Other/RemotePanel.cs", [
  "public partial class RemotePanel {",
  "    public void Reload() => Initialize();",
  "}",
], [
  ["remote", cls, "RemotePanel", 1, 3],
  ["reload", fn, "Reload", 2],
]);
source("Model/Surface.cs", [
  "public class Surface {",
  "    public void Compose() { }",
  "}",
], [
  ["surface", cls, "Surface", 1, 3],
  ["compose", fn, "Compose", 2],
]);
source("998. DEMO/UI/Card.cs", [
  "public class CanvasSurface : Surface { }",
], [
  ["canvas", cls, "CanvasSurface", 1],
]);
source("998. DEMO/UI/Host.cs", [
  "public class Host {",
  "    public void Render(CanvasSurface view) => view.Compose();",
  "    public void Write(Display.Listener listener) => listener.Flush();",
  "}",
], [
  ["host", cls, "Host", 1, 4],
  ["render", fn, "Render", 2],
  ["use", fn, "Write", 3],
]);
source("Model/Endpoints.cs", [
  "public static class Endpoints {",
  "    public static void MapEndpoints(this object app) { }",
  "}",
], [
  ["endpoints", cls, "Endpoints", 1, 3],
  ["map", fn, "MapEndpoints", 2],
]);
source("Other/App.cs", [
  "public class App {",
  "    public void Start() => this.MapEndpoints();",
  "}",
], [
  ["app", cls, "App", 1, 3],
  ["start", fn, "Start", 2],
]);

function enrich(language, root) {
  function write(name, text) {
    const file = path.resolve(root, name);
    assert(file.startsWith(root + path.sep));
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text, { flag: "wx" });
  }
  for (const file of files) write(file.path, file.text);
  write(".ua/knowledge-graph.json", JSON.stringify(graph));
  write(".ua/fingerprints.json", "{}");
  write(".ua/intermediate/scan-result.json", JSON.stringify({ files: files.map(({ path }) => ({ path })) }));
  execFileSync(process.execPath, [tool, root, language], { cwd: root, windowsHide: true });
  return JSON.parse(fs.readFileSync(path.join(root, ".ua", "knowledge-graph.json"), "utf8"));
}

for (const language of ["ko", "en"]) {
  test("Cross-file relationship evidence / " + language, (t) => {
    const parent = fs.realpathSync(os.tmpdir());
    const root = fs.mkdtempSync(path.join(parent, "dreamine-evidence-"));
    t.after(() => {
      assert.equal(path.dirname(fs.realpathSync(root)), parent);
      fs.rmSync(root, { recursive: true });
    });
    const { edges } = enrich(language, root);
    const seen = (type, source, target) => edges.some(e =>
      e.type === type && e.source === source && e.target === target);
    const cases = [
      ["private partial member", seen("calls", "load", "initialize")],
      ["private suffix is not a reference", !seen("calls", "reload", "initialize")],
      ["inherited method", seen("calls", "render", "compose")],
      ["extension method", seen("calls", "start", "map")],
      ["legitimate nested type sample", seen("related", "displayListener", "998. DEMO/UI/Host.cs")],
      ["legitimate nested member sample", seen("related", "flush", "998. DEMO/UI/Host.cs")],
      ["same file", seen("calls", "reset", "clear")],
      ["typed call", seen("calls", "vflush", "flush")],
      ["typed invoke", seen("calls", "vinvoke", "invoke")],
      ["legitimate test edge", seen("tested_by", "invoke", "200. Tests/ValidTests.cs")],
      ["same suffix", !seen("calls", "dispatch", "invoke")],
      ["nested name in a different owner", !seen("calls", "publish", "invoke")],
      ["method to unrelated sibling", !seen("calls", "dispose", "otherDispose") && !seen("calls", "otherDispose", "dispose")],
      ["anonymous type", !seen("calls", "list", "clearanon")],
      ["same nested name class test", !seen("tested_by", "displayListener", "200. Tests/LocalTests.cs")],
      ["same nested name method test", !seen("tested_by", "dispose", "200. Tests/LocalTests.cs")],
      ["same nested name method sample", !seen("related", "otherDispose", "998. DEMO/UI/Display.cs")],
    ];
    t.diagnostic(language + " / " + cases.filter(([, pass]) => pass).length + " / " + cases.length);
    assert.deepEqual(cases.filter(([, pass]) => !pass).map(([name]) => name), []);
  });
}

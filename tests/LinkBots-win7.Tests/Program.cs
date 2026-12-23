using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using LinkBotsWin7;

namespace LinkBotsWin7.Tests
{
    /// <summary>
    /// A tiny self-contained test runner: no test framework packages, so it builds and runs offline
    /// with just the .NET SDK (dotnet run --project tests/LinkBots-win7.Tests). The source stays
    /// C# 6 so it also compiles with the VS2015 toolchain.
    /// </summary>
    internal static class Program
    {
        private static int _passed;
        private static readonly List<string> Failures = new List<string>();

        private static void Check(bool condition, string name)
        {
            if (condition) { _passed++; }
            else { Failures.Add(name); Console.WriteLine("FAIL: " + name); }
        }

        private static int Main()
        {
            var temp = Path.Combine(Path.GetTempPath(), "linkbotswin7-tests-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(temp);
            try
            {
                Run(temp);
            }
            finally
            {
                try { Directory.Delete(temp, true); } catch { }
            }
            Console.WriteLine(_passed + " passed, " + Failures.Count + " failed");
            return Failures.Count == 0 ? 0 : 1;
        }

        private static void Run(string temp)
        {
            // ---- DshOutput ----
            Check(DshOutput.FindAuthenticatedUrl("dsh web: http://127.0.0.1:3600/?token=abc") == "http://127.0.0.1:3600/?token=abc",
                "FindAuthenticatedUrl parses the dsh web URL line");
            Check(DshOutput.FindAuthenticatedUrl("some prefix dsh web: http://127.0.0.1:3600/?token=abc") == "http://127.0.0.1:3600/?token=abc",
                "FindAuthenticatedUrl finds the URL after a prefix");
            Check(DshOutput.FindAuthenticatedUrl("dsh web: http://127.0.0.1:3600/?token=abc   ") == "http://127.0.0.1:3600/?token=abc",
                "FindAuthenticatedUrl drops trailing whitespace");
            Check(DshOutput.FindAuthenticatedUrl("nothing to see here") == null, "FindAuthenticatedUrl ignores other lines");
            Check(DshOutput.FindAuthenticatedUrl("") == null, "FindAuthenticatedUrl ignores an empty line");
            Check(DshOutput.FindAuthenticatedUrl(null) == null, "FindAuthenticatedUrl tolerates null");

            Check(DshOutput.IsLoopbackUrl("http://127.0.0.1:3600/?token=x"), "IsLoopbackUrl accepts 127.0.0.1");
            Check(DshOutput.IsLoopbackUrl("http://localhost:3600/"), "IsLoopbackUrl accepts localhost");
            Check(!DshOutput.IsLoopbackUrl("https://example.com/"), "IsLoopbackUrl rejects a remote URL");
            Check(!DshOutput.IsLoopbackUrl("not a url"), "IsLoopbackUrl rejects a non-URL");
            Check(!DshOutput.IsLoopbackUrl(null), "IsLoopbackUrl rejects null");

            Check(DshOutput.Redact("dsh web: http://127.0.0.1:3600/?token=secret123") == "dsh web: http://127.0.0.1:3600/?token=<hidden>",
                "Redact hides the token");
            Check(DshOutput.Redact("no token here") == "no token here", "Redact leaves other text alone");
            Check(DshOutput.Redact(null) == "", "Redact tolerates null");
            Check(DshOutput.Redact("http://user:pass@example.com/x") == "http://<hidden>@example.com/x",
                "Redact hides basic-auth credentials");

            // ---- HostPort ----
            Check(HostPort.Parse("{\"port\":3600}") == 3600, "HostPort.Parse reads the port");
            Check(HostPort.Parse("{\"port\":0}") == null, "HostPort.Parse rejects 0");
            Check(HostPort.Parse("{\"port\":70000}") == null, "HostPort.Parse rejects out of range");
            Check(HostPort.Parse("{}") == null, "HostPort.Parse misses a missing port");
            Check(HostPort.Parse("not json") == null, "HostPort.Parse tolerates junk");
            Check(HostPort.Parse(null) == null, "HostPort.Parse tolerates null");

            var portFile = Path.Combine(temp, "host-port.json");
            File.WriteAllText(portFile, "{\"port\":12345}\n");
            var pickedSame = HostPort.Pick(portFile, p => p == 12345, () => 23456);
            Check(pickedSame == 12345, "HostPort.Pick reuses a saved free port");
            Check(HostPort.Parse(File.ReadAllText(portFile)) == 12345, "HostPort.Pick leaves the file when the port is reused");
            var pickedNew = HostPort.Pick(portFile, p => false, () => 23456);
            Check(pickedNew == 23456, "HostPort.Pick takes a new port when the saved one is busy");
            Check(HostPort.Parse(File.ReadAllText(portFile)) == 23456, "HostPort.Pick saves the new port");
            var freshFile = Path.Combine(temp, "sub", "host-port.json");
            Check(HostPort.Pick(freshFile, p => false, () => 30000) == 30000, "HostPort.Pick writes a missing port file");
            Check(File.Exists(freshFile), "HostPort.Pick creates the folder for the port file");

            // ---- ShellPaths ----
            var rt = Path.Combine(temp, "rt");
            Directory.CreateDirectory(Path.Combine(rt, "node_modules", "@deepseek-ai", "dsh"));
            File.WriteAllText(Path.Combine(rt, "node_modules", "@deepseek-ai", "dsh", "package.json"), "{}");
            Check(ShellPaths.IsRuntimeDir(rt), "IsRuntimeDir finds an unpacked DSH runtime");
            Check(!ShellPaths.IsRuntimeDir(temp), "IsRuntimeDir rejects a folder without the runtime");
            Check(ShellPaths.FindRuntimeDir(new[] { Path.Combine(temp, "nope"), rt }) == Path.GetFullPath(rt),
                "FindRuntimeDir returns the first candidate that is a runtime");
            Check(ShellPaths.FindRuntimeDir(new[] { Path.Combine(temp, "nope") }) == null, "FindRuntimeDir returns null when nothing matches");
            Check(ShellPaths.RuntimeCandidates("D:\\x\\app").GetEnumerator().MoveNext(), "RuntimeCandidates is non-empty");

            Check(ShellPaths.DshHome("C:\\appdata", null) == Path.Combine("C:\\appdata", "data"), "DshHome defaults under appData");
            Check(ShellPaths.DshHome("C:\\appdata", "D:\\mydsh") == "D:\\mydsh", "DshHome honours the override");
            Check(ShellPaths.DefaultDshHome("D:\\LinkBots\\app", "C:\\appdata") == "D:\\LinkBots\\data",
                "DefaultDshHome: the app folder gets its data sibling");
            Check(ShellPaths.DefaultDshHome("D:\\LinkBots\\app\\", "C:\\appdata") == "D:\\LinkBots\\data",
                "DefaultDshHome tolerates a trailing separator");
            Check(ShellPaths.DefaultDshHome("C:\\dev\\dist", "C:\\appdata") == Path.Combine("C:\\appdata", "data"),
                "DefaultDshHome falls back to appData for a non-app folder");
            Check(ShellPaths.Workspace("D:\\mydsh", null) == Path.Combine("D:\\mydsh", "workspace"), "Workspace defaults under the DSH home");
            Check(ShellPaths.Workspace("D:\\mydsh", "E:\\ws") == "E:\\ws", "Workspace honours the override");
            Check(ShellPaths.AppData("E:\\state") == "E:\\state", "AppData honours the override");
            Check(ShellPaths.PrimaryRuntimeDir("D:\\x\\app") == Path.Combine("D:\\x\\app", "runtime", "primary-runtime"),
                "PrimaryRuntimeDir points at runtime\\primary-runtime");
            Check(ShellPaths.PwshDir("D:\\x\\app") == Path.Combine("D:\\x\\app", "runtime", "pwsh"), "PwshDir points at runtime\\pwsh");

            var appDir = Path.Combine(temp, "app");
            Directory.CreateDirectory(Path.Combine(appDir, "runtime", "primary-runtime", "dependencies", "node", "bin"));
            File.WriteAllText(Path.Combine(appDir, "runtime", "primary-runtime", "dependencies", "node", "bin", "node.exe"), "");
            Check(ShellPaths.FindNodeExe(appDir, "") == Path.Combine(appDir, "runtime", "primary-runtime", "dependencies", "node", "bin", "node.exe"),
                "FindNodeExe finds the bundled node.exe first");
            var pathDir = Path.Combine(temp, "onpath");
            Directory.CreateDirectory(pathDir);
            File.WriteAllText(Path.Combine(pathDir, "node.exe"), "");
            Check(ShellPaths.FindNodeExe(Path.Combine(temp, "emptyapp"), pathDir) == Path.Combine(pathDir, "node.exe"),
                "FindNodeExe falls back to node.exe on PATH");
            Check(ShellPaths.FindNodeExe(Path.Combine(temp, "emptyapp"), "") == null, "FindNodeExe returns null when there is none");

            // WebView2 Fixed Version folder: env override > %LOCALAPPDATA%\WebView2\<version> > beside the exe.
            var emptyLocal = Path.Combine(temp, "empty-localappdata");
            var wv = Path.Combine(appDir, "WebView2");
            Directory.CreateDirectory(wv);
            File.WriteAllText(Path.Combine(wv, "msedgewebview2.exe"), "");
            Check(ShellPaths.FindWebView2Dir(appDir, n => null, emptyLocal) == Path.GetFullPath(wv),
                "FindWebView2Dir finds the bundled Fixed Version runtime beside the exe");
            Check(ShellPaths.FindWebView2Dir(Path.Combine(temp, "noapp"), n => null, emptyLocal) == null,
                "FindWebView2Dir returns null when there is no runtime");
            var sharedLocal = Path.Combine(temp, "localappdata");
            var sharedWv = Path.Combine(sharedLocal, "WebView2", "109.0.1518.78");
            Directory.CreateDirectory(sharedWv);
            File.WriteAllText(Path.Combine(sharedWv, "msedgewebview2.exe"), "");
            Check(ShellPaths.FindWebView2Dir(Path.Combine(temp, "noapp"), n => null, sharedLocal) == Path.GetFullPath(sharedWv),
                "FindWebView2Dir finds the shared %LOCALAPPDATA%\\WebView2\\109.0.1518.78 runtime");
            Check(ShellPaths.FindWebView2Dir(appDir, n => n == "LOCALAPPDATA" ? sharedLocal : null) == Path.GetFullPath(sharedWv),
                "FindWebView2Dir prefers the shared %LOCALAPPDATA% runtime over the bundled copy");
            var wvOverride = Path.Combine(temp, "wv-override");
            Directory.CreateDirectory(wvOverride);
            File.WriteAllText(Path.Combine(wvOverride, "msedgewebview2.exe"), "");
            Check(ShellPaths.FindWebView2Dir(Path.Combine(temp, "noapp"), n => n == "LINKBOTS_WIN7_WEBVIEW2_DIR" ? wvOverride : null, sharedLocal) == Path.GetFullPath(wvOverride),
                "FindWebView2Dir honours LINKBOTS_WIN7_WEBVIEW2_DIR over the shared copy");

            // ---- DshHost argument building (no ArgumentList in .NET Framework) ----
            Check(DshHost.QuoteArgument("plain") == "plain", "QuoteArgument leaves a plain argument alone");
            Check(DshHost.QuoteArgument("a b") == "\"a b\"", "QuoteArgument quotes a space");
            Check(DshHost.QuoteArgument("") == "\"\"", "QuoteArgument quotes an empty argument");
            Check(DshHost.QuoteArgument("a\"b") == "\"a\\\"b\"", "QuoteArgument escapes an embedded quote");
            var hostOptions = new DshHostOptions
            {
                CliJs = "D:\\my app\\runtime\\node_modules\\@deepseek-ai\\dsh\\lib\\bin.js",
                Profile = "linkbot",
                Port = 1234,
            };
            var args = DshHost.BuildArguments(hostOptions);
            Check(args.Contains("\"D:\\my app\\runtime\\node_modules\\@deepseek-ai\\dsh\\lib\\bin.js\""),
                "BuildArguments quotes the CLI path with spaces");
            Check(args.Contains("--profile linkbot") && args.Contains("--port 1234") && args.EndsWith("--no-open"),
                "BuildArguments passes profile, port and --no-open");
            Check(new DshHostOptions().Profile == "linkbot", "DshHostOptions defaults to the linkbot profile");

            // ---- ProfileBootstrap ----
            var home = Path.Combine(temp, "dshhome");
            Check(ProfileBootstrap.Ensure(home), "ProfileBootstrap writes a missing profile");
            var manifestText = File.ReadAllText(Path.Combine(home, "profiles", "linkbot", "package.json"));
            Check(manifestText.Contains("@deepseek-ai/dsh-base") && manifestText.Contains("@deepseek-ai/dsh-web-app"),
                "ProfileBootstrap manifest carries the base and web-app bundles");
            Check(File.Exists(Path.Combine(home, "profiles", "linkbot", "cordis.patch.yml")), "ProfileBootstrap writes the patch layer");
            Check(File.Exists(Path.Combine(home, "profiles", "linkbot", "pnpm-workspace.yaml")), "ProfileBootstrap writes pnpm-workspace.yaml");
            Check(!ProfileBootstrap.Ensure(home), "ProfileBootstrap is a no-op on an existing profile");

            // ---- ProfileBootstrap.EnsureBotsWorkspace ----
            var botsHome = Path.Combine(temp, "dshhome-bots");
            ProfileBootstrap.Ensure(botsHome, FactorySeed.Bundles);
            Check(ProfileBootstrap.EnsureBotsWorkspace(botsHome, @"D:\LinkBots\data\workspace"), "EnsureBotsWorkspace writes the dsh-bots workspace entry");
            var botsPatch = File.ReadAllText(Path.Combine(botsHome, "profiles", "linkbot", "cordis.patch.yml"));
            Check(botsPatch.Contains("- id: bots") && botsPatch.Contains("workdir: 'D:/LinkBots/data/workspace'"),
                "EnsureBotsWorkspace points the bots workdir at the workspace root");
            Check(botsPatch.Contains("enabled: true") && botsPatch.Contains("workdirs: {}"),
                "EnsureBotsWorkspace repeats the plugin's whole config object (enabled, workdirs)");
            Check(!botsPatch.Contains("[]"), "EnsureBotsWorkspace replaces the [] placeholder");
            Check(!ProfileBootstrap.EnsureBotsWorkspace(botsHome, @"D:\LinkBots\data\workspace"), "EnsureBotsWorkspace is a no-op once the entry is there");
            var ownBotsHome = Path.Combine(temp, "dshhome-bots-own");
            ProfileBootstrap.Ensure(ownBotsHome);
            var ownBotsPatch = Path.Combine(ownBotsHome, "profiles", "linkbot", "cordis.patch.yml");
            File.WriteAllText(ownBotsPatch, "- id: bots\n  config:\n    workdir: 'C:/mine'\n");
            Check(!ProfileBootstrap.EnsureBotsWorkspace(ownBotsHome, @"D:\LinkBots\data\workspace"), "EnsureBotsWorkspace leaves a user's own id: bots entry alone");
            Check(File.ReadAllText(ownBotsPatch).Contains("C:/mine"), "EnsureBotsWorkspace keeps the user's own id: bots patch");
            var addBotsHome = Path.Combine(temp, "dshhome-bots-add");
            ProfileBootstrap.Ensure(addBotsHome);
            var addBotsPatch = Path.Combine(addBotsHome, "profiles", "linkbot", "cordis.patch.yml");
            File.WriteAllText(addBotsPatch, "- id: llm-pi-ai\n  config: {}\n");
            Check(ProfileBootstrap.EnsureBotsWorkspace(addBotsHome, @"D:\LinkBots\data\workspace"), "EnsureBotsWorkspace appends to a patch layer that has other entries");
            Check(File.ReadAllText(addBotsPatch).Contains("- id: llm-pi-ai") && File.ReadAllText(addBotsPatch).Contains("- id: bots"),
                "EnsureBotsWorkspace keeps the existing entries and adds the bots one");
            var indentedHome = Path.Combine(temp, "dshhome-bots-indented");
            ProfileBootstrap.Ensure(indentedHome);
            var indentedPatch = Path.Combine(indentedHome, "profiles", "linkbot", "cordis.patch.yml");
            File.WriteAllText(indentedPatch, "- id: something\n  config:\n    items: []\n");
            Check(ProfileBootstrap.EnsureBotsWorkspace(indentedHome, @"D:\LinkBots\data\workspace"), "EnsureBotsWorkspace appends after an indented [] value");
            var indentedText = File.ReadAllText(indentedPatch);
            Check(indentedText.Contains("items: []\n- id: bots\n") && !indentedText.Contains("[]- id: bots"),
                "an indented [] value is not taken for the empty placeholder");
            var commentHome = Path.Combine(temp, "dshhome-bots-comment");
            ProfileBootstrap.Ensure(commentHome);
            var commentPatch = Path.Combine(commentHome, "profiles", "linkbot", "cordis.patch.yml");
            var commentText = "- id: bots # 自定义工作区\n  config:\n    workdir: 'C:/mine'\n";
            File.WriteAllText(commentPatch, commentText);
            Check(!ProfileBootstrap.EnsureBotsWorkspace(commentHome, @"D:\LinkBots\data\workspace"), "EnsureBotsWorkspace sees an id: bots entry with an inline comment");
            Check(File.ReadAllText(commentPatch) == commentText, "an id: bots entry with an inline comment is left alone");

            // ---- FactorySeed ----
            Check(Array.IndexOf(FactorySeed.Bundles, "@kadaliao/dsh-bots") >= 0 && Array.IndexOf(FactorySeed.Bundles, "dsh-screenshot") >= 0
                && Array.IndexOf(FactorySeed.Bundles, "dshmarket") >= 0, "FactorySeed.Bundles carries the LinkBots factory bundles");
            Check(Array.IndexOf(FactorySeed.Bundles, "dsh-weknora-library") >= 0, "FactorySeed.Bundles carries dsh-weknora-library");

            // ---- ProfileBootstrap.MergeBundles ----
            var mergeHome = Path.Combine(temp, "dshhome-merge");
            ProfileBootstrap.Ensure(mergeHome, new[] { "@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app", "@kadaliao/dsh-bots" });
            Check(!ProfileBootstrap.Ensure(mergeHome), "ProfileBootstrap.Ensure leaves an existing profile alone");
            Check(ProfileBootstrap.MergeBundles(mergeHome, FactorySeed.Bundles), "MergeBundles appends the missing factory bundles");
            var mergedManifest = File.ReadAllText(Path.Combine(mergeHome, "profiles", "linkbot", "package.json"));
            Check(mergedManifest.Contains("@kadaliao/dsh-bots") && mergedManifest.Contains("dsh-weknora-library") && mergedManifest.Contains("dshmarket"),
                "MergeBundles keeps listed bundles and adds the new ones");
            Check(!ProfileBootstrap.MergeBundles(mergeHome, FactorySeed.Bundles), "MergeBundles is a no-op once every bundle is listed");
            var brokenHome = Path.Combine(temp, "dshhome-broken");
            Directory.CreateDirectory(Path.Combine(brokenHome, "profiles", "linkbot"));
            File.WriteAllText(Path.Combine(brokenHome, "profiles", "linkbot", "package.json"), "not json");
            Check(!ProfileBootstrap.MergeBundles(brokenHome, FactorySeed.Bundles), "MergeBundles reports nothing changed for an unreadable manifest");
            Check(File.ReadAllText(Path.Combine(brokenHome, "profiles", "linkbot", "package.json")) == "not json",
                "MergeBundles leaves an unreadable manifest untouched");
            Check(!ProfileBootstrap.MergeBundles(Path.Combine(temp, "no-profile-home"), FactorySeed.Bundles),
                "MergeBundles is a no-op without a profile manifest");
            var home2 = Path.Combine(temp, "dshhome2");
            Check(ProfileBootstrap.Ensure(home2, FactorySeed.Bundles), "ProfileBootstrap accepts factory bundles");
            var manifest2 = File.ReadAllText(Path.Combine(home2, "profiles", "linkbot", "package.json"));
            Check(manifest2.Contains("@kadaliao/dsh-bots") && manifest2.Contains("@deepseek-ai/dsh-base"),
                "ProfileBootstrap manifest carries the factory bundles after the core ones");
            Directory.CreateDirectory(Path.Combine(appDir, "factory", "plugins", "demo-plugin"));
            File.WriteAllText(Path.Combine(appDir, "factory", "plugins", "demo-plugin", "package.json"), "{}");
            Directory.CreateDirectory(Path.Combine(appDir, "factory", "skills", "demo-skill"));
            File.WriteAllText(Path.Combine(appDir, "factory", "skills", "demo-skill", "SKILL.md"), "# demo");
            Check(FactorySeed.Present(appDir), "FactorySeed.Present sees the factory folder");
            Check(FactorySeed.Copy(appDir, home2), "FactorySeed.Copy copies the factory payload");
            Check(File.Exists(Path.Combine(home2, "profiles", "linkbot", "node_modules", "demo-plugin", "package.json")),
                "FactorySeed.Copy puts factory plugins into the profile node_modules");
            Check(File.Exists(Path.Combine(home2, "skills", "demo-skill", "SKILL.md")),
                "FactorySeed.Copy puts factory skills into dshHome\\skills");
            // An upgrade refreshes factory plugins in an existing profile (newer dsh-bots would never
            // load otherwise) while leaving an edited skill file alone.
            var profilePlugin = Path.Combine(home2, "profiles", "linkbot", "node_modules", "demo-plugin", "package.json");
            var profileSkill = Path.Combine(home2, "skills", "demo-skill", "SKILL.md");
            File.WriteAllText(profilePlugin, "{\"old\":true}");
            File.WriteAllText(profileSkill, "# edited");
            File.WriteAllText(Path.Combine(appDir, "factory", "plugins", "demo-plugin", "new.txt"), "new");
            Check(FactorySeed.Copy(appDir, home2), "FactorySeed.Copy runs again on an existing profile");
            Check(File.ReadAllText(profilePlugin) == "{}", "FactorySeed.Copy overwrites factory plugin files on upgrade");
            Check(File.Exists(Path.Combine(home2, "profiles", "linkbot", "node_modules", "demo-plugin", "new.txt")),
                "FactorySeed.Copy adds new factory plugin files to an existing profile");
            Check(File.ReadAllText(profileSkill) == "# edited", "FactorySeed.Copy leaves an edited factory skill alone");
            Check(!FactorySeed.Present(Path.Combine(temp, "noapp")), "FactorySeed.Present is false without a factory folder");
            var seedHome = Path.Combine(temp, "dshhome-seed");
            Directory.CreateDirectory(seedHome);
            Check(!FactorySeed.Seeded(seedHome), "FactorySeed.Seeded is false in a home without a factory manifest");
            FactorySeed.MarkSeeded(seedHome);
            Check(FactorySeed.Seeded(seedHome), "FactorySeed.Seeded sees the portable seeding marker");
            var installedHome = Path.Combine(temp, "dshhome-installed");
            Directory.CreateDirectory(installedHome);
            File.WriteAllText(Path.Combine(installedHome, ".factory-manifest.json"), "{}");
            Check(FactorySeed.Seeded(installedHome), "FactorySeed.Seeded sees the installer's .factory-manifest.json");

            // ---- ShellPaths.FirstEnv ----
            var envMap = new Dictionary<string, string>
            {
                { "LINKBOT_DSH_HOME", "D:\\old-home" },
                { "LINKBOTS_WIN7_DSH_HOME", "E:\\new-home" },
                { "LINKBOT_WORKSPACE", "D:\\old-ws" },
                { "EMPTY_VAR", "   " },
            };
            Func<string, string> read = name => envMap.ContainsKey(name) ? envMap[name] : null;
            Check(ShellPaths.FirstEnv(read, "LINKBOTS_WIN7_DSH_HOME", "LINKBOT_DSH_HOME") == "E:\\new-home",
                "FirstEnv prefers the LINKBOTS_WIN7_* name");
            Check(ShellPaths.FirstEnv(read, "LINKBOTS_WIN7_WORKSPACE", "LINKBOT_WORKSPACE") == "D:\\old-ws",
                "FirstEnv falls back to the Electron LINKBOT_* name");
            Check(ShellPaths.FirstEnv(read, "LINKBOTS_WIN7_NODE", "LINKBOT_NODE") == null,
                "FirstEnv returns null when none is set");
            Check(ShellPaths.FirstEnv(read, "EMPTY_VAR", "LINKBOT_WORKSPACE") == "D:\\old-ws",
                "FirstEnv skips a blank value");
            Check(ShellPaths.ProfileName == "linkbot", "ProfileName is linkbot");
            Check(ShellPaths.FixedWebView2Version == "109.0.1518.78", "FixedWebView2Version is 109.0.1518.78");

            // ---- WebView2Selection: system Evergreen only off Win7 and only when strictly newer ----
            Check(WebView2Selection.ParseVersion("158.0.4370.61") != null, "ParseVersion reads a WebView2 version");
            Check(WebView2Selection.ParseVersion("109.0.1518.78") != null, "ParseVersion reads the bundled version");
            Check(WebView2Selection.ParseVersion("not-a-version") == null, "ParseVersion rejects junk");
            Check(WebView2Selection.ParseVersion("  ") == null, "ParseVersion rejects blank");
            Check(WebView2Selection.ParseVersion(null) == null, "ParseVersion tolerates null");
            Check(WebView2Selection.Compare("158.0.4370.61", "109.0.1518.78") > 0, "Compare sees 158 newer than 109");
            Check(WebView2Selection.Compare("109.0.1518.78", "109.0.1518.78") == 0, "Compare sees equal versions");
            Check(WebView2Selection.Compare("109.0.1518.77", "109.0.1518.78") < 0, "Compare sees an older patch");
            Check(WebView2Selection.Compare(null, "109.0.1518.78") < 0, "Compare sorts a missing version below the bundled one");
            Check(WebView2Selection.Compare("junk", "junk") == 0, "Compare treats two junk versions as equal");
            Check(WebView2Selection.Choose(false, "158.0.4370.61", null) == WebView2Mode.Evergreen,
                "Choose uses Evergreen for a newer system WebView2");
            Check(WebView2Selection.Choose(true, "158.0.4370.61", null) == WebView2Mode.Fixed109,
                "Choose keeps Win7 on Fixed 109 even if a system version is reported");
            Check(WebView2Selection.Choose(false, "109.0.1518.78", null) == WebView2Mode.Fixed109,
                "Choose stays Fixed when the system version equals the bundled one");
            Check(WebView2Selection.Choose(false, "108.0.1000.0", null) == WebView2Mode.Fixed109,
                "Choose stays Fixed when the system version is older");
            Check(WebView2Selection.Choose(false, null, null) == WebView2Mode.Fixed109,
                "Choose stays Fixed when no system WebView2 is detected");
            Check(WebView2Selection.Choose(false, "junk", null) == WebView2Mode.Fixed109,
                "Choose stays Fixed when the system version is unparseable");
            Check(WebView2Selection.Choose(false, "158.0.4370.61", "1") == WebView2Mode.Fixed109,
                "Choose honours the force-fixed override");
            Check(WebView2Selection.Choose(false, "158.0.4370.61", "TRUE") == WebView2Mode.Fixed109,
                "Choose honours a case-insensitive force-fixed override");
            Check(!WebView2Selection.IsForceFixed("0") && !WebView2Selection.IsForceFixed(null)
                && !WebView2Selection.IsForceFixed(""), "IsForceFixed ignores other values");

            // ---- PageInjection: polyfills for Chromium 109 + desktop/frame/boot scripts ----
            var init = PageInjection.InitScript;
            Check(init.Contains("Promise.withResolvers"), "InitScript defines Promise.withResolvers");
            Check(init.Contains("AbortSignal.any"), "InitScript defines AbortSignal.any");
            Check(init.Contains("dshDesktop"), "InitScript sets the dshDesktop marker");
            Check(init.Contains("__DSH_DIRECTORY_PICKER__"), "InitScript installs the desktop folder-picker bridge");
            Check(init.Contains("data-dsh-bots-panel") && init.Contains("[data-sidebar-collapsed]"),
                "InitScript has the Bots startup / sidebar fold fallback");
            Check(init.Contains("__linkbotCss109"), "InitScript installs the Chromium 109 CSS fallback");
            Check(init.Contains("__linkbot-loading-screen"), "InitScript restyles the DSH loading screen");
            Check(PageInjection.HideOfficialEntriesScript.Contains("dsw-icon-user-outline-medium")
                && PageInjection.HideOfficialEntriesScript.Contains("dsw-icon-paper-plane-outline-medium"),
                "PageInjection hides the sign-in and feedback menu items by icon");
            Check(PageInjection.HideOfficialEntriesScript.Contains("role=\"menu\"")
                && PageInjection.HideOfficialEntriesScript.Contains("role=\"menuitem\""),
                "PageInjection scopes the hiding rules to menu items");
            Check(PageInjection.FrameScript.Contains("data-windows-titlebar"), "FrameScript marks the windows titlebar band");
            Check(PageInjection.FrameScript.Contains("linkbot-cs-caption"), "FrameScript adds the caption buttons");
            Check(PageInjection.FrameScript.Contains("location.hostname === 'linkbotwin7.boot'"),
                "FrameScript leaves the boot page to BootChromeScript (its CSP blocks an injected style)");
            Check(PageInjection.BootBridgeScript.Contains("window.linkbot"), "BootBridgeScript defines window.linkbot");
            Check(PageInjection.BootBridgeScript.Contains("onStatus") && PageInjection.BootBridgeScript.Contains("retry")
                && PageInjection.BootBridgeScript.Contains("openPath"), "BootBridgeScript exposes onStatus/retry/openPath");
            Check(PageInjection.BootChromeScript.Contains("linkbot-cs-caption") && PageInjection.BootChromeScript.Contains("boot-chrome.css"),
                "BootChromeScript adds the caption buttons over the boot page via boot-chrome.css");
            Check(init.IndexOf("Promise.withResolvers", StringComparison.Ordinal) < init.IndexOf("dshDesktop", StringComparison.Ordinal),
                "the polyfills come before the desktop marker in InitScript");

            // ---- WindowBorder ----
            Check(WindowBorder.Thickness == 1, "WindowBorder is one pixel thick");
            Check(WindowBorder.BorderBounds(new Size(800, 600)) == new Rectangle(0, 0, 799, 599),
                "WindowBorder.BorderBounds is the client edge ring");
            Check(WindowBorder.BorderColor == Color.FromArgb(0xB4, 0xB4, 0xB4), "WindowBorder uses the Electron edge grey");
            Check(WindowBorder.ClassStyleDropShadow == 0x00020000, "WindowBorder asks for the system drop shadow");
            using (var bmp = new Bitmap(20, 12))
            using (var g = Graphics.FromImage(bmp))
            {
                g.Clear(Color.White);
                WindowBorder.Paint(g, new Size(20, 12));
                Check(bmp.GetPixel(0, 0) == WindowBorder.BorderColor, "WindowBorder.Paint paints the top-left edge");
                Check(bmp.GetPixel(19, 6) == WindowBorder.BorderColor, "WindowBorder.Paint paints the right edge");
                Check(bmp.GetPixel(10, 6).ToArgb() == Color.FromArgb(255, 255, 255, 255).ToArgb(),
                    "WindowBorder.Paint leaves the middle alone");
            }
            using (var tiny = new Bitmap(2, 2))
            using (var tg = Graphics.FromImage(tiny))
            {
                WindowBorder.Paint(tg, new Size(1, 1));
                Check(true, "WindowBorder.Paint tolerates a tiny client area");
            }

            // ---- BootPage ----
            Check(BootPage.Url == "https://linkbotwin7.boot/boot.html", "BootPage.Url is the virtual-host boot page");
            Check(BootPage.IsBootUrl(BootPage.Url), "BootPage.IsBootUrl accepts the boot page");
            Check(BootPage.IsBootUrl("https://linkbotwin7.boot/boot.css"), "BootPage.IsBootUrl accepts a boot asset");
            Check(!BootPage.IsBootUrl("https://example.com/boot.html"), "BootPage.IsBootUrl rejects another host");
            Check(!BootPage.IsBootUrl("http://linkbotwin7.boot/boot.html"), "BootPage.IsBootUrl rejects plain http");
            Check(!BootPage.IsBootUrl("http://127.0.0.1:3600/?token=x"), "BootPage.IsBootUrl rejects a loopback URL");
            Check(!BootPage.IsBootUrl(null), "BootPage.IsBootUrl rejects null");
            var serializer = new JavaScriptSerializer();
            var bootStatus = serializer.Deserialize<Dictionary<string, object>>(BootPage.StatusMessage("正在启动 DSH…"));
            Check((string)bootStatus["text"] == "正在启动 DSH…", "BootPage.StatusMessage carries the progress text");
            var bootError = serializer.Deserialize<Dictionary<string, object>>(BootPage.ErrorMessage("boom"));
            Check((string)bootError["error"] == "boom", "BootPage.ErrorMessage carries the failure text");

            var bootDir = BootPage.Folder(AppDomain.CurrentDomain.BaseDirectory);
            Check(File.Exists(Path.Combine(bootDir, "boot.html")) && File.Exists(Path.Combine(bootDir, "boot.css"))
                && File.Exists(Path.Combine(bootDir, "boot.js")) && File.Exists(Path.Combine(bootDir, "boot-chrome.css")),
                "the boot page assets are copied to the output");
            if (File.Exists(Path.Combine(bootDir, "boot.html")))
            {
                var bootHtml = File.ReadAllText(Path.Combine(bootDir, "boot.html"));
                Check(bootHtml.Contains("class=\"mark\"") && bootHtml.Contains(">LB<") && bootHtml.Contains("<h1>LinkBot</h1>")
                    && bootHtml.Contains("role=\"progressbar\"") && bootHtml.Contains("启动失败"),
                    "boot.html is the LinkBots boot page (LB mark, LinkBot title, progress bar, failure block)");
            }

            // ---- TaskTimeout ----
            var completed = TaskTimeout.WithTimeout(Task.FromResult(42), TimeSpan.FromSeconds(5)).Result;
            Check(completed == 42, "TaskTimeout returns a completed result");
            var timedOut = false;
            try
            {
                TaskTimeout.WithTimeout(new TaskCompletionSource<int>().Task, TimeSpan.FromMilliseconds(50)).Wait();
            }
            catch (AggregateException error)
            {
                timedOut = error.InnerException is TimeoutException;
            }
            Check(timedOut, "TaskTimeout throws TimeoutException on timeout");

            // ---- AppIcon ----
            using (var iconStream = typeof(AppIcon).Assembly.GetManifestResourceStream(AppIcon.ResourceName))
            {
                Check(iconStream != null, "AppIcon: the icon is embedded in the LinkBots-win7 assembly");
                if (iconStream != null)
                {
                    using (var buffer = new MemoryStream())
                    {
                        iconStream.CopyTo(buffer);
                        var ico = buffer.ToArray();
                        Check(ico.Length >= 6 && ico[0] == 0 && ico[1] == 0 && ico[2] == 1 && ico[3] == 0,
                            "AppIcon: the embedded resource is an ICO (ICONDIR header)");
                        var sizes = IcoSizes(ico);
                        Check(sizes.Contains(16) && sizes.Contains(32) && sizes.Contains(48) && sizes.Contains(256),
                            "AppIcon: the .ico carries 16, 32, 48 and 256 px images");
                    }
                }
            }
            using (var icon = AppIcon.Load())
                Check(icon != null && icon.Width > 0 && icon.Height > 0, "AppIcon.Load returns an Icon");
        }

        private static List<int> IcoSizes(byte[] ico)
        {
            var sizes = new List<int>();
            if (ico.Length < 6) return sizes;
            int count = BitConverter.ToUInt16(ico, 4);
            for (var i = 0; i < count; i++)
            {
                var at = 6 + i * 16;
                if (at + 16 > ico.Length) break;
                int width = ico[at] == 0 ? 256 : ico[at];
                int height = ico[at + 1] == 0 ? 256 : ico[at + 1];
                if (width == height) sizes.Add(width);
            }
            return sizes;
        }
    }
}

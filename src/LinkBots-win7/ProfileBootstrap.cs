using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Web.Script.Serialization;

namespace LinkBotsWin7
{
    /// <summary>
    /// Creates the <c>linkbot</c> profile in a fresh DSH home. Same files the DSH app-boot
    /// <c>initProfile</c> writes (manifest, empty patch layer, pnpm settings); existing files are
    /// never touched. Without it a fresh install would stop at "profile linkbot does not exist".
    /// </summary>
    public static class ProfileBootstrap
    {
        /// <summary>The bundles the linkbot profile starts with: DSH's core and DSH Web.</summary>
        public static readonly string[] Bundles = new[] { "@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app" };

        /// <summary>The dsh-bots bundle: its shared workspace defaults to &lt;DSH home&gt;\bots\workspace.</summary>
        public const string BotsBundle = "@kadaliao/dsh-bots";

        private const string PatchTemplate = "# Your patch layer for this dsh profile, applied after every bundle layer:\n# a top-level YAML array of loader patch entries.\n[]\n";

        private const string PnpmWorkspace = "packages:\n  - .\n\nnodeLinker: hoisted\nautoInstallPeers: false\n";

        /// <summary>
        /// Write the missing profile files under <paramref name="dshHome"/>; true when any was created.
        /// <paramref name="extraBundles"/> are the factory bundles (dsh-bots, dsh-screenshot, ...) put
        /// after the two core ones.
        /// </summary>
        public static bool Ensure(string dshHome, IEnumerable<string> extraBundles = null)
        {
            var dir = ShellPaths.ProfileDir(dshHome);
            Directory.CreateDirectory(dir);
            var created = false;
            var bundles = new List<string>(Bundles);
            if (extraBundles != null)
            {
                foreach (var b in extraBundles)
                {
                    if (!bundles.Contains(b)) bundles.Add(b);
                }
            }

            var manifest = Path.Combine(dir, "package.json");
            if (!File.Exists(manifest))
            {
                File.WriteAllText(manifest, BuildManifest(bundles), new UTF8Encoding(false));
                created = true;
            }

            var patch = Path.Combine(dir, "cordis.patch.yml");
            if (!File.Exists(patch)) { File.WriteAllText(patch, PatchTemplate, new UTF8Encoding(false)); created = true; }

            var workspace = Path.Combine(dir, "pnpm-workspace.yaml");
            if (!File.Exists(workspace)) { File.WriteAllText(workspace, PnpmWorkspace, new UTF8Encoding(false)); created = true; }

            return created;
        }

        /// <summary>
        /// Point the dsh-bots plugin's shared workspace at <paramref name="workspace"/> (this shell's
        /// workspace root, &lt;dshHome&gt;\workspace by default): the plugin's own default is
        /// &lt;DSH home&gt;\bots\workspace. Writes a loader patch entry for the <c>bots</c> node in
        /// the profile's cordis.patch.yml; a layer that already has an <c>id: bots</c> entry is the
        /// user's own and is left alone. Returns true when the patch layer changed.
        /// A loader patch entry replaces the node's whole config object (not a deep merge), so
        /// enabled / workdirs are written again beside workdir.
        /// </summary>
        public static bool EnsureBotsWorkspace(string dshHome, string workspace)
        {
            try
            {
                var patch = Path.Combine(ShellPaths.ProfileDir(dshHome), "cordis.patch.yml");
                var text = File.Exists(patch) ? File.ReadAllText(patch) : string.Empty;
                if (HasBotsEntry(text)) return false;
                var entry = BotsWorkspacePatch(workspace);
                string next;
                if (text.Trim().Length == 0)
                {
                    next = entry;
                }
                else
                {
                    // Only the placeholder is the last non-empty line reading "[]" (trimmed); an
                    // indented `items: []` is a value, not the placeholder.
                    var body = text.TrimEnd();
                    var at = body.LastIndexOf('\n');
                    var lastLine = at >= 0 ? body.Substring(at + 1) : body;
                    if (lastLine.Trim() == "[]") next = body.Substring(0, at + 1) + entry;
                    else next = body + "\n" + entry;
                }
                var temp = patch + ".tmp";
                File.WriteAllText(temp, next, new UTF8Encoding(false));
                try
                {
                    File.Replace(temp, patch, null);
                }
                catch
                {
                    File.Copy(temp, patch, true);
                    File.Delete(temp);
                }
                return true;
            }
            catch
            {
                return false;
            }
        }

        /// <summary>The <c>- id: bots</c> loader patch entry that sets the shared workspace.</summary>
        public static string BotsWorkspacePatch(string workspace)
        {
            var path = (workspace ?? string.Empty).Replace('\\', '/').Replace("'", "''");
            return "- id: bots\n"
                + "  config:\n"
                + "    enabled: true\n"
                + "    workdir: '" + path + "'\n"
                + "    workdirs: {}\n";
        }

        private static bool HasBotsEntry(string text)
        {
            foreach (var line in text.Split('\n'))
            {
                // Strip an inline comment first: `- id: bots # ...` is the user's entry too.
                var bare = line;
                var hash = bare.IndexOf('#');
                if (hash >= 0) bare = bare.Substring(0, hash);
                bare = bare.Trim();
                if (!bare.StartsWith("- id:", StringComparison.Ordinal)) continue;
                var value = bare.Substring("- id:".Length).Trim().Trim('"', '\'');
                if (value == "bots") return true;
            }
            return false;
        }

        /// <summary>
        /// Add the factory bundles an existing profile does not list yet, keeping the ones it already
        /// has (and their order) and appending the new ones. A profile from an earlier build keeps its
        /// old bundle list — DSH writes it only into a new profile — so a factory plugin added to a
        /// later build (dsh-weknora-library) would otherwise never load on an upgraded install.
        /// A manifest that cannot be read or written is left exactly as it was.
        /// </summary>
        /// <returns>true when the manifest was changed.</returns>
        public static bool MergeBundles(string dshHome, IEnumerable<string> bundles)
        {
            try
            {
                var manifest = Path.Combine(ShellPaths.ProfileDir(dshHome), "package.json");
                if (!File.Exists(manifest)) return false;
                var serializer = new JavaScriptSerializer();
                var root = serializer.Deserialize<Dictionary<string, object>>(File.ReadAllText(manifest));
                if (root == null) return false;

                Dictionary<string, object> dsh;
                if (root.ContainsKey("dsh") && root["dsh"] != null)
                {
                    dsh = root["dsh"] as Dictionary<string, object>;
                    if (dsh == null) return false;
                }
                else
                {
                    dsh = new Dictionary<string, object>();
                    root["dsh"] = dsh;
                }

                Dictionary<string, object> profile;
                if (dsh.ContainsKey("profile") && dsh["profile"] != null)
                {
                    profile = dsh["profile"] as Dictionary<string, object>;
                    if (profile == null) return false;
                }
                else
                {
                    profile = new Dictionary<string, object>();
                    dsh["profile"] = profile;
                }

                var listed = new List<string>();
                if (profile.ContainsKey("bundles") && profile["bundles"] != null)
                {
                    // JavaScriptSerializer hands JSON arrays back as object[] or ArrayList.
                    var array = profile["bundles"] as System.Collections.IEnumerable;
                    if (array == null || profile["bundles"] is string) return false;
                    foreach (var entry in array)
                    {
                        var name = entry as string;
                        if (name == null) return false;
                        if (name.Length > 0) listed.Add(name);
                    }
                }

                var merged = new List<string>(listed);
                foreach (var bundle in bundles)
                {
                    if (!merged.Contains(bundle)) merged.Add(bundle);
                }
                if (merged.Count == listed.Count) return false;

                profile["bundles"] = merged.ToArray();
                // Write beside the manifest, then swap: a crash or a full disk mid-write must not leave
                // DSH with a half-written profile manifest.
                var temp = manifest + ".tmp";
                File.WriteAllText(temp, serializer.Serialize(root) + "\n", new UTF8Encoding(false));
                try
                {
                    File.Replace(temp, manifest, null);
                }
                catch
                {
                    File.Copy(temp, manifest, true);
                    File.Delete(temp);
                }
                return true;
            }
            catch
            {
                return false;
            }
        }

        private static string BuildManifest(IList<string> bundles)
        {
            var sb = new StringBuilder();
            sb.Append("{\n");
            sb.Append("  \"name\": \"dsh-profile-").Append(ShellPaths.ProfileName).Append("\",\n");
            sb.Append("  \"private\": true,\n");
            sb.Append("  \"dependencies\": {},\n");
            sb.Append("  \"dsh\": {\n");
            sb.Append("    \"profile\": {\n");
            sb.Append("      \"bundles\": [\n");
            for (var i = 0; i < bundles.Count; i++)
            {
                sb.Append("        \"").Append(bundles[i]).Append("\"");
                if (i < bundles.Count - 1) sb.Append(",");
                sb.Append("\n");
            }
            sb.Append("      ]\n");
            sb.Append("    }\n");
            sb.Append("  }\n");
            sb.Append("}\n");
            return sb.ToString();
        }
    }
}

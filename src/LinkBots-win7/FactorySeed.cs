using System;
using System.IO;

namespace LinkBotsWin7
{
    /// <summary>
    /// The factory payload the installer ships beside the app (<c>app\factory</c>): the plugin bundles
    /// the LinkBots shell comes with (dsh-bots, dsh-screenshot, dsh-weknora-library, dshmarket, the
    /// forge bundle) and the factory skills. A fresh DSH home gets them on first start through
    /// ProfileBootstrap.Ensure + Copy; an existing DSH home only gets what it lacks (Copy never
    /// overwrites, and MainForm merges the bundles its profile does not list yet).
    /// </summary>
    public static class FactorySeed
    {
        /// <summary>The factory plugin bundles, after DSH's own dsh-base and dsh-web-app.</summary>
        public static readonly string[] Bundles =
            new[] { "@kadaliao/dsh-bots", "dsh-screenshot", "dsh-weknora-library", "dshmarket", "@deepseek-ai/dsh-experimental-forge-bundle" };

        /// <summary>Whether the install carries a factory payload (the installer stages it).</summary>
        public static bool Present(string appDir) { return Directory.Exists(Path.Combine(appDir, "factory")); }

        /// <summary>
        /// Whether the factory payload is already in this DSH home: the installer unpacks factory.7z
        /// into data\ at install time and records data\.factory-manifest.json; a portable/dev run seeds
        /// once and writes data\.factory-seeded. Either way startup copies nothing.
        /// </summary>
        public static bool Seeded(string dshHome)
        {
            return File.Exists(Path.Combine(dshHome, ".factory-manifest.json"))
                || File.Exists(Path.Combine(dshHome, ".factory-seeded"));
        }

        /// <summary>Mark a portable/dev home as seeded after Copy (the installer writes its own manifest).</summary>
        public static void MarkSeeded(string dshHome)
        {
            File.WriteAllText(Path.Combine(dshHome, ".factory-seeded"), DateTime.UtcNow.ToString("o") + "\n");
        }

        /// <summary>
    /// Copy the factory plugins (into the profile's node_modules) and skills (into dshHome\skills).
    /// Factory plugins are refreshed on every start (an upgrade ships a newer dsh-bots etc. and the
    /// profile keeps its old copy otherwise); factory skills are only added when missing so files a
    /// person edited are left alone.
    /// </summary>
        public static bool Copy(string appDir, string dshHome)
        {
            var factory = Path.Combine(appDir, "factory");
            if (!Directory.Exists(factory)) return false;
            CopyDirectory(Path.Combine(factory, "plugins"), Path.Combine(ShellPaths.ProfileDir(dshHome), "node_modules"), true);
            CopyDirectory(Path.Combine(factory, "skills"), Path.Combine(dshHome, "skills"), false);
            return true;
        }

        /// <summary>Copy every file under <paramref name="from"/> into <paramref name="to"/>, merging; optional overwrite.</summary>
        public static void CopyDirectory(string from, string to)
        {
            CopyDirectory(from, to, false);
        }

        /// <summary>Copy every file under <paramref name="from"/> into <paramref name="to"/>, merging; optional overwrite.</summary>
        public static void CopyDirectory(string from, string to, bool overwrite)
        {
            if (!Directory.Exists(from)) return;
            Directory.CreateDirectory(to);
            var fromFull = Path.GetFullPath(from).TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
            foreach (var dir in Directory.GetDirectories(from, "*", SearchOption.AllDirectories))
                Directory.CreateDirectory(Path.Combine(to, Relative(fromFull, dir)));
            foreach (var file in Directory.GetFiles(from, "*", SearchOption.AllDirectories))
            {
                var dest = Path.Combine(to, Relative(fromFull, file));
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                if (overwrite || !File.Exists(dest)) File.Copy(file, dest, overwrite);
            }
        }

        private static string Relative(string fromDirWithSeparator, string fullPath)
        {
            var full = Path.GetFullPath(fullPath);
            if (full.StartsWith(fromDirWithSeparator, StringComparison.OrdinalIgnoreCase))
                return full.Substring(fromDirWithSeparator.Length);
            return Path.GetFileName(full);
        }
    }
}

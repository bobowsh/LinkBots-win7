// Build the factory payload package the installer unpacks into <install>\data at install time.
//
// app\factory\plugins -> profiles\linkbot\node_modules
// app\factory\skills  -> skills
// plus the profile template files ProfileBootstrap.Ensure writes (package.json, cordis.patch.yml,
// pnpm-workspace.yaml). The archive root is the data\ directory, so the installer can extract it
// straight into <install>\data on a fresh install. A SHA-256 manifest (data relative paths) is
// written to app\install\factory-manifest.json and shipped in the payload; the installer's
// seed-factory.mjs uses it to update factory files on upgrade without touching user-modified ones.
//
// Usage: node build-factory-package.mjs <appDir> <outFactory7z> <sevenZipExe>
import { cpSync, mkdirSync, writeFileSync, readFileSync, rmSync, existsSync, readdirSync, statSync, copyFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { tmpdir } from 'node:os'
import { join, dirname, relative, sep } from 'node:path'
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

const [appDir, out7z, sevenZip] = process.argv.slice(2)
if (!appDir || !out7z || !sevenZip) { console.error('usage: build-factory-package.mjs <appDir> <outFactory7z> <sevenZipExe>'); process.exit(2) }
const pluginsSrc = join(appDir, 'factory', 'plugins')
const skillsSrc = join(appDir, 'factory', 'skills')
if (!existsSync(pluginsSrc)) { console.error('missing factory plugins: ' + pluginsSrc); process.exit(2) }
if (!existsSync(skillsSrc)) { console.error('missing factory skills: ' + skillsSrc); process.exit(2) }

// Same list as FactorySeed.Bundles (after ProfileBootstrap.Bundles).
const BUNDLES = [
  '@deepseek-ai/dsh-base',
  '@deepseek-ai/dsh-web-app',
  '@kadaliao/dsh-bots',
  'dsh-screenshot',
  'dsh-weknora-library',
  'dshmarket',
  '@deepseek-ai/dsh-experimental-forge-bundle',
]
const profilePackageJson = JSON.stringify({
  name: 'dsh-profile-linkbot',
  private: true,
  dependencies: {},
  dsh: { profile: { bundles: BUNDLES } },
}, null, 2) + '\n'
const patchTemplate = '# Your patch layer for this dsh profile, applied after every bundle layer:\n# a top-level YAML array of loader patch entries.\n[]\n'
const pnpmWorkspace = 'packages:\n  - .\n\nnodeLinker: hoisted\nautoInstallPeers: false\n'

const layout = join(tmpdir(), 'linkbots-factory-' + process.pid + '-' + Date.now())
const profileDir = join(layout, 'profiles', 'linkbot')
mkdirSync(join(profileDir, 'node_modules'), { recursive: true })
mkdirSync(join(layout, 'skills'), { recursive: true })
cpSync(pluginsSrc, join(profileDir, 'node_modules'), { recursive: true })
cpSync(skillsSrc, join(layout, 'skills'), { recursive: true })
writeFileSync(join(profileDir, 'package.json'), profilePackageJson, 'utf8')
writeFileSync(join(profileDir, 'cordis.patch.yml'), patchTemplate, 'utf8')
writeFileSync(join(profileDir, 'pnpm-workspace.yaml'), pnpmWorkspace, 'utf8')

if (existsSync(out7z)) rmSync(out7z, { force: true })
const pack = spawnSync(sevenZip, ['a', '-t7z', '-mx=5', out7z, '*', '-bsp0', '-bso0'], { cwd: layout, stdio: 'inherit' })
if (pack.status !== 0) { console.error('7za factory package failed: ' + pack.status); rmSync(layout, { recursive: true, force: true }); process.exit(1) }

function walk(dir, out) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name)
    const st = statSync(p)
    if (st.isDirectory()) walk(p, out)
    else out.push({ abs: p, rel: relative(layout, p).split(sep).join('/'), size: st.size })
  }
  return out
}
const files = walk(layout, []).sort((a, b) => a.rel < b.rel ? -1 : a.rel > b.rel ? 1 : 0)
const manifestFiles = {}
let total = 0
for (const f of files) {
  const sha = createHash('sha256').update(readFileSync(f.abs)).digest('hex')
  manifestFiles[f.rel] = { size: f.size, sha256: sha }
  total += f.size
}
const manifest = {
  version: 1,
  profile: 'linkbot',
  generatedAt: new Date().toISOString(),
  fileCount: files.length,
  bytes: total,
  files: manifestFiles,
}
const installDir = join(appDir, 'install')
mkdirSync(installDir, { recursive: true })
writeFileSync(join(installDir, 'factory-manifest.json'), JSON.stringify(manifest, null, 2) + '\n', 'utf8')
// The installer runs this script with the runtime node.exe after unpacking factory.7z.
copyFileSync(join(dirname(fileURLToPath(import.meta.url)), 'seed-factory.mjs'), join(installDir, 'seed-factory.mjs'))
// The uninstaller deletes the install tree with this helper (NSIS's RMDir /r leaves the whole tree
// behind on this payload), so it has to ship inside the payload as app\install\remove-tree.ps1.
copyFileSync(join(dirname(fileURLToPath(import.meta.url)), 'remove-tree.ps1'), join(installDir, 'remove-tree.ps1'))

const pkgStat = statSync(out7z)
let pluginFiles = 0, skillFiles = 0, profileFiles = 0
for (const f of files) {
  if (f.rel.startsWith('profiles/linkbot/node_modules/')) pluginFiles++
  else if (f.rel.startsWith('skills/')) skillFiles++
  else if (f.rel.startsWith('profiles/linkbot/')) profileFiles++
}
console.log(`factory package -> ${out7z} (${pkgStat.size} bytes)`)
console.log(`  entries: ${files.length} files (plugins ${pluginFiles}, skills ${skillFiles}, profile ${profileFiles}), ${total} bytes raw`)
console.log(`  manifest  -> ${join(installDir, 'factory-manifest.json')}`)
rmSync(layout, { recursive: true, force: true })

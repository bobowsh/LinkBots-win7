// Installer-time seeding of the factory payload (plugins / skills / profile template) into data\.
//
//   node seed-factory.mjs record <appDir> <dataDir>
//     Fresh install: the installer already extracted factory.7z into <dataDir>. Verify every file
//     against app\install\factory-manifest.json and record the manifest as data\.factory-manifest.json.
//
//   node seed-factory.mjs merge <appDir> <dataDir> <extractedDir>
//     Upgrade: <extractedDir> holds the new factory.7z extracted to a temp folder. Compare every
//     destination file with its old factory hash (data\.factory-manifest.json):
//       - same content as the new factory            -> leave it (same)
//       - untouched old factory file (hash == old)   -> overwrite with the new one (updated)
//       - user-modified file (hash != old)           -> keep the user's file (preserved)
//       - file was not factory-owned before          -> keep the user's file (preserved)
//       - no old manifest (legacy install)           -> overwrite factory paths (legacy -> updated)
//     Profile files (package.json / cordis.patch.yml / pnpm-workspace.yaml) are never overwritten
//     when present; the shell's ProfileBootstrap.MergeBundles adds new factory bundles at startup.
//     Old factory files removed from the new manifest are deleted only if untouched.
//
// Exit code 0 on success; non-zero with a message on any read/write/integrity failure.
import { readFileSync, writeFileSync, existsSync, mkdirSync, copyFileSync, unlinkSync, statSync, readdirSync, rmdirSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { join, dirname } from 'node:path'

const PROTECTED = new Set([
  'profiles/linkbot/package.json',
  'profiles/linkbot/cordis.patch.yml',
  'profiles/linkbot/pnpm-workspace.yaml',
])

function sha256(file) {
  return createHash('sha256').update(readFileSync(file)).digest('hex')
}
function loadJson(file) {
  return JSON.parse(readFileSync(file, 'utf8'))
}
function fail(msg) { console.error('seed-factory: ' + msg); process.exit(1) }

const [mode, appDir, dataDir, extractedDir] = process.argv.slice(2)
if (!mode || !appDir || !dataDir) {
  console.error('usage: seed-factory.mjs record|merge <appDir> <dataDir> [extractedDir]')
  process.exit(2)
}
const manifestSrc = join(appDir, 'install', 'factory-manifest.json')
if (!existsSync(manifestSrc)) fail('missing ' + manifestSrc)
let newManifest
try { newManifest = loadJson(manifestSrc) } catch (e) { fail('bad factory manifest: ' + e.message) }
if (!newManifest || typeof newManifest.files !== 'object') fail('factory manifest has no files map')
const newFiles = newManifest.files

function copyFile(src, dest) {
  mkdirSync(dirname(dest), { recursive: true })
  copyFileSync(src, dest)
}

if (mode === 'record') {
  let missing = 0, bad = 0
  for (const [rel, entry] of Object.entries(newFiles)) {
    const dest = join(dataDir, rel)
    if (!existsSync(dest)) { missing++; console.error('  missing: ' + rel); continue }
    if (statSync(dest).size !== entry.size || sha256(dest) !== entry.sha256) { bad++; console.error('  mismatch: ' + rel) }
  }
  if (missing || bad) fail(`record: ${missing} missing, ${bad} mismatched of ${Object.keys(newFiles).length}`)
  mkdirSync(dataDir, { recursive: true })
  copyFile(manifestSrc, join(dataDir, '.factory-manifest.json'))
  const seed = { mode: 'fresh', actionAt: new Date().toISOString(), fileCount: newManifest.fileCount, bytes: newManifest.bytes, verified: true }
  writeFileSync(join(dataDir, '.factory-seed.json'), JSON.stringify(seed, null, 2) + '\n', 'utf8')
  console.log(`seed-factory: recorded fresh install (${newManifest.fileCount} files, ${newManifest.bytes} bytes, verified)`)
  process.exit(0)
}

if (mode === 'merge') {
  if (!extractedDir || !existsSync(extractedDir)) fail('merge: missing extractedDir ' + extractedDir)
  const oldManifestPath = join(dataDir, '.factory-manifest.json')
  let oldManifest = null
  if (existsSync(oldManifestPath)) {
    try { oldManifest = loadJson(oldManifestPath) } catch (e) { oldManifest = null }
  }
  const oldFiles = (oldManifest && oldManifest.files) || null
  const legacy = !oldFiles
  let added = 0, updated = 0, preserved = 0, removed = 0, same = 0
  const preservedPaths = []
  const newRels = Object.keys(newFiles).sort()
  for (const rel of newRels) {
    const entry = newFiles[rel]
    const src = join(extractedDir, rel)
    if (!existsSync(src)) fail('merge: package file missing in extractedDir: ' + rel)
    const dest = join(dataDir, rel)
    if (!existsSync(dest)) { copyFile(src, dest); added++; continue }
    if (PROTECTED.has(rel)) { preserved++; preservedPaths.push(rel + ' (profile file)'); continue }
    const destHash = sha256(dest)
    if (destHash === entry.sha256) { same++; continue }
    if (legacy) { copyFile(src, dest); updated++; continue }
    if (Object.prototype.hasOwnProperty.call(oldFiles, rel)) {
      if (destHash === oldFiles[rel].sha256) { copyFile(src, dest); updated++ }
      else { preserved++; preservedPaths.push(rel) }
    } else {
      preserved++; preservedPaths.push(rel + ' (user file)')
    }
  }
  if (oldFiles) {
    for (const rel of Object.keys(oldFiles).sort()) {
      if (Object.prototype.hasOwnProperty.call(newFiles, rel)) continue
      if (PROTECTED.has(rel)) continue
      const dest = join(dataDir, rel)
      if (!existsSync(dest)) continue
      try {
        if (sha256(dest) === oldFiles[rel].sha256) { unlinkSync(dest); removed++ }
        else { preserved++; preservedPaths.push(rel + ' (user-modified, kept)') }
      } catch (e) { /* keep going */ }
      // Prune now-empty directories left behind by a removed file.
      let d = dirname(dest)
      while (d.length > dataDir.length + 1) {
        try {
          if (readdirSync(d).length !== 0) break
          rmdirSync(d)
        } catch (e) { break }
        d = dirname(d)
      }
    }
  }
  copyFile(manifestSrc, oldManifestPath)
  const summary = { mode: 'merge', actionAt: new Date().toISOString(), legacy: legacy, added, updated, preserved, removed, same, fileCount: newManifest.fileCount, preservedPaths: preservedPaths.slice(0, 100) }
  writeFileSync(join(dataDir, '.factory-seed.json'), JSON.stringify(summary, null, 2) + '\n', 'utf8')
  console.log(`seed-factory: merge ${legacy ? '(legacy install -> overwrite factory paths)' : ''} added=${added} updated=${updated} preserved=${preserved} removed=${removed} same=${same}`)
  if (preservedPaths.length) console.log('  preserved: ' + preservedPaths.slice(0, 10).join(', ') + (preservedPaths.length > 10 ? ' ...' : ''))
  process.exit(0)
}

fail('unknown mode: ' + mode)

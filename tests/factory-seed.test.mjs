// Node tests for the installer-time factory seeding (scripts/seed-factory.mjs): fresh record,
// legacy upgrade, manifest-based upgrade with user-modified files preserved, profile files kept.
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, existsSync, rmSync, copyFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { tmpdir } from 'node:os'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import { spawnSync } from 'node:child_process'
import assert from 'node:assert/strict'

const here = dirname(fileURLToPath(import.meta.url))
const seedScript = join(here, '..', 'scripts', 'seed-factory.mjs')
let passed = 0
const check = (cond, name) => { assert.ok(cond, name); passed++ }
const sha = (text) => createHash('sha256').update(text).digest('hex')
const root = mkdtempSync(join(tmpdir(), 'lbw7-seedtest-'))
const write = (p, text) => { mkdirSync(dirname(p), { recursive: true }); writeFileSync(p, text) }
const run = (args) => spawnSync(process.execPath, [seedScript, ...args], { encoding: 'utf8' })

function manifestFor(files) {
  const out = { version: 1, profile: 'linkbot', fileCount: Object.keys(files).length, bytes: 0, files: {} }
  for (const [rel, text] of Object.entries(files)) { out.files[rel] = { size: Buffer.byteLength(text), sha256: sha(text) }; out.bytes += Buffer.byteLength(text) }
  return out
}
const PROFILE = 'profiles/linkbot/package.json'
const CORDIS = 'profiles/linkbot/cordis.patch.yml'
const PNPM = 'profiles/linkbot/pnpm-workspace.yaml'

// ---- record (fresh install: extracted straight into data) ----
{
  const app = join(root, 'app-record')
  const data = join(root, 'data-record')
  const files = { [PROFILE]: '{"bundles":["@kadaliao/dsh-bots"]}', [CORDIS]: '[]\n', [PNPM]: 'packages: []\n', 'profiles/linkbot/node_modules/demo/index.js': 'module.exports=1\n', 'skills/demo/SKILL.md': '# demo\n' }
  write(join(app, 'install', 'factory-manifest.json'), JSON.stringify(manifestFor(files)))
  for (const [rel, text] of Object.entries(files)) write(join(data, rel), text)
  const r = run(['record', app, data])
  check(r.status === 0, 'record: fresh extract passes verification')
  check(existsSync(join(data, '.factory-manifest.json')) && existsSync(join(data, '.factory-seed.json')), 'record: writes .factory-manifest.json and .factory-seed.json')
  check(JSON.parse(readFileSync(join(data, '.factory-seed.json'), 'utf8')).verified === true, 'record: seed summary says verified')
  // tampered/missing file must fail
  const appBad = join(root, 'app-record-bad')
  const dataBad = join(root, 'data-record-bad')
  write(join(appBad, 'install', 'factory-manifest.json'), JSON.stringify(manifestFor(files)))
  for (const [rel, text] of Object.entries(files)) write(join(dataBad, rel), rel.endsWith('SKILL.md') ? text + 'tampered' : text)
  const bad = run(['record', appBad, dataBad])
  check(bad.status !== 0, 'record: a tampered file fails verification')
}

// ---- merge (legacy install without manifest: factory paths overwritten, profile files kept) ----
{
  const app = join(root, 'app-legacy')
  const data = join(root, 'data-legacy')
  const extracted = join(root, 'x-legacy')
  const newFiles = { [PROFILE]: '{"bundles":["new"]}', [CORDIS]: '[]\n', [PNPM]: 'packages: []\n', 'profiles/linkbot/node_modules/dsh-bots/client.js': 'new-client', 'skills/demo/SKILL.md': 'new-skill' }
  write(join(app, 'install', 'factory-manifest.json'), JSON.stringify(manifestFor(newFiles)))
  for (const [rel, text] of Object.entries(newFiles)) write(join(extracted, rel), text)
  write(join(data, 'profiles/linkbot/node_modules/dsh-bots/client.js'), 'old-client')
  write(join(data, 'skills/demo/SKILL.md'), 'old-skill')
  write(join(data, PROFILE), '{"bundles":["user-added"]}')
  const r = run(['merge', app, data, extracted])
  check(r.status === 0, 'merge legacy: succeeds without an old manifest')
  check(readFileSync(join(data, 'profiles/linkbot/node_modules/dsh-bots/client.js'), 'utf8') === 'new-client', 'merge legacy: factory plugin overwritten with the new build')
  check(readFileSync(join(data, 'skills/demo/SKILL.md'), 'utf8') === 'new-skill', 'merge legacy: factory skill overwritten with the new build')
  check(readFileSync(join(data, PROFILE), 'utf8') === '{"bundles":["user-added"]}', 'merge legacy: profile package.json is never overwritten')
  const sum = JSON.parse(readFileSync(join(data, '.factory-seed.json'), 'utf8'))
  check(sum.legacy === true && sum.updated === 2 && sum.added === 2, 'merge legacy: summary counts updated/added')
}

// ---- merge (manifest present: untouched factory updated, user-modified preserved, new added, removed cleaned) ----
{
  const app = join(root, 'app-m')
  const data = join(root, 'data-m')
  const extracted = join(root, 'x-m')
  const oldFiles = {
    'profiles/linkbot/node_modules/dsh-bots/client.js': 'old-client',
    'profiles/linkbot/node_modules/dsh-bots/user-edited.js': 'old-user',
    'profiles/linkbot/node_modules/old-plugin/a.js': 'old-a',
    'skills/demo/SKILL.md': 'old-skill',
    [PROFILE]: '{"bundles":["user"]}', [CORDIS]: '[]\n', [PNPM]: 'packages: []\n',
  }
  const newFiles = {
    'profiles/linkbot/node_modules/dsh-bots/client.js': 'new-client',
    'profiles/linkbot/node_modules/dsh-bots/user-edited.js': 'new-factory-version',
    'profiles/linkbot/node_modules/new-plugin/b.js': 'new-b',
    'skills/demo/SKILL.md': 'new-skill',
    [PROFILE]: '{"bundles":["new"]}', [CORDIS]: '[]\n', [PNPM]: 'packages: []\n',
  }
  for (const [rel, text] of Object.entries(oldFiles)) write(join(data, rel), text)
  // user modified one plugin file and one skill file; another old plugin file is untouched
  write(join(data, 'profiles/linkbot/node_modules/dsh-bots/user-edited.js'), 'user-modified')
  write(join(data, 'skills/demo/SKILL.md'), 'user-modified-skill')
  write(join(data, '.factory-manifest.json'), JSON.stringify(manifestFor(oldFiles)))
  write(join(app, 'install', 'factory-manifest.json'), JSON.stringify(manifestFor(newFiles)))
  for (const [rel, text] of Object.entries(newFiles)) write(join(extracted, rel), text)
  const r = run(['merge', app, data, extracted])
  check(r.status === 0, 'merge: succeeds with an old manifest')
  check(readFileSync(join(data, 'profiles/linkbot/node_modules/dsh-bots/client.js'), 'utf8') === 'new-client', 'merge: untouched factory plugin updated')
  check(readFileSync(join(data, 'profiles/linkbot/node_modules/dsh-bots/user-edited.js'), 'utf8') === 'user-modified', 'merge: user-modified plugin file preserved')
  check(readFileSync(join(data, 'skills/demo/SKILL.md'), 'utf8') === 'user-modified-skill', 'merge: user-modified skill preserved')
  check(readFileSync(join(data, 'profiles/linkbot/node_modules/new-plugin/b.js'), 'utf8') === 'new-b', 'merge: new factory plugin added')
  check(!existsSync(join(data, 'profiles/linkbot/node_modules/old-plugin/a.js')), 'merge: untouched removed factory file deleted')
  check(readFileSync(join(data, PROFILE), 'utf8') === '{"bundles":["user"]}', 'merge: profile package.json kept')
  const sum = JSON.parse(readFileSync(join(data, '.factory-seed.json'), 'utf8'))
  check(sum.added === 1 && sum.updated === 1 && sum.preserved === 5 && sum.removed === 1 && sum.same === 0, 'merge: summary counts added/updated/preserved/removed/same')
  const newManifest = JSON.parse(readFileSync(join(data, '.factory-manifest.json'), 'utf8'))
  check(newManifest.files['profiles/linkbot/node_modules/dsh-bots/client.js'].sha256 === sha('new-client'), 'merge: records the new manifest after merging')
}

rmSync(root, { recursive: true, force: true })
console.log(`${passed} passed, 0 failed`)

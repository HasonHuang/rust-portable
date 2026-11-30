#!/usr/bin/env node
// Publish the packages produced by scripts/npm/build.mjs.
//
// Chunks are published first, then the platform packages, then the entry
// package. A failed publish stops the run so the registry never exposes a
// meta package whose chunks are missing. Revision versions also get an r<N>
// dist-tag after the publish.
//
// Usage:
//   node scripts/npm/publish.mjs
//   node scripts/npm/publish.mjs --dry-run
//   node scripts/npm/publish.mjs --allow-partial
//   NPM_TRUSTED_PUBLISHING=1 node scripts/npm/publish.mjs  # GitHub Actions OIDC
//   NPM_PROVENANCE=1 node scripts/npm/publish.mjs   # optional; CI with id-token only

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const dryRun = process.argv.includes('--dry-run');
const allowPartial = process.argv.includes('--allow-partial');
const trustedPublishing = process.argv.includes('--trusted-publishing')
  || process.env.NPM_TRUSTED_PUBLISHING === '1';
const dirIndex = process.argv.indexOf('--dir');
const root = dirIndex >= 0 && process.argv[dirIndex + 1]
  ? path.resolve(process.argv[dirIndex + 1])
  : path.join(REPO, 'build', 'npm');

if (!fs.existsSync(root)) {
  console.error('[publish-npm] build/npm does not exist. Run scripts/npm/build.mjs first.');
  process.exit(1);
}

function fail(message) {
  console.error(`[publish-npm] ${message}`);
  process.exit(1);
}

function readManifest(directory) {
  const file = path.join(directory, 'package.json');
  if (!fs.existsSync(file)) {
    fail(`missing ${file}`);
  }
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

// Node 20+ refuses to spawn .cmd files without a shell on Windows. Calling
// npm's JavaScript entry point directly avoids shell quoting problems with
// repository paths that contain spaces.
function npmInvocation() {
  if (process.platform !== 'win32') {
    return { file: 'npm', prefix: [] };
  }
  const candidates = [
    process.env.npm_execpath,
    path.join(path.dirname(process.execPath), 'node_modules', 'npm', 'bin', 'npm-cli.js')
  ].filter(Boolean);
  for (const candidate of candidates) {
    if (candidate.endsWith('.js') && fs.existsSync(candidate)) {
      return { file: process.execPath, prefix: [candidate] };
    }
  }
  return { file: 'npm.cmd', prefix: [] };
}

const npm = npmInvocation();

function run(args) {
  console.log(`\n> npm ${args.join(' ')}`);
  const result = spawnSync(npm.file, [...npm.prefix, ...args], { stdio: 'inherit' });
  if (result.error) {
    console.error(result.error);
    process.exit(1);
  }
  if (result.status !== 0) {
    process.exit(result.status ?? 1);
  }
}

function whoami() {
  const result = spawnSync(npm.file, [...npm.prefix, 'whoami'], { encoding: 'utf8' });
  return result.status === 0 ? result.stdout.trim() : '';
}

function isPublished(name, version) {
  const result = spawnSync(
    npm.file,
    [...npm.prefix, 'view', `${name}@${version}`, 'version', '--json', '--prefer-online'],
    { encoding: 'utf8' }
  );
  return result.status === 0;
}

const user = whoami();
if (!user && !dryRun && !trustedPublishing) {
  fail('Not logged in to npm. Run `npm login`, set NODE_AUTH_TOKEN, or use trusted publishing.');
}
if (user) {
  console.log(`[publish-npm] Publishing as ${user}`);
} else if (trustedPublishing) {
  console.log('[publish-npm] Using npm trusted publishing (OIDC).');
}

const platformKeys = fs.readdirSync(root, { withFileTypes: true })
  .filter((entry) => entry.isDirectory())
  .map((entry) => entry.name)
  .filter((name) => fs.existsSync(path.join(root, name, 'platform', 'package.json')))
  .sort();

if (platformKeys.length === 0) {
  fail('no platform packages found in build/npm');
}

const chunkDirs = [];
const platformDirs = [];
for (const key of platformKeys) {
  const platformRoot = path.join(root, key);
  const chunks = fs.readdirSync(platformRoot)
    .filter((name) => /^chunk-[0-9]+$/.test(name))
    .sort()
    .map((name) => path.join(platformRoot, name));
  if (chunks.length === 0) {
    fail(`no chunks found for ${key}`);
  }
  chunkDirs.push(...chunks);
  platformDirs.push(path.join(platformRoot, 'platform'));
}

const metaDir = path.join(root, 'meta');
const meta = readManifest(metaDir);
const builtPlatformNames = new Set(platformDirs.map((directory) => readManifest(directory).name));

for (const name of Object.keys(meta.optionalDependencies ?? {})) {
  if (!builtPlatformNames.has(name)) {
    if (allowPartial) {
      console.warn(`[publish-npm] WARNING: ${name} is not built; publishing a partial set.`);
    } else {
      fail(`${name} is missing. Build all platforms, or pass --allow-partial.`);
    }
  }
}

const chunkNames = new Set(chunkDirs.map((directory) => readManifest(directory).name));
for (const directory of platformDirs) {
  const manifest = readManifest(directory);
  for (const dependency of Object.keys(manifest.dependencies ?? {})) {
    if (!chunkNames.has(dependency)) {
      fail(`${manifest.name} depends on ${dependency}, but that chunk was not built.`);
    }
  }
}

const ordered = [...chunkDirs, ...platformDirs, metaDir];
const revisionMatch = /-r(\d+)$/.exec(meta.version);
const revisionTag = revisionMatch ? `r${revisionMatch[1]}` : '';

for (const directory of ordered) {
  const { name, version } = readManifest(directory);
  console.log(`\n[publish-npm] ${name}@${version}`);

  if (!dryRun && isPublished(name, version)) {
    console.log('[publish-npm] Already published, skipping.');
    continue;
  }

  const args = [
    'publish',
    directory,
    '--access', 'public',
    '--tag', 'latest',
    '--fetch-timeout=1800000',
    '--fetch-retries=2'
  ];
  if (process.env.NPM_PROVENANCE === '1') {
    args.push('--provenance');
  }
  if (dryRun) {
    args.push('--dry-run');
  }
  run(args);
}

console.log(`\n[publish-npm] ${dryRun ? 'Dry run complete' : 'All packages published'}.`);

// Revision releases also get a short dist-tag such as "r1". Users can install
// an exact revision with "npm install package@r1".
if (!dryRun && revisionTag) {
  for (const directory of [...platformDirs, metaDir]) {
    const { name, version } = readManifest(directory);
    console.log(`\n[publish-npm] ${name}@${version} -> dist-tag ${revisionTag}`);
    run(['dist-tag', 'add', `${name}@${version}`, revisionTag]);
  }
}

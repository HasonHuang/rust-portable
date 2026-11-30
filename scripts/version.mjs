#!/usr/bin/env node
// Read and validate versions.env.
//
// Usage:
//   node scripts/version.mjs check
//   node scripts/version.mjs --json
//   node scripts/version.mjs --env
//   node scripts/version.mjs --github-output
//   node scripts/version.mjs --file PATH --json
//
// RUST_VERSION is the Rust toolchain version.
// RELEASE_VERSION is the product release version.
// The release version must start with the Rust version.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const FILE_NAME = 'versions.env';
const KEYS = new Set(['RUST_VERSION', 'RELEASE_VERSION']);
const RUST_PATTERN = /^\d+\.\d+\.\d+$/;
const RELEASE_PATTERN = /^(\d+\.\d+\.\d+)(-r\d+)?$/;

export function parseVersions(text, file = FILE_NAME) {
  const values = new Map();
  const lines = text.split(/\r?\n/);

  lines.forEach((line, index) => {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) {
      return;
    }

    const separator = trimmed.indexOf('=');
    if (separator <= 0) {
      throw new Error(`${file}:${index + 1}: expected KEY=VALUE`);
    }

    const key = trimmed.slice(0, separator).trim();
    const value = trimmed.slice(separator + 1).trim();
    if (!KEYS.has(key)) {
      throw new Error(`${file}:${index + 1}: unknown key '${key}'. Use RUST_VERSION or RELEASE_VERSION.`);
    }
    if (values.has(key)) {
      throw new Error(`${file}:${index + 1}: duplicate key '${key}'.`);
    }
    if (!value) {
      throw new Error(`${file}:${index + 1}: empty value for '${key}'.`);
    }
    values.set(key, value);
  });

  const rustVersion = values.get('RUST_VERSION');
  const releaseVersion = values.get('RELEASE_VERSION');
  if (!rustVersion) {
    throw new Error(`${file}: missing RUST_VERSION.`);
  }
  if (!releaseVersion) {
    throw new Error(`${file}: missing RELEASE_VERSION.`);
  }
  if (!RUST_PATTERN.test(rustVersion)) {
    throw new Error(`${file}: invalid RUST_VERSION '${rustVersion}'. Use MAJOR.MINOR.PATCH.`);
  }

  const releaseMatch = RELEASE_PATTERN.exec(releaseVersion);
  if (!releaseMatch) {
    throw new Error(
      `${file}: invalid RELEASE_VERSION '${releaseVersion}'. ` +
      'Use MAJOR.MINOR.PATCH or MAJOR.MINOR.PATCH-rN.'
    );
  }
  if (releaseMatch[1] !== rustVersion) {
    throw new Error(
      `${file}: RELEASE_VERSION '${releaseVersion}' must start with ` +
      `RUST_VERSION '${rustVersion}'.`
    );
  }

  const revision = releaseMatch[2] ? releaseMatch[2].slice(1) : '';
  return {
    rustVersion,
    releaseVersion,
    revision,
    tag: `v${releaseVersion}`,
    assetVersion: releaseVersion,
    npmVersion: releaseVersion
  };
}

export function readVersions(file = path.join(REPO, FILE_NAME)) {
  let text;
  try {
    text = fs.readFileSync(file, 'utf8');
  } catch (error) {
    throw new Error(`cannot read ${file}: ${error.message}`);
  }
  return parseVersions(text, file);
}

function optionValue(args, name) {
  const index = args.indexOf(name);
  if (index < 0) {
    return '';
  }
  if (index + 1 >= args.length) {
    throw new Error(`${name} needs a value`);
  }
  return args[index + 1];
}

function printEnv(versions) {
  process.stdout.write([
    `RUST_VERSION=${versions.rustVersion}`,
    `RELEASE_VERSION=${versions.releaseVersion}`,
    `REVISION=${versions.revision}`,
    `TAG=${versions.tag}`,
    `ASSET_VERSION=${versions.assetVersion}`,
    `NPM_VERSION=${versions.npmVersion}`,
    ''
  ].join('\n'));
}

function printGithubOutput(versions) {
  process.stdout.write([
    `rust_version=${versions.rustVersion}`,
    `release_version=${versions.releaseVersion}`,
    `revision=${versions.revision}`,
    `asset_version=${versions.assetVersion}`,
    `tag=${versions.tag}`,
    `npm_version=${versions.npmVersion}`,
    ''
  ].join('\n'));
}

function printCheck(file, versions) {
  console.log(`[version] file    : ${file}`);
  console.log(`[version] Rust    : ${versions.rustVersion}`);
  console.log(`[version] Release : ${versions.releaseVersion}`);
  console.log(`[version] Tag     : ${versions.tag}`);
  if (versions.revision) {
    console.log(`[version] Revision: ${versions.revision}`);
  }
  console.log('[version] OK');
}

function main() {
  const args = process.argv.slice(2);
  const file = path.resolve(optionValue(args, '--file') || path.join(REPO, FILE_NAME));
  const versions = readVersions(file);

  if (args.includes('--env')) {
    printEnv(versions);
    return;
  }
  if (args.includes('--github-output')) {
    printGithubOutput(versions);
    return;
  }
  if (args.includes('--json')) {
    process.stdout.write(`${JSON.stringify(versions, null, 2)}\n`);
    return;
  }
  if (args.includes('check') || args.length === 0) {
    printCheck(file, versions);
    return;
  }

  throw new Error(`unknown option: ${args.join(' ')}`);
}

const invokedDirectly = process.argv[1]
  && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));
if (invokedDirectly) {
  try {
    main();
  } catch (error) {
    console.error(`[version] ERROR: ${error.message}`);
    process.exitCode = 1;
  }
}

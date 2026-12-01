#!/usr/bin/env node
// Parse and validate a release tag.
//
// Usage:
//   node scripts/version.mjs --tag v1.100.1-r1 --env
//   node scripts/version.mjs --tag v1.100.1 --json
//   node scripts/version.mjs check --tag v1.100.1-r1
//
// The tag is the only version source.
// v<MAJOR.MINOR.PATCH> is a normal release.
// v<MAJOR.MINOR.PATCH>-r<N> is a packaging revision.

import path from 'node:path';
import { fileURLToPath } from 'node:url';

const TAG_PATTERN = /^v(\d+\.\d+\.\d+)(-r\d+)?$/;

export function parseTag(tag) {
  const match = TAG_PATTERN.exec(tag);
  if (!match) {
    throw new Error(
      `invalid tag '${tag}'. Use vMAJOR.MINOR.PATCH or ` +
      'vMAJOR.MINOR.PATCH-rN.'
    );
  }

  const rustVersion = match[1];
  const releaseVersion = tag.slice(1);
  const revision = match[2] ? match[2].slice(1) : '';
  return {
    rustVersion,
    releaseVersion,
    revision,
    tag,
    assetVersion: releaseVersion,
    npmVersion: releaseVersion
  };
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

function printCheck(versions) {
  console.log(`[version] Tag     : ${versions.tag}`);
  console.log(`[version] Rust    : ${versions.rustVersion}`);
  console.log(`[version] Release : ${versions.releaseVersion}`);
  if (versions.revision) {
    console.log(`[version] Revision: ${versions.revision}`);
  }
  console.log('[version] OK');
}

function main() {
  const args = process.argv.slice(2);
  const tag = optionValue(args, '--tag').trim();
  if (!tag) {
    throw new Error('--tag is required');
  }

  const versions = parseTag(tag);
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
  if (args.includes('check') || args.length === 2) {
    printCheck(versions);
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

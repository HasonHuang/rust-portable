#!/usr/bin/env node
'use strict';

// Entry point for @scope/rust-portable.
// It selects the platform package and runs its setup command.

const { spawnSync } = require('node:child_process');
const pkg = require('./package.json');

const args = process.argv.slice(2);
const command = args[0];

function usage() {
  console.log(`Usage: rust-portable <command>

Commands:
  setup       Install the portable Rust toolchain. Interactive by default.
  version     Show the package version.
  help        Show this help.

Examples:
  npx ${pkg.name} setup
  npx ${pkg.name} setup --non-interactive
  npx ${pkg.name} setup --help`);
}

function fail(message) {
  console.error(`[rust-portable] ERROR: ${message}`);
  process.exit(1);
}

if (!command || command === 'help' || command === '--help' || command === '-h') {
  usage();
  process.exit(0);
}

if (command === 'version' || command === '--version' || command === '-v') {
  console.log(pkg.version);
  process.exit(0);
}

if (command !== 'setup') {
  console.error(`[rust-portable] ERROR: unknown command: ${command}`);
  usage();
  process.exit(1);
}

if (process.platform === 'linux' && typeof process.getuid === 'function'
  && process.getuid() === 0 && process.env.SUDO_USER) {
  fail('Do not run npx with sudo. Run npx as your user; setup uses sudo when needed.');
}

const key = `${process.platform}-${process.arch}`;
const optional = pkg.optionalDependencies || {};
const platformPackage = Object.keys(optional).find((name) => name.endsWith(`-${key}`));

if (!platformPackage) {
  const supported = Object.keys(optional)
    .map((name) => name.slice(name.lastIndexOf('rust-portable-') + 'rust-portable-'.length))
    .join(', ');
  fail(`unsupported platform: ${key}. Supported platforms: ${supported}.`);
}

let setupPath;
try {
  setupPath = require.resolve(`${platformPackage}/setup.js`);
} catch {
  fail(
    `the platform package ${platformPackage} is not installed.\n` +
    'Do not use --omit=optional, --no-optional or --ignore-scripts.\n' +
    'If an earlier install failed, clear the npx cache and run setup again:\n' +
    '  Linux/macOS: rm -rf ~/.npm/_npx\n' +
    '  Windows:     Remove-Item -Recurse -Force "$env:LOCALAPPDATA\\npm-cache\\_npx"'
  );
}

const result = spawnSync(process.execPath, [setupPath, ...args.slice(1)], {
  stdio: 'inherit'
});

if (result.error) {
  fail(`cannot run setup: ${result.error.message}`);
}
process.exit(result.status ?? 1);

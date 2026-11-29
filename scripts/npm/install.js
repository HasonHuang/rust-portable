#!/usr/bin/env node
'use strict';

// Platform package postinstall.
//
// Joins the npm data chunks, verifies the archive, and extracts the portable
// Rust toolchain into `rust-portable` in the directory where npm was run.
// The setup command in the entry package controls installation under npx.

const fs = require('node:fs');
const path = require('node:path');

const archive = require('./archive.json');
const pkg = require('./package.json');
const {
  extractBundle,
  bundleInfo,
  isBundle,
  isEmptyDirectory,
  looksLikeBundle,
  sameRelease
} = require('./extract');

function log(message) {
  console.log(`[rust-portable] ${message}`);
}

function fail(message) {
  console.error(`[rust-portable] ${message}`);
  process.exitCode = 1;
  throw new Error(message);
}

function invocationDirectory() {
  if (process.env.INIT_CWD) return path.resolve(process.env.INIT_CWD);
  if (process.env.npm_config_local_prefix) return path.resolve(process.env.npm_config_local_prefix);

  const cwd = process.cwd();
  const marker = `${path.sep}node_modules${path.sep}`;
  const index = cwd.indexOf(marker);
  return index === -1 ? cwd : cwd.slice(0, index);
}

function defaultDestination() {
  if (process.env.RUST_PORTABLE_INSTALL_DIR) {
    return path.resolve(process.env.RUST_PORTABLE_INSTALL_DIR);
  }
  return path.join(invocationDirectory(), 'rust-portable');
}

function printNextSteps(destination) {
  console.log('');
  log('Next steps:');
  if (archive.platform === 'win32-x64') {
    log(`  1. Run "${path.join(destination, 'windows', 'configure-env.bat')}"`);
    log('  2. Open a new terminal');
    log(`  3. Run "${path.join(destination, 'windows', 'doctor.bat')}"`);
  } else {
    log(`  1. Run "bash ${path.join(destination, 'linux', 'install.sh')}"`);
    log('  2. Open a new terminal, or source env.sh');
    log('  3. Run "<prefix>/share/rust-portable/doctor.sh"');
  }
}

function main() {
  if (process.env.npm_command === 'exec') {
    // npx: the entry package CLI runs setup.js. Do not extract twice.
    return;
  }

  const current = `${process.platform}-${process.arch}`;
  if (current !== archive.platform) {
    fail(`This package is for ${archive.platform}, not ${current}.`);
  }

  const destination = defaultDestination();
  if (archive.platform === 'win32-x64' && /\s/.test(destination)) {
    fail(
      `Install path contains spaces: ${destination}\n` +
      'Set RUST_PORTABLE_INSTALL_DIR to a path without spaces, for example C:\\rust-portable.'
    );
  }

  const force = process.env.RUST_PORTABLE_FORCE === '1';

  if (fs.existsSync(destination)) {
    if (!fs.statSync(destination).isDirectory()) {
      fail(`Destination exists and is not a directory: ${destination}`);
    }

    const info = bundleInfo(destination);
    if (isBundle(destination, archive.platform) && sameRelease(info, archive) && !force) {
      log(`${pkg.version} is already installed at ${destination}`);
      printNextSteps(destination);
      return;
    }

    if (!looksLikeBundle(destination, archive.platform)
      && !isEmptyDirectory(destination)
      && !force) {
      fail(
        `Destination is not a rust-portable install: ${destination}\n` +
        'Choose another RUST_PORTABLE_INSTALL_DIR, or set RUST_PORTABLE_FORCE=1.'
      );
    }

    if (looksLikeBundle(destination, archive.platform) && !sameRelease(info, archive) && !force) {
      const installed = info.version || 'an unknown version';
      fail(
        `Destination contains rust-portable ${installed}: ${destination}\n` +
        'Set RUST_PORTABLE_FORCE=1 to replace it.'
      );
    }
  }

  const staging = extractBundle(archive, destination);
  if (fs.existsSync(destination)) {
    fs.rmSync(destination, { recursive: true, force: true });
  }
  fs.renameSync(staging, destination);
  fs.writeFileSync(path.join(destination, '.installed'), `${pkg.version}\n${archive.sha256}\n`);
  log(`Installed to ${destination}`);
  if (archive.platform !== 'win32-x64') {
    log('The bundle is extracted. Run linux/install.sh to install it to a prefix.');
  }
  printNextSteps(destination);
}

try {
  main();
} catch (error) {
  if (!process.exitCode) {
    console.error(error.stack || String(error));
    process.exitCode = 1;
  }
  process.exit(process.exitCode);
}

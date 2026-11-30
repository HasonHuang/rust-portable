'use strict';

// Shared helpers for npm platform packages.
// The helpers join the data chunks, verify the archive, and extract it.

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');
const { createRequire } = require('node:module');

const requireFromHere = createRequire(__filename);
const BUFFER_SIZE = 1024 * 1024;

function fail(message) {
  const error = new Error(message);
  error.rustPortable = true;
  throw error;
}

function partPath(part) {
  const packageJson = requireFromHere.resolve(`${part.package}/package.json`);
  return path.join(path.dirname(packageJson), part.file);
}

function joinArchive(archive, destination) {
  const hash = crypto.createHash('sha256');
  const buffer = Buffer.allocUnsafe(BUFFER_SIZE);
  const out = fs.openSync(destination, 'w');
  let written = 0;

  try {
    for (const part of archive.parts) {
      const source = partPath(part);
      const stat = fs.statSync(source);
      if (stat.size !== part.bytes) {
        fail(`Chunk size mismatch for ${source}: expected ${part.bytes}, got ${stat.size}`);
      }

      const input = fs.openSync(source, 'r');
      let remaining = part.bytes;
      try {
        while (remaining > 0) {
          const want = Math.min(buffer.length, remaining);
          const read = fs.readSync(input, buffer, 0, want, null);
          if (read <= 0) {
            fail(`Unexpected end of ${source}`);
          }
          hash.update(buffer.subarray(0, read));
          fs.writeSync(out, buffer, 0, read);
          written += read;
          remaining -= read;
        }
      } finally {
        fs.closeSync(input);
      }
    }
  } finally {
    fs.closeSync(out);
  }

  const actual = hash.digest('hex');
  if (written !== archive.size) {
    fail(`Archive size mismatch: expected ${archive.size}, got ${written}`);
  }
  if (actual !== archive.sha256.toLowerCase()) {
    fail(`Archive SHA256 mismatch: expected ${archive.sha256}, got ${actual}`);
  }
}

function tarCommand() {
  if (process.platform !== 'win32') {
    return 'tar';
  }
  const candidate = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'tar.exe');
  if (!fs.existsSync(candidate)) {
    fail(`Windows tar.exe was not found at ${candidate}. Windows 10 1803 or newer is required.`);
  }
  return candidate;
}

function extractArchive(archivePath, type, destination) {
  fs.mkdirSync(destination, { recursive: true });
  const args = type === 'zip'
    ? ['-xf', archivePath, '-C', destination, '--strip-components=1']
    : ['-xzf', archivePath, '-C', destination, '--strip-components=1'];
  const result = spawnSync(tarCommand(), args, { stdio: 'inherit' });
  if (result.error) {
    fail(`Cannot run tar: ${result.error.message}`);
  }
  if (result.status !== 0) {
    fail(`tar failed with exit code ${result.status}`);
  }
}

function verifyBundle(directory, platform) {
  if (platform === 'win32-x64') {
    for (const relative of ['windows/configure-env.bat', 'windows/doctor.bat']) {
      if (!fs.existsSync(path.join(directory, relative))) {
        fail(`The archive is missing ${relative}.`);
      }
    }
    return;
  }
  if (platform === 'linux-x64' || platform === 'linux-arm64') {
    if (!fs.existsSync(path.join(directory, 'linux', 'install.sh'))) {
      fail('The archive is missing linux/install.sh.');
    }
    return;
  }
  fail(`Unsupported platform: ${platform}`);
}

function archiveExtension(type) {
  return type === 'zip' ? 'zip' : 'tar.gz';
}

function extractBundle(archive, destination) {
  const parent = path.dirname(destination);
  fs.mkdirSync(parent, { recursive: true });
  const suffix = `${process.pid}-${Date.now()}`;
  const temporaryArchive = path.join(
    os.tmpdir(),
    `rust-portable-${archive.platform}-${suffix}.${archiveExtension(archive.type)}`
  );
  const staging = path.join(parent, `.staging-${archive.platform}-${suffix}`);

  fs.rmSync(staging, { recursive: true, force: true });
  fs.mkdirSync(staging, { recursive: true });

  try {
    joinArchive(archive, temporaryArchive);
    extractArchive(temporaryArchive, archive.type, staging);
    verifyBundle(staging, archive.platform);
    return staging;
  } catch (error) {
    fs.rmSync(staging, { recursive: true, force: true });
    throw error;
  } finally {
    fs.rmSync(temporaryArchive, { force: true });
  }
}

function readText(file) {
  try {
    return fs.readFileSync(file, 'utf8');
  } catch {
    return '';
  }
}

function readRelease(directory) {
  const rustVersion = readText(path.join(directory, 'RUST_VERSION')).trim()
    || readText(path.join(directory, 'VERSION')).trim();
  const releaseVersion = readText(path.join(directory, 'RELEASE_VERSION')).trim();
  const buildInfo = readText(path.join(directory, 'BUILD-INFO.txt'));
  const match = /^Bundle revision:[ \t]*(\S+)[ \t]*$/m.exec(buildInfo);
  let revision = match && match[1] !== 'none' ? match[1] : '';
  if (!revision) {
    const revisionMatch = /-r(\d+)$/.exec(releaseVersion);
    if (revisionMatch) {
      revision = `r${revisionMatch[1]}`;
    }
  }
  return {
    version: releaseVersion || rustVersion,
    rustVersion,
    releaseVersion,
    revision
  };
}

function installedInfo(directory, platform) {
  if (platform === 'win32-x64') {
    return readRelease(directory);
  }
  const root = path.join(directory, 'share', 'rust-portable');
  return readRelease(root);
}

function bundleInfo(directory) {
  return readRelease(directory);
}

function isComplete(directory, platform) {
  if (platform === 'win32-x64') {
    return fs.existsSync(path.join(directory, 'windows', 'cargo', 'bin', 'cargo.exe'))
      && fs.existsSync(path.join(directory, 'windows', 'configure-env.bat'));
  }
  return fs.existsSync(path.join(directory, 'bin', 'rustc'))
    && fs.existsSync(path.join(directory, 'share', 'rust-portable', 'VERSION'));
}

function isBundle(directory, platform) {
  if (platform === 'win32-x64') {
    return isComplete(directory, platform);
  }
  return fs.existsSync(path.join(directory, 'linux', 'install.sh'))
    && fs.existsSync(path.join(directory, 'VERSION'));
}

function looksLikeInstall(directory, platform) {
  return isComplete(directory, platform) || Boolean(installedInfo(directory, platform).version);
}

function looksLikeBundle(directory, platform) {
  return isBundle(directory, platform) || Boolean(bundleInfo(directory).version);
}

function isEmptyDirectory(directory) {
  try {
    return fs.readdirSync(directory).length === 0;
  } catch {
    return false;
  }
}

function releaseKey(info) {
  if (info.releaseVersion) {
    return info.releaseVersion;
  }
  if (info.version && info.revision) {
    return `${info.version}-${info.revision}`;
  }
  return info.version || info.rustVersion || '';
}

function sameRelease(info, archive) {
  const archiveKey = archive.releaseVersion
    || (archive.bundleRevision
      ? `${archive.bundleVersion}-${archive.bundleRevision}`
      : archive.bundleVersion);
  return releaseKey(info) === (archiveKey || '');
}

module.exports = {
  fail,
  extractBundle,
  bundleInfo,
  installedInfo,
  isBundle,
  isComplete,
  isEmptyDirectory,
  looksLikeBundle,
  looksLikeInstall,
  sameRelease
};

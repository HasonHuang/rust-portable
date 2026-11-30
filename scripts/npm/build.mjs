#!/usr/bin/env node
// Build npm packages for the Windows and Linux portable bundles.
//
// Each release asset is split into 100 MiB data chunks. Each chunk is
// published as its own npm package so that no single tarball approaches the
// registry's practical upload limit. A platform package depends on every
// chunk, joins them back together, verifies the SHA256, and extracts the
// archive. The entry package contains the `rust-portable` CLI.
//
// Usage:
//   node scripts/npm/build.mjs                  # version from VERSION
//   node scripts/npm/build.mjs r3               # revision package, e.g. 1.100.0-r3
//   node scripts/npm/build.mjs --platform linux-arm64
//   NPM_SCOPE=ihason node scripts/npm/build.mjs
//   NPM_SCOPE=ihason NPM_CHUNK_MB=50 node scripts/npm/build.mjs
//
// Output: build/npm/

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const BUFFER_SIZE = 1024 * 1024;

const PLATFORMS = [
  {
    key: 'win32-x64',
    label: 'Windows x64',
    os: ['win32'],
    cpu: ['x64'],
    assetSuffix: 'windows-x64.zip',
    type: 'zip',
    sumsFile: 'SHA256SUMS'
  },
  {
    key: 'linux-x64',
    label: 'Linux x64',
    os: ['linux'],
    cpu: ['x64'],
    assetSuffix: 'linux-x64.tar.gz',
    type: 'tar.gz',
    sumsFile: 'SHA256SUMS.linux-x64'
  },
  {
    key: 'linux-arm64',
    label: 'Linux arm64',
    os: ['linux'],
    cpu: ['arm64'],
    assetSuffix: 'linux-arm64.tar.gz',
    type: 'tar.gz',
    sumsFile: 'SHA256SUMS.linux-arm64'
  }
];

const REPOSITORY = {
  type: 'git',
  url: 'git+https://github.com/HasonHuang/rust-portable.git'
};
const HOMEPAGE = 'https://github.com/HasonHuang/rust-portable#readme';
const BUGS = { url: 'https://github.com/HasonHuang/rust-portable/issues' };
const AUTHOR = 'Hason Huang';
const KEYWORDS = ['rust', 'toolchain', 'portable', 'windows', 'linux'];

function fail(message) {
  console.error(`[build-npm] ${message}`);
  process.exit(1);
}

function writeJson(file, value) {
  fs.writeFileSync(file, `${JSON.stringify(value, null, 2)}\n`);
}

function pad(number) {
  return String(number).padStart(2, '0');
}

function sha256File(file) {
  const hash = crypto.createHash('sha256');
  const buffer = Buffer.allocUnsafe(BUFFER_SIZE);
  const fd = fs.openSync(file, 'r');
  try {
    let read;
    while ((read = fs.readSync(fd, buffer, 0, buffer.length, null)) > 0) {
      hash.update(buffer.subarray(0, read));
    }
  } finally {
    fs.closeSync(fd);
  }
  return hash.digest('hex');
}

function parseArgs() {
  const result = {
    revision: '',
    platforms: [],
    distDir: path.join(REPO, 'dist'),
    outputDir: path.join(REPO, 'build', 'npm'),
    chunkMiB: Number(process.env.NPM_CHUNK_MB ?? '100')
  };
  const positional = [];

  for (let index = 2; index < process.argv.length; index += 1) {
    const arg = process.argv[index];
    if (arg === '--revision') {
      if (index + 1 >= process.argv.length) fail('--revision needs a value');
      result.revision = process.argv[index + 1];
      index += 1;
    } else if (arg.startsWith('--revision=')) {
      result.revision = arg.slice('--revision='.length);
    } else if (arg === '--platform') {
      if (index + 1 >= process.argv.length) fail('--platform needs a value');
      result.platforms.push(process.argv[index + 1]);
      index += 1;
    } else if (arg.startsWith('--platform=')) {
      result.platforms.push(arg.slice('--platform='.length));
    } else if (arg === '--dist-dir') {
      if (index + 1 >= process.argv.length) fail('--dist-dir needs a value');
      result.distDir = process.argv[index + 1];
      index += 1;
    } else if (arg.startsWith('--dist-dir=')) {
      result.distDir = arg.slice('--dist-dir='.length);
    } else if (arg === '--output-dir') {
      if (index + 1 >= process.argv.length) fail('--output-dir needs a value');
      result.outputDir = process.argv[index + 1];
      index += 1;
    } else if (arg.startsWith('--output-dir=')) {
      result.outputDir = arg.slice('--output-dir='.length);
    } else if (arg === '--chunk-mb') {
      if (index + 1 >= process.argv.length) fail('--chunk-mb needs a value');
      result.chunkMiB = Number(process.argv[index + 1]);
      index += 1;
    } else if (arg.startsWith('--chunk-mb=')) {
      result.chunkMiB = Number(arg.slice('--chunk-mb='.length));
    } else if (arg === '-h' || arg === '--help') {
      console.log(`Usage: node scripts/npm/build.mjs [options] [revision]

Options:
  --revision REV       Optional revision, for example r3.
  --platform KEY       Build one platform: win32-x64, linux-x64, linux-arm64.
                       Repeat to build more than one. Default: all platforms.
  --dist-dir DIR       Release asset directory. Default: dist
  --output-dir DIR     Output directory. Default: build/npm
  --chunk-mb N         Chunk size in MiB. Default: 100 (or NPM_CHUNK_MB).
  -h, --help           Show this help.

Required release assets in the asset directory:
  rust-portable-v<version>[-r<N>]-windows-x64.zip
  rust-portable-v<version>[-r<N>]-linux-x64.tar.gz
  rust-portable-v<version>[-r<N>]-linux-arm64.tar.gz

Checksums:
  SHA256SUMS (Windows, or the merged release file)
  SHA256SUMS.linux-x64
  SHA256SUMS.linux-arm64`);
      process.exit(0);
    } else if (arg.startsWith('-')) {
      fail(`unknown option: ${arg}`);
    } else {
      positional.push(arg);
    }
  }

  if (positional.length > 1) {
    fail(`unexpected arguments: ${positional.join(' ')}`);
  }
  if (positional.length === 1) {
    if (result.revision) fail('use one revision value, not both positional and --revision');
    result.revision = positional[0];
  }

  result.revision = result.revision.trim();
  if (result.revision && !/^r[0-9]+$/.test(result.revision)) {
    fail(`invalid revision '${result.revision}'. Use r<N>, for example r3.`);
  }

  if (!Number.isInteger(result.chunkMiB) || result.chunkMiB < 1 || result.chunkMiB > 200) {
    fail(`invalid chunk size '${result.chunkMiB}'. Use an integer between 1 and 200.`);
  }

  const known = new Set(PLATFORMS.map((platform) => platform.key));
  for (const key of result.platforms) {
    if (!known.has(key)) {
      fail(`invalid platform '${key}'. Use: ${[...known].join(', ')}`);
    }
  }
  result.platforms = result.platforms.length
    ? [...new Set(result.platforms)]
    : PLATFORMS.map((platform) => platform.key);

  result.distDir = path.resolve(result.distDir);
  result.outputDir = path.resolve(result.outputDir);
  return result;
}

const options = parseArgs();
const CHUNK_SIZE = options.chunkMiB * 1024 * 1024;

const version = fs.readFileSync(path.join(REPO, 'VERSION'), 'utf8').trim();
if (!/^\d+\.\d+\.\d+$/.test(version)) {
  fail(`invalid VERSION '${version}'. Use MAJOR.MINOR.PATCH.`);
}

const pkgVersion = options.revision ? `${version}-${options.revision}` : version;
const assetVersion = pkgVersion;

const scope = (process.env.NPM_SCOPE ?? '').trim().toLowerCase()
  .replace(/^@/, '')
  .replace(/\/$/, '');
if (scope && !/^[a-z0-9][a-z0-9._~-]*$/.test(scope)) {
  fail(`invalid NPM_SCOPE '${scope}'.`);
}
const prefix = scope ? `@${scope}/` : '';
const metaName = `${prefix}rust-portable`;

function platformName(key) {
  return `${prefix}rust-portable-${key}`;
}

function chunkName(key, number) {
  return `${platformName(key)}-chunk-${pad(number)}`;
}

function expectedHash(platform, assetName) {
  const candidates = [...new Set([platform.sumsFile, 'SHA256SUMS'])];
  const paths = candidates
    .map((name) => path.join(options.distDir, name))
    .filter((file) => fs.existsSync(file));
  if (paths.length === 0) {
    fail(`missing checksum file: ${candidates.join(' or ')}`);
  }
  for (const sumsPath of paths) {
    const hash = fs.readFileSync(sumsPath, 'utf8')
      .split(/\r?\n/)
      .map((line) => line.trim())
      .find((line) => line.endsWith(`  ${assetName}`))
      ?.split(/\s+/)[0];
    if (hash && /^[0-9a-f]{64}$/i.test(hash)) {
      return hash.toLowerCase();
    }
  }
  fail(`no checksum file contains a valid entry for ${assetName}`);
}

function writeChunkReadme(directory, name, index, count, label) {
  fs.writeFileSync(path.join(directory, 'README.md'), `# ${name}

Data chunk ${index} of ${count} for the rust-portable ${label} bundle.

This package contains binary data only. Install \`${metaName}\` or the
platform package instead of installing this package directly.

The extracted bundle contains third-party toolchains with their own licenses.
See \`shared/licenses/\` and \`shared/THIRD-PARTY-NOTICES.md\` inside the bundle,
or <https://github.com/HasonHuang/rust-portable>.
`);
}

function writePlatformReadme(directory, platform) {
  const windows = platform.key === 'win32-x64';
  const nextSteps = windows
    ? `1. Run \`configure-env.bat\` in the extracted \`windows\` directory.
2. Open a new terminal.
3. Run \`doctor.bat\` in the extracted \`windows\` directory.`
    : `1. Run \`bash <extracted>/linux/install.sh\`.
2. Open a new terminal, or source \`env.sh\`.
3. Run \`<prefix>/share/rust-portable/doctor.sh\`.`;
  fs.writeFileSync(path.join(directory, 'README.md'), `# ${platformName(platform.key)}

Portable Rust ${version} toolchain for ${platform.label}.

Install the entry package and run the setup command:

\`\`\`bash
npx ${metaName} setup
\`\`\`

The setup command is interactive. It asks for the install location, PATH
configuration and self-check. Press Enter to accept the recommended values.

All data comes from the npm chunk packages. Setup does not use GitHub.

This platform package does not download anything from the network. It joins
the data chunks, verifies the SHA256, and extracts the archive.

After setup:

${nextSteps}

If you run \`npm install\` instead, the postinstall script extracts the bundle
to \`rust-portable\` in the directory where npm was run. Run \`install.sh\` on
Linux after extraction.

The bundle contains third-party toolchains with their own licenses. See
\`shared/licenses/\` and \`shared/THIRD-PARTY-NOTICES.md\` in the installed bundle.
Documentation: <https://github.com/HasonHuang/rust-portable/blob/main/docs/NPM.md>
`);
}

function writeMetaReadme(directory) {
  const platformLines = PLATFORMS.map((platform) => `- ${platform.label}: \`${platformName(platform.key)}\``).join('\n');
  fs.writeFileSync(path.join(directory, 'README.md'), `# ${metaName}

Portable Rust ${version} toolchain.

Supported platforms:

${platformLines}

Install with npx:

\`\`\`bash
npx ${metaName} setup
\`\`\`

The setup command is interactive. It asks for the install location, PATH
configuration and self-check. Press Enter to accept the recommended values.
Run \`npx ${metaName} setup --help\` for all options.

All data comes from the npm chunk packages. Setup does not use GitHub.

Windows:

- The toolchain is extracted to a directory. No system installation.
- Paths with spaces are supported, for example \`D:\\Program Files\\rust-portable\`.
- Setup can run \`configure-env.bat\` and \`doctor.bat\`.

Linux:

- User-level install: default for a normal user.
- System-level install: \`--system\` uses sudo.
- The install prefix must be absolute and must not contain spaces.
- Setup can install missing system tools and run \`doctor.sh\`.

\`npm install\` also works. Its postinstall script extracts the bundle to
\`rust-portable\` in the directory where npm was run. Run \`linux/install.sh\`
on Linux after extraction.

Do not use \`--omit=optional\`, \`--no-optional\` or \`--ignore-scripts\`.

Documentation: <https://github.com/HasonHuang/rust-portable/blob/main/docs/NPM.md>
`);
}

function buildPlatform(platform) {
  const assetName = `rust-portable-v${assetVersion}-${platform.assetSuffix}`;
  const assetPath = path.join(options.distDir, assetName);
  if (!fs.existsSync(assetPath)) {
    fail(`missing release asset: ${assetPath}`);
  }

  const expected = expectedHash(platform, assetName);
  const size = fs.statSync(assetPath).size;
  const chunkCount = Math.ceil(size / CHUNK_SIZE);
  const platformRoot = path.join(options.outputDir, platform.key);
  const parts = [];
  const hash = crypto.createHash('sha256');
  const buffer = Buffer.allocUnsafe(BUFFER_SIZE);
  const input = fs.openSync(assetPath, 'r');

  try {
    for (let index = 0; index < chunkCount; index += 1) {
      const number = index + 1;
      const partFile = `part${pad(number)}`;
      const directory = path.join(platformRoot, `chunk-${pad(number)}`);
      const partPath = path.join(directory, partFile);
      fs.mkdirSync(directory, { recursive: true });

      const output = fs.openSync(partPath, 'w');
      let remaining = Math.min(CHUNK_SIZE, size - index * CHUNK_SIZE);
      const bytes = remaining;
      try {
        while (remaining > 0) {
          const want = Math.min(buffer.length, remaining);
          const read = fs.readSync(input, buffer, 0, want, null);
          if (read <= 0) {
            fail(`unexpected end of ${assetName}`);
          }
          hash.update(buffer.subarray(0, read));
          fs.writeSync(output, buffer, 0, read);
          remaining -= read;
        }
      } finally {
        fs.closeSync(output);
      }

      const name = chunkName(platform.key, number);
      writeJson(path.join(directory, 'package.json'), {
        name,
        version: pkgVersion,
        description: `rust-portable ${pkgVersion} ${platform.label} data chunk ${number}/${chunkCount}`,
        keywords: KEYWORDS,
        homepage: HOMEPAGE,
        bugs: BUGS,
        repository: REPOSITORY,
        author: AUTHOR,
        license: 'MIT',
        os: platform.os,
        cpu: platform.cpu,
        files: [partFile, 'README.md'],
        publishConfig: { access: 'public' }
      });
      writeChunkReadme(directory, name, number, chunkCount, platform.label);
      parts.push({ package: name, file: partFile, bytes });
    }
  } finally {
    fs.closeSync(input);
  }

  const actual = hash.digest('hex');
  if (actual !== expected) {
    fs.rmSync(platformRoot, { recursive: true, force: true });
    fail(`SHA256 mismatch for ${assetName}: expected ${expected}, got ${actual}`);
  }

  const platformDir = path.join(platformRoot, 'platform');
  fs.mkdirSync(platformDir, { recursive: true });

  writeJson(path.join(platformDir, 'package.json'), {
    name: platformName(platform.key),
    version: pkgVersion,
    description: `Portable Rust ${version} toolchain for ${platform.label}`,
    keywords: KEYWORDS,
    homepage: HOMEPAGE,
    bugs: BUGS,
    repository: REPOSITORY,
    author: AUTHOR,
    license: 'MIT',
    os: platform.os,
    cpu: platform.cpu,
    files: ['archive.json', 'extract.js', 'setup.js', 'install.js', 'README.md'],
    scripts: { postinstall: 'node install.js' },
    dependencies: Object.fromEntries(parts.map((part) => [part.package, pkgVersion])),
    engines: { node: '>=18' },
    publishConfig: { access: 'public' }
  });

  writeJson(path.join(platformDir, 'archive.json'), {
    platform: platform.key,
    asset: assetName,
    type: platform.type,
    bundleVersion: version,
    bundleRevision: options.revision,
    size,
    sha256: actual,
    parts
  });

  for (const file of ['extract.js', 'setup.js', 'install.js']) {
    fs.copyFileSync(
      path.join(REPO, 'scripts', 'npm', file),
      path.join(platformDir, file)
    );
  }
  writePlatformReadme(platformDir, platform);

  console.log(
    `[build-npm] ${platform.key}: ${chunkCount} chunk(s), ` +
    `${(size / 1048576).toFixed(1)} MiB, SHA256 ${actual}`
  );
  return { platform, parts, size, sha256: actual };
}

const selected = PLATFORMS.filter((platform) => options.platforms.includes(platform.key));

fs.rmSync(options.outputDir, { recursive: true, force: true });
fs.mkdirSync(options.outputDir, { recursive: true });

const built = selected.map((platform) => buildPlatform(platform));

const metaDir = path.join(options.outputDir, 'meta');
fs.mkdirSync(metaDir, { recursive: true });
writeJson(path.join(metaDir, 'package.json'), {
  name: metaName,
  version: pkgVersion,
  description: `Portable Rust ${version} toolchain`,
  keywords: KEYWORDS,
  homepage: HOMEPAGE,
  bugs: BUGS,
  repository: REPOSITORY,
  author: AUTHOR,
  license: 'MIT',
  bin: { 'rust-portable': 'cli.js' },
  files: ['cli.js', 'README.md'],
  optionalDependencies: Object.fromEntries(
    PLATFORMS.map((platform) => [platformName(platform.key), pkgVersion])
  ),
  engines: { node: '>=18' },
  publishConfig: { access: 'public' }
});
fs.copyFileSync(path.join(REPO, 'scripts', 'npm', 'cli.js'), path.join(metaDir, 'cli.js'));
writeMetaReadme(metaDir);

console.log(`[build-npm] Entry : ${metaName}@${pkgVersion}`);
console.log(`[build-npm] Built : ${built.map((item) => item.platform.key).join(', ')}`);
console.log(`[build-npm] Output: ${options.outputDir}`);

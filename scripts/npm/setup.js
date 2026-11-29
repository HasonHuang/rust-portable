#!/usr/bin/env node
'use strict';

// Interactive and non-interactive setup for one npm platform package.
// All data comes from the npm chunk packages. The setup does not use GitHub.

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const readline = require('node:readline/promises');

const archive = require('./archive.json');
const pkg = require('./package.json');
const {
  extractBundle,
  installedInfo,
  isComplete,
  isEmptyDirectory,
  looksLikeInstall,
  sameRelease
} = require('./extract');

const options = {
  prefix: '',
  system: false,
  user: false,
  configurePath: true,
  installDeps: false,
  force: false,
  runDoctor: true,
  interactive: 'auto',
  help: false
};

const originalArgs = process.argv.slice(2);
let rl = null;

function log(message) {
  console.log(`[rust-portable] ${message}`);
}

function warn(message) {
  console.error(`[rust-portable] WARNING: ${message}`);
}

function fail(message) {
  const error = new Error(message);
  error.rustPortable = true;
  throw error;
}

function usage() {
  const platform = archive.platform === 'win32-x64' ? 'Windows' : 'Linux';
  console.log(`Usage: rust-portable setup [options]

Install the portable Rust toolchain for ${platform}.
All data is included in the npm packages. Setup does not use GitHub.

Options:
  --prefix DIR        Install to DIR. On Windows, DIR is the bundle directory.
  --dir DIR           Alias for --prefix on Windows.
  --system            Linux: install for all users. Requires sudo.
  --user              Linux: install for the current user. Default for non-root.
  --no-path           Do not configure PATH.
  --install-deps      Linux: install missing system tools.
  --force             Replace an existing installation.
  --skip-doctor       Do not run the self-check.
  --interactive       Ask for the options. A terminal is required.
  --non-interactive   Do not ask. Use the options and recommended defaults.
  --yes               Same as --non-interactive.
  -h, --help          Show this help.

When setup has no options and stdin is a terminal, it asks for the options.
Press Enter to accept the recommended value.`);
}

function parseArgs() {
  let index = 0;
  while (index < originalArgs.length) {
    const arg = originalArgs[index];
    switch (arg) {
      case '--prefix':
      case '--dir':
        if (index + 1 >= originalArgs.length) fail(`${arg} needs a directory`);
        options.prefix = originalArgs[index + 1];
        index += 2;
        break;
      case '--system':
        options.system = true;
        index += 1;
        break;
      case '--user':
        options.user = true;
        index += 1;
        break;
      case '--no-path':
        options.configurePath = false;
        index += 1;
        break;
      case '--install-deps':
        options.installDeps = true;
        index += 1;
        break;
      case '--force':
        options.force = true;
        index += 1;
        break;
      case '--skip-doctor':
        options.runDoctor = false;
        index += 1;
        break;
      case '--interactive':
        options.interactive = 'yes';
        index += 1;
        break;
      case '--non-interactive':
      case '--yes':
        options.interactive = 'no';
        index += 1;
        break;
      case '-h':
      case '--help':
        options.help = true;
        index += 1;
        break;
      default:
        if (arg.startsWith('--prefix=')) {
          options.prefix = arg.slice('--prefix='.length);
          index += 1;
        } else if (arg.startsWith('--dir=')) {
          options.prefix = arg.slice('--dir='.length);
          index += 1;
        } else {
          fail(`unknown option: ${arg}`);
        }
    }
  }

  if (options.system && options.user) {
    fail('use --system or --user, not both');
  }
}

function terminalAvailable() {
  return Boolean(process.stdin.isTTY && process.stdout.isTTY);
}

function interactiveEnabled() {
  if (options.interactive === 'no') return false;
  if (options.interactive === 'yes') {
    if (!terminalAvailable()) fail('--interactive needs a terminal');
    return true;
  }
  return originalArgs.length === 0 && terminalAvailable();
}

function openPrompts() {
  rl = readline.createInterface({ input: process.stdin, output: process.stdout });
}

function closePrompts() {
  if (rl) {
    rl.close();
    rl = null;
  }
}

async function ask(prompt, defaultValue) {
  const answer = (await rl.question(`${prompt} [${defaultValue}]: `)).trim();
  return answer || defaultValue;
}

async function askYesNo(prompt, defaultValue) {
  const hint = defaultValue ? 'Y/n' : 'y/N';
  const answer = (await rl.question(`${prompt} [${hint}]: `)).trim().toLowerCase();
  if (!answer) return defaultValue;
  return answer === 'y' || answer === 'yes';
}

function expandHome(value) {
  if (value === '~') return os.homedir();
  if (value.startsWith('~/')) return path.join(os.homedir(), value.slice(2));
  return value;
}

function normalizePath(value) {
  let result = path.resolve(expandHome(value));
  while (result.length > 1 && result.endsWith(path.sep)) {
    result = result.slice(0, -1);
  }
  return result;
}

function invocationDirectory() {
  if (process.env.INIT_CWD) return path.resolve(process.env.INIT_CWD);
  if (process.env.npm_config_local_prefix) return path.resolve(process.env.npm_config_local_prefix);

  const cwd = process.cwd();
  const marker = `${path.sep}node_modules${path.sep}`;
  const index = cwd.indexOf(marker);
  return index === -1 ? cwd : cwd.slice(0, index);
}

function hasCommand(name) {
  const result = spawnSync('sh', ['-c', 'command -v "$1" >/dev/null 2>&1', 'sh', name], {
    stdio: 'ignore'
  });
  return !result.error && result.status === 0;
}

function missingTools() {
  return ['gcc', 'g++', 'make', 'tar', 'xz', 'find'].filter((tool) => !hasCommand(tool));
}

function isRoot() {
  return typeof process.getuid === 'function' && process.getuid() === 0;
}

async function decideExisting(directory) {
  if (!fs.existsSync(directory)) {
    return { install: true, force: options.force };
  }
  if (!fs.statSync(directory).isDirectory()) {
    fail(`The destination exists and is not a directory: ${directory}`);
  }

  const info = installedInfo(directory, archive.platform);
  const complete = isComplete(directory, archive.platform);
  const same = complete && sameRelease(info, archive);

  if (same && !options.force) {
    if (rl) {
      const again = await askYesNo(
        `rust-portable ${archive.bundleVersion} is already installed at ${directory}. Reinstall`,
        false
      );
      if (!again) return { install: false, force: false };
      return { install: true, force: true };
    }
    return { install: false, force: false };
  }

  if (!looksLikeInstall(directory, archive.platform)
    && !isEmptyDirectory(directory)
    && !options.force) {
    if (rl) {
      const proceed = await askYesNo(
        `The destination is not empty and is not a rust-portable install: ${directory}. Replace its contents`,
        false
      );
      if (!proceed) {
        log('Cancelled.');
        process.exit(0);
      }
      return { install: true, force: true };
    }
    fail(
      `The destination is not empty and is not a rust-portable install: ${directory}\n` +
      'Use --force or another --prefix.'
    );
  }

  if (looksLikeInstall(directory, archive.platform) && !same && !options.force) {
    const installed = info.version || 'an unknown version';
    if (rl) {
      const replace = await askYesNo(
        `The destination contains rust-portable ${installed}. Replace it with ${archive.bundleVersion}`,
        false
      );
      if (!replace) {
        log('Cancelled.');
        process.exit(0);
      }
      return { install: true, force: true };
    }
    fail(
      `The destination contains rust-portable ${installed}.\n` +
      'Use --force to replace it.'
    );
  }

  return { install: true, force: options.force };
}

async function confirm(summary) {
  if (!rl) return true;
  console.log('');
  console.log(summary);
  console.log('');
  const proceed = await askYesNo('Proceed', true);
  if (!proceed) {
    log('Cancelled.');
    process.exit(0);
  }
  return true;
}

function summaryWindows(destination, install) {
  const lines = [
    `rust-portable ${archive.bundleVersion}`,
    '  Platform:   win32-x64',
    `  Directory:  ${destination}`,
    `  Configure:  ${options.configurePath ? 'yes' : 'no'}`,
    `  Self-check: ${options.runDoctor ? 'yes' : 'no'}`
  ];
  if (!install) {
    lines.push('  Action:     already installed');
  }
  return lines.join('\n');
}

function summaryLinux(prefix, userLevel, install) {
  const lines = [
    `rust-portable ${archive.bundleVersion}`,
    `  Platform:   ${archive.platform}`,
    `  Prefix:     ${prefix}`,
    `  Type:       ${userLevel ? 'user-level' : 'system-level'}`,
    `  Dependencies: ${options.installDeps ? 'install missing tools' : 'do not install'}`,
    `  Configure:  ${options.configurePath ? 'yes' : 'no'}`,
    `  Self-check: ${options.runDoctor ? 'yes' : 'no'}`
  ];
  if (!install) {
    lines.push('  Action:     already installed, no changes');
  }
  return lines.join('\n');
}

function printWindowsNextSteps(destination) {
  console.log('');
  log('Next steps:');
  log(`  1. Run "${path.join(destination, 'windows', 'configure-env.bat')}"`);
  log('  2. Open a new terminal');
  log(`  3. Run "${path.join(destination, 'windows', 'doctor.bat')}"`);
}

function printLinuxNextSteps(prefix) {
  console.log('');
  log('Next steps:');
  log(`  1. Activate: . "${path.join(prefix, 'share', 'rust-portable', 'env.sh')}"`);
  log(`  2. Check:    "${path.join(prefix, 'share', 'rust-portable', 'doctor.sh')}"`);
}

function runWindowsBatch(destination, name) {
  const file = path.join(destination, 'windows', name);
  if (!fs.existsSync(file)) {
    fail(`Missing file: ${file}`);
  }
  const result = spawnSync(
    process.env.ComSpec || 'cmd.exe',
    ['/d', '/c', file, '--no-pause'],
    { stdio: 'inherit' }
  );
  if (result.error) {
    fail(`Cannot run ${name}: ${result.error.message}`);
  }
  if (result.status !== 0) {
    fail(`${name} failed with exit code ${result.status}`);
  }
}

async function runWindows() {
  if (options.system || options.user) {
    warn('--system and --user are for Linux. They are ignored on Windows.');
  }
  if (options.installDeps) {
    warn('--install-deps is for Linux. It is ignored on Windows.');
  }

  let destination = options.prefix
    ? normalizePath(options.prefix)
    : process.env.RUST_PORTABLE_INSTALL_DIR
      ? normalizePath(process.env.RUST_PORTABLE_INSTALL_DIR)
      : path.join(invocationDirectory(), 'rust-portable');

  if (rl) {
    destination = normalizePath(await ask('Install directory', destination));
    options.configurePath = await askYesNo('Configure Windows user PATH after extraction', true);
    options.runDoctor = await askYesNo('Run the self-check after extraction', true);
  }

  if (/\s/.test(destination)) {
    fail(
      `The install directory contains spaces: ${destination}\n` +
      'Use --dir with a path without spaces, for example D:\\rust-portable.'
    );
  }

  const decision = await decideExisting(destination);
  if (decision.install || options.configurePath || options.runDoctor) {
    await confirm(summaryWindows(destination, decision.install));
  }
  closePrompts();

  if (decision.install) {
    const staging = extractBundle(archive, destination);
    if (fs.existsSync(destination)) {
      fs.rmSync(destination, { recursive: true, force: true });
    }
    fs.renameSync(staging, destination);
    log(`Extracted to ${destination}`);
  } else {
    log(`rust-portable ${archive.bundleVersion} is already installed at ${destination}`);
  }

  if (options.configurePath) {
    log('Configuring the Windows user environment');
    runWindowsBatch(destination, 'configure-env.bat');
  }

  if (options.runDoctor) {
    log('Running the self-check');
    runWindowsBatch(destination, 'doctor.bat');
  }

  printWindowsNextSteps(destination);
}

async function runLinux() {
  const root = isRoot();
  const sudo = hasCommand('sudo');
  let userLevel;

  if (options.system) {
    userLevel = false;
  } else if (options.user) {
    userLevel = true;
  } else {
    userLevel = !root;
  }

  let prefix = options.prefix
    ? normalizePath(options.prefix)
    : userLevel
      ? path.join(os.homedir(), '.local', 'rust-portable')
      : '/opt/rust-portable';

  if (rl) {
    if (!root && !options.system && !options.user) {
      console.log('Install type:');
      console.log(`  1) user-level   (${path.join(os.homedir(), '.local', 'rust-portable')}) [recommended]`);
      console.log('  2) system-level (/opt/rust-portable, needs root)');
      const answer = (await rl.question('Select [1]: ')).trim() || '1';
      if (answer === '2') {
        userLevel = false;
        prefix = '/opt/rust-portable';
      } else if (answer !== '1') {
        fail(`invalid selection: ${answer}`);
      }
    } else {
      console.log(`Install type: ${userLevel ? 'user-level' : 'system-level'}`);
    }

    prefix = normalizePath(await ask('Install prefix', prefix));

    const missing = missingTools();
    if (missing.length > 0 && !options.installDeps) {
      console.log(`Missing system tools: ${missing.join(' ')}`);
      options.installDeps = await askYesNo('Install missing system tools automatically', true);
    }

    options.configurePath = await askYesNo('Configure PATH for future shells', true);
    options.runDoctor = await askYesNo('Run the self-check after installation', true);
  }

  if (!path.isAbsolute(prefix)) {
    fail(`The install prefix must be an absolute path: ${prefix}`);
  }
  if (prefix === '/') {
    fail('Refusing to install to /');
  }
  if (/\s/.test(prefix)) {
    fail(`The install prefix must not contain spaces: ${prefix}`);
  }
  if (!userLevel && !root && !sudo) {
    fail('System-level install needs sudo. Install sudo or use the default user-level install.');
  }

  const decision = await decideExisting(prefix);
  if (decision.install) {
    await confirm(summaryLinux(prefix, userLevel, decision.install));
  }
  closePrompts();

  if (!decision.install) {
    log(`rust-portable ${archive.bundleVersion} is already installed at ${prefix}`);
    printLinuxNextSteps(prefix);
    return;
  }

  const temporaryRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'rust-portable-setup-'));
  try {
    const staging = extractBundle(archive, path.join(temporaryRoot, 'bundle'));
    const installer = path.join(staging, 'linux', 'install.sh');
    // Passing --prefix already disables the interactive prompts in install.sh.
    const args = [installer, '--prefix', prefix];

    if (!options.configurePath) args.push('--no-path');
    if (options.installDeps) args.push('--install-deps');
    if (decision.force) args.push('--force');
    if (!options.runDoctor) args.push('--skip-doctor');

    const useSudo = !userLevel && !root;
    const command = useSudo ? 'sudo' : 'bash';
    const commandArgs = useSudo ? ['bash', ...args] : args;

    const result = spawnSync(command, commandArgs, { stdio: 'inherit' });
    if (result.error) {
      fail(`Cannot run the installer: ${result.error.message}`);
    }
    if (result.status !== 0) {
      fail(`The installer failed with exit code ${result.status}`);
    }
  } finally {
    fs.rmSync(temporaryRoot, { recursive: true, force: true });
  }

  printLinuxNextSteps(prefix);
}

async function main() {
  parseArgs();
  if (options.help) {
    usage();
    return;
  }

  const current = `${process.platform}-${process.arch}`;
  if (current !== archive.platform) {
    fail(`This package is for ${archive.platform}, not ${current}.`);
  }

  if (process.platform === 'linux') {
    const report = process.report && process.report.getReport();
    if (report && report.header && !report.header.glibcVersionRuntime) {
      fail('musl-based Linux is not supported. Use a glibc distribution such as Debian, Ubuntu, RHEL or AlmaLinux.');
    }
  }

  if (process.platform === 'linux' && isRoot() && process.env.SUDO_USER) {
    fail('Do not run npx with sudo. Run npx as your user; setup uses sudo when needed.');
  }

  const interactive = interactiveEnabled();
  if (interactive) openPrompts();

  try {
    if (archive.platform === 'win32-x64') {
      await runWindows();
    } else {
      await runLinux();
    }
  } finally {
    closePrompts();
  }
}

main().catch((error) => {
  closePrompts();
  if (error.rustPortable) {
    console.error(`[rust-portable] ERROR: ${error.message}`);
  } else {
    console.error(error.stack || String(error));
  }
  process.exit(1);
});

# npm 安装与发布

## 1. 范围

npm 包支持以下平台：

- Windows 10/11 x64
- Linux x64
- Linux arm64

所有工具链数据来自 npm 分片包。
安装时不访问 GitHub。

npm 发布默认是单独的操作。
npm 发布默认不属于 Release 流程。
维护者可以使用 Release 工作流的 npm 作业，也可以本地发布，或跳过。

本文示例使用版本 `1.100.0-r3`。
按实际版本替换版本号。

## 2. 包结构

npm 上的工具链分为以下包：

| 包 | 作用 | 内容 |
| --- | --- | --- |
| `@ihason/rust-portable` | 入口包 | `cli.js`、`README.md` |
| `@ihason/rust-portable-win32-x64` | Windows 平台包 | `setup.js`、`install.js`、`archive.json` |
| `@ihason/rust-portable-linux-x64` | Linux x64 平台包 | `setup.js`、`install.js`、`archive.json` |
| `@ihason/rust-portable-linux-arm64` | Linux arm64 平台包 | `setup.js`、`install.js`、`archive.json` |
| `*‑chunk‑NN` | 分片包 | 二进制分片 |

入口包用 `optionalDependencies` 依赖三个平台包。
npm 根据 `os` 和 `cpu` 只安装当前平台包。
平台包用 `dependencies` 依赖当前平台的分片包。

分片包存放压缩包切片。
每个分片不超过 100 MiB。
分片包不能单独使用。

安装流程：

1. npm 安装入口包、当前平台包和分片包。
2. 用户运行 `npx @ihason/rust-portable setup`。
3. 平台包的 `setup.js` 拼接分片。
4. `setup.js` 校验字节数和 SHA256。
5. `setup.js` 解压工具链。
6. Windows：可选配置 PATH 和运行自检。
7. Linux：调用包内的 `linux/install.sh` 安装到前缀。

`npm install` 在允许安装脚本时也会运行平台包的 `postinstall`。
`postinstall` 只解压，不安装到 Linux 前缀。
在 npx 下 `postinstall` 会跳过，由 `setup` 控制安装。

## 3. 要求

### 3.1 通用

- Node.js 18 或更新版本。
- npm 9 或更新版本。
- 足够的磁盘空间。
  - Windows 解压后约 2 GB。
  - Linux 安装后约 1.3 GB。
  - 安装时需要额外临时空间解压组件包。
  - Linux 建议至少 4 GB 可用空间。
  - npm 缓存还保留分片包。

### 3.2 Windows

- Windows 10 1803 或更新版本，或 Windows 11。
- x64 架构。
- `%SystemRoot%\System32\tar.exe` 存在。
- 安装目录可以包含空格，例如 `D:\Program Files\rust-portable`。含空格的路径需要 Windows 8.3 短路径。

### 3.3 Linux

- glibc 2.17 或更新。
- x64 或 arm64 架构。
- `tar` 和 `gzip`。
- 编译 Rust 程序需要 `gcc`、`g++` 和 `make`。
- 安装前缀必须是绝对路径，且不能包含空格。

不支持：

- musl 系统，例如 Alpine。
- i686。
- Windows ARM64。

## 4. 使用 npx 安装（推荐）

### 4.1 交互式安装

运行：

```bash
npx @ihason/rust-portable setup
```

没有参数且终端可交互时，脚本进入交互式安装。
直接回车使用推荐值。

Windows 询问：

1. 安装目录。默认：`<当前目录>\rust-portable`。
2. 是否配置 Windows 用户 PATH。默认：是。
3. 是否运行自检。默认：是。

Linux 询问：

1. 安装类型。普通用户默认用户级。
2. 安装前缀。用户级默认 `~/.local/rust-portable`。
3. 是否安装缺失的系统工具。默认：是。
4. 是否配置 PATH。默认：是。
5. 是否运行自检。默认：是。

安装摘要会显示最终参数。
确认后开始安装。

### 4.2 非交互式安装

使用推荐值，不提问：

```bash
npx --yes @ihason/rust-portable setup --non-interactive
```

`npx --yes` 跳过 npx 自身的安装确认。
`setup --non-interactive` 跳过工具链安装提问。

显式指定参数：

```bash
# Windows
npx @ihason/rust-portable setup --dir D:\rust-portable --non-interactive

# Linux 用户级
npx @ihason/rust-portable setup --prefix /data/rust --non-interactive

# Linux 系统级
npx @ihason/rust-portable setup --system --non-interactive
```

### 4.3 安装参数

| 参数 | 说明 |
| --- | --- |
| `--prefix DIR` | 指定安装目录或 Linux 前缀 |
| `--dir DIR` | Windows 的 `--prefix` 别名 |
| `--system` | Linux 系统级安装，使用 sudo |
| `--user` | Linux 用户级安装 |
| `--no-path` | 不配置 PATH |
| `--install-deps` | Linux：安装缺失的系统工具 |
| `--force` | 替换已有安装 |
| `--skip-doctor` | 不运行自检 |
| `--interactive` | 强制交互式安装，需要终端 |
| `--non-interactive` | 不提问，使用参数和推荐值 |
| `--yes` | 同 `--non-interactive` |
| `--help` | 显示帮助 |

不要用 `sudo npx`。
Linux 系统级安装使用 `--system`，setup 只对安装脚本使用 sudo。

### 4.4 Windows 安装结果

Windows 没有系统级安装。
工具链解压到指定目录。
Windows 安装脚本使用纯批处理，不需要 PowerShell。
用户 PATH 总长度不能超过 7000 字符。

setup 可以自动运行：

```text
<安装目录>\windows\configure-env.bat
<安装目录>\windows\doctor.bat
```

配置 PATH 后，打开新终端。
检查：

```powershell
rustc --version
cargo --version
gcc --version
```

不修改用户环境变量时：

```powershell
. "<安装目录>\windows\env.ps1"
```

卸载：

```powershell
& "<安装目录>\windows\remove-env.bat"
Remove-Item -Recurse -Force "<安装目录>"
```

### 4.5 Linux 安装结果

用户级安装默认前缀：

```text
~/.local/rust-portable
```

系统级安装默认前缀：

```text
/opt/rust-portable
```

安装后激活：

```bash
. /opt/rust-portable/share/rust-portable/env.sh
```

用户级安装替换为：

```bash
. "$HOME/.local/rust-portable/share/rust-portable/env.sh"
```

运行自检：

```bash
/opt/rust-portable/share/rust-portable/doctor.sh
```

卸载：

```bash
sudo /opt/rust-portable/share/rust-portable/uninstall.sh --yes
```

## 5. 使用 npm install

`npm install` 的 `postinstall` 只解压工具链，不执行 Linux 前缀安装。
如果 npm 阻止安装脚本，见 8.9 节。

安装目录：

```text
<执行 npm install 的目录>/rust-portable
```

示例：

```bash
npm install @ihason/rust-portable
```

Windows 安装后运行：

```powershell
& ".\rust-portable\windows\configure-env.bat"
```

Linux 安装后运行：

```bash
bash rust-portable/linux/install.sh
```

指定安装目录：

```bash
# Windows
$env:RUST_PORTABLE_INSTALL_DIR = 'C:\rust-portable'

# Linux
export RUST_PORTABLE_INSTALL_DIR="$HOME/rust-portable"
```

`RUST_PORTABLE_INSTALL_DIR` 是完整目录。
Windows 路径可以包含空格。

强制替换已有目录：

```bash
RUST_PORTABLE_FORCE=1 npm install @ihason/rust-portable
```

Windows PowerShell：

```powershell
$env:RUST_PORTABLE_FORCE = '1'
npm install @ihason/rust-portable
```

不要使用：

- `--omit=optional`
- `--no-optional`
- `--ignore-scripts`

平台包是 optional dependency。
缺少平台包或分片包时，安装不能完成。

## 6. 升级

再次运行 setup：

```bash
npx @ihason/rust-portable setup
```

同一版本和修订号已安装时，setup 提示已安装并跳过。
不同修订号或版本时，setup 询问是否替换。
也可以显式使用 `--force`。

## 7. 卸载

Windows：

1. 运行 `<安装目录>\windows\remove-env.bat`。
2. 删除安装目录。
3. 运行 `npm cache clean --force` 清理分片缓存。

Linux：

```bash
sudo /opt/rust-portable/share/rust-portable/uninstall.sh --yes
npm cache clean --force
```

用户级安装去掉 `sudo`，并替换前缀。

## 8. 故障排查

### 8.1 npx 找不到命令

使用完整命令：

```bash
npx --yes @ihason/rust-portable setup
```

确认 npm 版本为 9 或更新版本。

### 8.2 平台包没有安装

不要使用 `--omit=optional`、`--no-optional` 或 `--ignore-scripts`。

手工检查：

```bash
npm view @ihason/rust-portable optionalDependencies
```

平台包在 registry 中存在，但仍然提示未安装时，清除 npx 缓存。见 8.10。

### 8.3 平台包已安装但没有 setup.js

手工运行：

```bash
node node_modules/@ihason/rust-portable-linux-x64/setup.js
```

Windows：

```powershell
node node_modules\@ihason\rust-portable-win32-x64\setup.js
```

### 8.4 安装目录包含空格

Windows 支持包含空格的安装目录，例如：

```powershell
npx @ihason/rust-portable setup --dir "D:\Program Files\rust-portable"
```

安装脚本使用 8.3 短路径，例如 `D:\PROGRA~1\rust-portable`。
短路径不含空格，因此 `cargo build` 可以正常调用链接器。
如果卷禁用了 8.3 短路径，`configure-env.bat` 报错。此时请改用不含空格的安装目录。

Linux 安装前缀不能包含空格。

### 8.5 使用了 sudo npx

不要运行：

```bash
sudo npx @ihason/rust-portable setup
```

使用 `--system`：

```bash
npx @ihason/rust-portable setup --system
```

### 8.6 Linux 缺少系统工具

交互式安装会询问是否安装。
非交互式安装使用：

```bash
npx @ihason/rust-portable setup --install-deps --non-interactive
```

RHEL 系手工安装：

```bash
sudo dnf install -y gcc gcc-c++ make tar xz findutils
```

Debian 和 Ubuntu：

```bash
sudo apt-get update
sudo apt-get install -y gcc g++ make tar xz-utils findutils
```

### 8.7 musl 系统

npm 包不支持 musl。
Alpine 请使用 glibc 兼容环境，或使用 Release 中的 tar.gz 包。

### 8.8 npm 缓存占用空间

分片包保留在 npm 缓存中。
清理：

```bash
npm cache clean --force
```

### 8.9 postinstall 没有运行

npm 11 可能需要批准安装脚本。
pnpm 也可能阻止 `postinstall`。

使用 npx setup：

```bash
npx --yes @ihason/rust-portable setup
```

或手工运行平台包的 `setup.js`，见 8.3。

### 8.10 npx 缓存缺少平台包

错误：

```text
[rust-portable] ERROR: the platform package @ihason/rust-portable-linux-arm64 is not installed.
```

原因：

- 第一次运行 npx 时，npm registry 还没有完成复制。
- 平台包安装失败。
- npx 缓存了不完整的结果。

处理：

Linux 和 macOS：

```bash
rm -rf ~/.npm/_npx
npx @ihason/rust-portable setup
```

Windows PowerShell：

```powershell
Remove-Item -Recurse -Force "$env:LOCALAPPDATA\npm-cache\_npx"
npx @ihason/rust-portable setup
```

清理后，npm 会重新安装平台包。

### 8.11 Windows 用户 PATH 过长

Windows 安装脚本使用纯批处理写入用户 PATH。
用户 PATH 总长度不能超过 7000 字符。
错误：

```text
[rust-portable] ERROR: the user PATH is too long for this installer (limit: 7000 characters).
```

删除不用的 PATH 条目后，重新运行 `<安装目录>\windows\configure-env.bat`。

## 9. 离线说明

npm 包不访问 GitHub。
npm 仍需要访问 registry。
离线环境可以使用：

- 内网 npm registry。
- 预热的 npm 缓存。
- 私有 registry 镜像。

Linux 系统依赖仍需要发行版软件仓库。
Windows 不需要额外系统依赖。

## 10. 维护者

构建和发布步骤见 `docs/NPM-PUBLISHING.md`。

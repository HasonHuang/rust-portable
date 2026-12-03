# 便携式 Rust 开发环境

Windows 使用便携包。
Linux 使用离线安装包。
平台无关文件放在 `shared/`。

版本由 Git 标签决定。
正常发布使用 `v<MAJOR.MINOR.PATCH>`，例如 `v1.100.1`。
修订发布使用 `v<MAJOR.MINOR.PATCH>-r<N>`，例如 `v1.100.1-r1`。
包内 Rust 版本等于标签中的 `MAJOR.MINOR.PATCH`。

同一 Rust 版本的修订包使用标签 `v<version>-r<N>`，例如 `v1.100.1-r1`。
修订包的文件名包含 `-r<N>`，例如 `-r2`。
只修改打包内容、不升级 Rust 时，使用修订号。

## 安装

支持两种安装方式：

- **npx 安装**：推荐。自动下载、解压并配置环境。
- **手动安装**：从 GitHub Release 下载压缩包并手动安装。

### 方式一：npx 安装（推荐）

适用于 Windows x64、Linux x64 和 Linux arm64。

```bash
npx @ihason/rust-portable setup
```

没有参数且终端可交互时，脚本进入交互式安装。
直接回车使用推荐值。

交互式安装询问：

1. 安装类型。
   Windows 没有系统级安装。
   Linux 可选择用户级或系统级。普通用户默认用户级。
2. 安装目录或前缀。
3. 是否安装缺失的系统工具（Linux）。
4. 是否配置 PATH。
5. 是否运行自检。

Linux 系统级安装：

```bash
npx @ihason/rust-portable setup --system
```

不要用 `sudo npx`。
setup 只在需要时对安装脚本使用 sudo。

Windows 指定目录（路径可以包含空格）：

```powershell
npx @ihason/rust-portable setup --dir "D:\Program Files\rust-portable"
```

Linux 指定前缀：

```bash
npx @ihason/rust-portable setup --prefix /data/rust
```

非交互式安装：

```bash
npx --yes @ihason/rust-portable setup --non-interactive
```

所有数据来自 npm 分片包。
安装时不访问 GitHub。
入口包根据平台安装对应的平台包和分片包。

不要使用 `--omit=optional`、`--no-optional` 或 `--ignore-scripts`。
平台包是 optional dependency。

npm 会在缓存中保留分片包。
需要清理时运行 `npm cache clean --force`。

也可以使用 `npm install`：

```bash
npm install @ihason/rust-portable
```

`npm install` 只把工具链解压到当前目录的 `rust-portable`，不配置环境变量。
Windows 安装后运行 `windows\configure-env.bat`。
Linux 安装后运行 `bash rust-portable/linux/install.sh`。

Windows 安装目录可以包含空格，例如 `D:\Program Files\rust-portable`。
Linux 安装前缀必须是绝对路径，不能包含空格。

完整安装、升级、卸载和故障排查见 `docs/NPM.md`。

### 方式二：手动安装

从 GitHub Release 下载压缩包。普通用户不需要克隆仓库。

1. 打开 <https://github.com/HasonHuang/rust-portable/releases/latest>。
2. 下载对应平台的资产和同一 Release 的 `SHA256SUMS`。

| 平台 | 资产 |
| --- | --- |
| Windows 10/11 x64 | `rust-portable-v<version>[-r<N>]-windows-x64.zip` |
| Linux x64（RHEL 系、Debian、Ubuntu） | `rust-portable-v<version>[-r<N>]-linux-x64.tar.gz` |
| Linux arm64（RHEL 系、Debian、Ubuntu） | `rust-portable-v<version>[-r<N>]-linux-arm64.tar.gz` |

修订包示例：`rust-portable-v1.100.0-r2-windows-x64.zip`。

3. 校验压缩包。命令见下面的“校验下载的压缩包”。
4. 解压压缩包。解压后有一个 `rust-portable/` 目录。
5. 按平台安装。

#### Windows 手动安装

1. 打开 `rust-portable` 目录。
2. 运行 `windows\configure-env.bat`。
3. 重新打开终端。
4. 运行 `windows\doctor.bat`。

Windows 安装目录可以包含空格，例如 `D:\Program Files\rust-portable`。

#### Linux 手动安装

1. 打开 `rust-portable` 目录。
2. 安装系统依赖。RHEL 系使用 `sudo dnf install -y gcc gcc-c++ make tar xz findutils`。
   Debian 和 Ubuntu 使用 `sudo apt-get update && sudo apt-get install -y gcc g++ make tar xz-utils findutils`。
3. 系统级安装：`sudo linux/install.sh`。默认前缀为 `/opt/rust-portable`。
   无参数时脚本交互式询问参数。
4. 用户级安装：`linux/install.sh`。默认前缀为 `~/.local/rust-portable`。
   非交互式安装使用 `--non-interactive`。
5. 打开新终端，或运行 `. /opt/rust-portable/share/rust-portable/env.sh`。
6. 运行 `/opt/rust-portable/share/rust-portable/doctor.sh`。

下载与 `uname -m` 对应的资产。
`x86_64` 使用 `linux-x64` 资产。
`aarch64` 使用 `linux-arm64` 资产。
安装脚本会拒绝架构不匹配的安装包。

用户级安装时，把第 5、6 步的 `/opt/rust-portable` 换成 `$HOME/.local/rust-portable`。
Linux 安装前缀必须是绝对路径，不能包含空格。

#### 校验下载的压缩包

Windows：

```bat
certutil -hashfile rust-portable-v1.100.0-windows-x64.zip SHA256
```

Linux：

```bash
sha256sum -c SHA256SUMS --ignore-missing
```

示例使用版本 `1.100.0`。按发布标签中的版本替换。

Windows 解压路径可以包含空格。
Linux 安装前缀不能包含空格。
`BUILD-INFO.txt` 记录版本、构建时间、Rust 版本和平台信息。

## 平台与目录

| 平台 | 目录 | 状态 | 内容 |
| --- | --- | --- | --- |
| Windows 10/11 x64 | `windows/` | 可用 | Rust（版本见发布标签）、MinGW-w64 GCC 16.2.0、启动脚本 |
| Linux x64 / arm64（RHEL 系、Debian、Ubuntu） | `linux/` | 可用 | Rust 官方组件离线安装包、安装脚本 |
| 平台无关 | `shared/` | 可用 | 示例、C 测试源码、许可证、版本记录 |

Linux 包不包含 GCC、g++ 或 make。
Linux 系统从发行版仓库安装这些依赖。

```text
rust-portable/
├─ README.md
├─ windows/
│  ├─ cargo/
│  ├─ rustup/
│  ├─ toolchain/mingw64/
│  └─ configure-env.bat 等启动脚本
├─ linux/
│  ├─ install.sh
│  ├─ uninstall.sh
│  ├─ add-component.sh
│  ├─ env.sh
│  ├─ doctor.sh
│  ├─ README.md
│  └─ packages/          # 仅 Release 包包含
└─ shared/
   ├─ examples/hello/
   ├─ tests/smoke.c
   ├─ licenses/
   ├─ VERSIONS.md
   └─ THIRD-PARTY-NOTICES.md
```

平台目录相互独立。
Windows 工具链是 PE 二进制文件。
Linux 工具链是 ELF 二进制文件。
两个平台的工具链不能互换运行。
`shared/` 只放平台无关的文件。

## Windows 平台

Windows 使用便携包。
目标电脑不需要安装 Rust、Visual Studio 或 MinGW。

### 前置条件

- Windows 10 或 Windows 11，x64。
- 路径可以包含空格，例如 `D:\Program Files\rust-portable`。
- 含空格的路径需要 Windows 8.3 短路径。
- 普通用户权限即可。`configure-env.bat` 不需要管理员权限。

> WinLibs MinGW GCC 不能在含空格的路径下调用链接器。
> 脚本自动使用 8.3 短路径，例如 `D:\Program Files\rust-portable` 变为 `D:\PROGRA~1\rust-portable`。
> 如果卷禁用了 8.3 短路径，脚本报错。此时请把包移动到不含空格的路径。

### 安装

1. 复制整个 `rust-portable` 目录到目标位置。
2. 打开 `windows` 目录。
3. 双击 `configure-env.bat`。
4. 关闭所有终端、VS Code 和 JetBrains IDE。
5. 重新打开终端。
6. 检查版本：

   ```bat
   rustc --version
   cargo --version
   gcc --version
   ```

7. 运行自检：

   ```bat
   cd /d D:\rust-portable
   windows\doctor.bat
   ```

`configure-env.bat` 只写当前用户的 `HKCU\Environment`。
它不写系统环境变量，也不需要管理员权限。
`configure-env.bat` 和 `remove-env.bat` 使用纯批处理，不需要 PowerShell。

用户 PATH 总长度不能超过 7000 字符。
超过时脚本报错，并且不修改环境变量。

安装或卸载完成后，脚本会打印已写入的用户环境变量。
写入失败时，脚本会打印可以手动设置的值。

移动目录后，在新位置重新运行 `configure-env.bat`。

安装路径含空格时，写入的环境变量和 PATH 使用 8.3 短路径。
短路径不含空格，因此 `cargo build` 可以正常调用链接器。
脚本会打印短路径别名。

### 临时使用

- 双击 `windows\open-shell.bat`。
- 在 cmd 中运行 `call "D:\rust-portable\windows\env.bat"`。
- 在 PowerShell 中运行 `. "D:\rust-portable\windows\env.ps1"`。

注意：

- 不要直接双击 `env.bat`。进程退出后，环境变量消失。
- PowerShell 命令前面的点不能省略。

### 验证

```bat
cd /d D:\rust-portable
windows\doctor.bat
cargo run --manifest-path shared\examples\hello\Cargo.toml
```

预期输出：

```text
Hello from the portable Rust environment!
Toolchain: windows / x86_64
```

`where rustc` 必须指向 `windows\cargo\bin\rustc.exe`。
安装路径含空格时，`where rustc` 显示短路径，例如 `D:\PROGRA~1\rust-portable\windows\cargo\bin\rustc.exe`。

### 更新与扩展

```bat
call "D:\rust-portable\windows\env.bat"
rustup update
```

`rustup update` 更新当前默认工具链。

需要离线标准库文档或 LLVM 工具时运行：

```bat
rustup component add rust-docs
rustup component add llvm-tools
```

安装 Cargo 子命令：

```bat
cargo install cargo-watch
```

Cargo 子命令安装到本包目录。

## Linux 平台

Linux 使用离线安装包。
Linux 包不使用 rustup。
Linux 包把 Rust 组件安装到独立前缀。
组件安装和自检不需要网络。

### 适用平台

- Linux x64（`x86_64`）和 Linux arm64（`aarch64`）。
- RHEL 系发行版：RHEL、CentOS、Rocky、AlmaLinux、Oracle Linux、openEuler、麒麟。
- Debian 系发行版：Debian、Ubuntu。
- glibc 2.17 或更新。
- kernel 3.2 或更新。
- 验证环境：
  - Oracle Linux 8.10 x86_64（离线安装和组件运行）。
  - Debian 12 arm64（CI 离线容器测试）。

### 前置条件

安装 Rust 不需要 C 编译器。
编译 Rust 程序需要 gcc、g++ 和 make。

RHEL 系：

```bash
sudo dnf install -y gcc gcc-c++ make tar xz findutils
```

旧系统可以使用 `yum`。

Debian 和 Ubuntu：

```bash
sudo apt-get update
sudo apt-get install -y gcc g++ make tar xz-utils findutils
```

`linux/install.sh --install-deps` 可以自动安装这些依赖。
普通用户需要 `sudo` 权限。
Linux 安装前缀不能包含空格。

### 安装

解压与 `uname -m` 对应的资产：

```bash
# x86_64
tar -xzf rust-portable-v1.100.0-linux-x64.tar.gz

# aarch64
tar -xzf rust-portable-v1.100.0-linux-arm64.tar.gz

cd rust-portable
```

系统级和用户级安装使用同一个脚本。
脚本根据运行用户选择默认值：

- root 或 `sudo`：系统级安装。推荐前缀 `/opt/rust-portable`。
- 普通用户：用户级安装。推荐前缀 `~/.local/rust-portable`。

没有参数运行，且终端可交互时，脚本进入交互式安装：

```bash
linux/install.sh
```

`sudo linux/install.sh` 也进入交互式安装。
没有终端时，脚本使用默认值。

交互式安装询问以下内容。直接回车使用推荐值：

1. 安装类型。普通用户可以选择用户级或系统级。
   非 root 用户选择系统级时，脚本提示用 `sudo` 重新运行。
2. 安装前缀。
3. 是否安装缺失的系统工具。
4. 是否配置 PATH。
5. 是否运行自检。

非交互式系统级安装：

```bash
sudo linux/install.sh --non-interactive
```

非交互式用户级安装：

```bash
linux/install.sh --non-interactive
```

显式指定参数时，脚本不提问：

```bash
sudo linux/install.sh --prefix /opt/rust-portable --no-path --skip-doctor
```

安装参数：

| 参数 | 说明 |
| --- | --- |
| `--prefix DIR` | 指定安装目录 |
| `--no-path` | 不修改 shell 配置 |
| `--install-deps` | 用 dnf、yum 或 apt-get 安装 gcc、g++、make、tar、xz、findutils |
| `--force` | 允许非空前缀或不同版本 |
| `--skip-doctor` | 安装后不运行自检 |
| `--interactive` | 强制交互式安装，需要终端 |
| `--non-interactive` | 不提问，使用参数和默认值 |

### 激活环境

系统级安装写入 `/etc/profile.d/rust-portable.sh`。
用户级安装写入 `~/.bashrc` 和 `~/.bash_profile`。
zsh 写入 `~/.zshrc`。

打开新终端即可生效。
当前终端可以手动激活：

```bash
. /opt/rust-portable/share/rust-portable/env.sh
```

用户级安装：

```bash
. "$HOME/.local/rust-portable/share/rust-portable/env.sh"
```

`env.sh` 可以重复执行。它不会重复添加 PATH。

### 自检与示例

```bash
/opt/rust-portable/share/rust-portable/doctor.sh
cargo run --target-dir "$HOME/.cache/rust-portable/hello-target" \
  --manifest-path /opt/rust-portable/share/rust-portable/shared/examples/hello/Cargo.toml
```

`--target-dir` 把编译产物写到用户可写目录。
系统级安装的前缀属于 root，普通用户不能在前缀内写 `target/`。
用户级安装也可以使用同一条命令。
用户级安装时，把 `/opt/rust-portable` 换成 `$HOME/.local/rust-portable`。

预期输出（x64）：

```text
Hello from the portable Rust environment!
Toolchain: linux / x86_64
```

arm64 的第二行是 `Toolchain: linux / aarch64`。

`doctor.sh` 检查 rustc、cargo、rustfmt、clippy、rust-analyzer、gcc、g++ 和 make。
它还会离线编译并运行临时 Rust 项目和 C 测试程序。

### 组件

安装包包含：

- rustc
- cargo
- rust-std
- rustfmt
- clippy
- rust-analyzer
- rust-src

安装包不包含 `rust-docs`、`llvm-tools`、`rust-analysis` 和 `rustc-dev`。
补装组件时运行：

```bash
sudo /opt/rust-portable/share/rust-portable/add-component.sh \
  --sha256 <官方SHA256> \
  rust-docs-1.100.0-x86_64-unknown-linux-gnu.tar.xz
```

arm64 使用 `aarch64-unknown-linux-gnu` 的组件包。
文件名中的版本按发布标签中的版本替换。
补装组件不改变 Rust 版本。

### 升级与卸载

安装新的 Rust 版本：

```bash
sudo linux/install.sh --prefix /opt/rust-portable --force
```

同一 Rust 版本新增组件时，重跑新的安装包：

```bash
sudo linux/install.sh --prefix /opt/rust-portable
```

卸载：

```bash
sudo /opt/rust-portable/share/rust-portable/uninstall.sh --yes
```

卸载脚本删除安装前缀和 shell 配置块。
它保留 `~/.cargo`。

### 离线说明

工具链安装和自检不需要网络。
第三方 crate 仍需要来源。

可选方案：

- 内网 Cargo 镜像。
- `cargo vendor` 目录。
- 预下载的 crate 缓存。

完全离线构建时设置：

```bash
export CARGO_NET_OFFLINE=true
```

## 常见问题

**`rustc` 不是内部或外部命令（Windows）**

运行 `windows\configure-env.bat`。
关闭并重开终端。
再运行 `windows\doctor.bat`。

**提示找不到 `link.exe` 或 `msvc`（Windows）**

本包使用 `x86_64-pc-windows-gnu` 目标。
检查 `RUSTUP_TOOLCHAIN`、`RUSTFLAGS` 和项目配置。
不要强制使用 MSVC。
运行 `rustup show` 查看当前工具链。

**路径含空格**

Windows 支持含空格的包路径，例如 `D:\Program Files\rust-portable`。
脚本使用 8.3 短路径，例如 `D:\PROGRA~1\rust-portable`。
如果卷禁用了 8.3 短路径，`configure-env.bat` 会报错。
此时请把包移动到不含空格的路径，再运行 `windows\configure-env.bat`。
Linux 安装前缀不支持空格，请使用不含空格的前缀。

**Windows 提示用户 PATH 过长**

Windows 安装和卸载脚本使用纯批处理。
用户 PATH 总长度不能超过 7000 字符。
删除不用的 PATH 条目后，重新运行 `windows\configure-env.bat`。

**Cargo 下载很慢**

工具链可以离线使用。
第三方 crate 需要联网下载。
Windows 缓存位于 `windows\cargo\registry`。
Linux 缓存位于 `~/.cargo/registry`。

**VS Code 或 CLion 找不到 `rust-analyzer`（Windows）**

运行 `windows\configure-env.bat`。
完全退出并重启 IDE。
也可以手动指定 `windows\cargo\bin\rust-analyzer.exe`。

**能否完全离线使用？**

纯标准库项目可以离线编译。
含第三方依赖的项目需要预下载 crate，或使用 vendor 目录。

**支持 32 位、ARM64 或 Windows 7 吗？**

Windows 版不支持这些平台。
Windows 版只支持 Windows 10/11 x64。

**Linux 提示架构不匹配？**

错误示例：

```text
[rust-portable] ERROR: this package is for x86_64-unknown-linux-gnu, but this machine is aarch64-unknown-linux-gnu. Download the linux-arm64 package.
```

下载与 `uname -m` 对应的资产。
`aarch64` 使用 `linux-arm64` 资产。
`x86_64` 使用 `linux-x64` 资产。

**支持 Linux 吗？**

支持 Linux x64 和 Linux arm64。
支持 RHEL 系发行版、Debian 和 Ubuntu，glibc 2.17 或更新。
验证环境为 Oracle Linux 8.10 x86_64 和 Debian 12 arm64。
不支持 i686 或 musl。

**Linux 包包含 GCC 吗？**

不包含。
用系统包管理器安装：

```bash
sudo dnf install -y gcc gcc-c++ make
```

**Linux 包包含文档吗？**

不包含。
需要时用 `add-component.sh` 补装 `rust-docs`。

**Linux 包使用 rustup 吗？**

不使用。
Linux 包安装 Rust 官方独立组件。
升级时安装新的发布包。

**支持 macOS 吗？**

当前不支持。包内没有 macOS 目录。

**包有多大？**

Windows 包解压后约 2.1 GB。
Linux 安装后约 1.3 GB。
Linux 离线安装包约 143 MB。

## 版本与许可

- 版本、下载地址、SHA256：`shared/VERSIONS.md`
- 第三方许可说明：`shared/THIRD-PARTY-NOTICES.md`
- 许可证文本：`shared/licenses/`

Rust、Cargo 和 rustup 使用 MIT OR Apache-2.0。
MinGW-w64、GCC 和 WinLibs 使用各自的许可证。
Linux 包只分发 Rust 官方组件。
Linux 包不包含 GCC。GCC 由目标系统的软件仓库提供。

## 发布（维护者）

发布流程见 `docs/RELEASING.md`。

npm 发布是可选的人工操作，不属于 Release 流程。
npm 包的构建和发布见 `docs/NPM.md`。

规则：

- Git 标签是唯一版本来源。
- 标签格式为 `v<MAJOR.MINOR.PATCH>` 或 `v<MAJOR.MINOR.PATCH>-r<N>`。
- Rust 版本等于标签中的 `MAJOR.MINOR.PATCH`。
- 修订发布不改变 Rust 版本。
- 工作流由推送的标签触发。
- 构建脚本检查 `rustc --version` 是否等于标签中的 Rust 版本。

工作流输入（手动运行）：

- `tag`：发布标签，例如 `v1.100.1`。
- `draft`：创建草稿 Release。
- `dry_run`：只构建并上传 artifact，不创建 Release。
- `npm_only`：只发布已有 Release 的 npm 包。

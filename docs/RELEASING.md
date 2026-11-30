# 发布说明（维护者）

本文说明如何构建和发布 `rust-portable`。

## 1. 版本号

版本号保存在仓库根目录的 `versions.env` 文件。

该文件只有两个值：

```dotenv
RUST_VERSION=1.100.0
RELEASE_VERSION=1.100.0
```

规则：

- `RUST_VERSION` 是 Rust 工具链版本。格式为 `MAJOR.MINOR.PATCH`。
- `RELEASE_VERSION` 是发布版本。格式为 `MAJOR.MINOR.PATCH` 或 `MAJOR.MINOR.PATCH-rN`。
- `RELEASE_VERSION` 必须以 `RUST_VERSION` 开头。
- 只有 Rust 升级时，修改 `RUST_VERSION`。
- 每次发布，修改 `RELEASE_VERSION`。
- 修订发布不修改 `RUST_VERSION`。
- 文件中不要写 `v` 前缀。工作流自动给标签加 `v`。

派生值：

| 值 | 来源 | 示例 |
| --- | --- | --- |
| 标签 | `v` + `RELEASE_VERSION` | `v1.100.0-r2` |
| 资产版本 | `RELEASE_VERSION` | `1.100.0-r2` |
| npm 版本 | `RELEASE_VERSION` | `1.100.0-r2` |

校验命令：

```bash
node scripts/version.mjs check
```

### 1.1 打包修订号

同一 Rust 版本需要重新打包时，不修改 `RUST_VERSION`。
只修改 `RELEASE_VERSION`：

```dotenv
RUST_VERSION=1.100.0
RELEASE_VERSION=1.100.0-r2
```

修订包的文件名包含修订号：

```text
rust-portable-v1.100.0-r2-windows-x64.zip
rust-portable-v1.100.0-r2-linux-x64.tar.gz
rust-portable-v1.100.0-r2-linux-arm64.tar.gz
```

包内 `VERSION` 和 `BUILD-INFO.txt` 的 `Rust version` 仍是 `1.100.0`。
包内 `RELEASE_VERSION` 是 `1.100.0-r2`。
`BUILD-INFO.txt` 同时记录 `Rust version`、`Release version` 和 `Bundle revision`。

发布前同时更新：

- `versions.env`
- `CHANGELOG.md`
- `shared/VERSIONS.md`（工具链版本变化时）

Git 标签使用 `v` 前缀，例如 `v1.100.0`。
标签通常由工作流创建。手动打标签只在需要时使用。

## 2. 本机构建发布包

### 2.1 Windows x64

前置条件：

- 当前工作目录已包含完整的 `windows/` 工具链。
- 已安装 7-Zip（脚本使用最高压缩级别 `-mx=9`），或系统自带 `tar.exe` 作为回退。
- PowerShell 5.1 或更高版本。

PowerShell 只用于构建 Windows 包。
发布包中的 `configure-env.bat` 和 `remove-env.bat` 使用纯批处理。
用户不需要 PowerShell。

运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-windows.ps1
```

输出：

```text
dist\rust-portable-v1.100.0-windows-x64.zip
dist\SHA256SUMS
```

打包修订版：

先修改 `versions.env`：

```dotenv
RUST_VERSION=1.100.0
RELEASE_VERSION=1.100.0-r2
```

然后运行同一个命令：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-windows.ps1
```

输出文件名：

```text
dist\rust-portable-v1.100.0-r2-windows-x64.zip
```

脚本会：

1. 从 `versions.env` 读取两个版本。
2. 把 `windows/`、`shared/`、README、LICENSE 复制到临时目录。
3. 写入 `VERSION`、`RUST_VERSION`、`RELEASE_VERSION` 和 `BUILD-INFO.txt`。
4. 校验打包的 `rustc --version` 等于 `RUST_VERSION`。
5. 运行 `windows\doctor.bat --no-pause`。
6. 生成 ZIP 和 SHA256。

不要传入版本参数。脚本只读取 `versions.env`。

保留临时目录以便检查：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-windows.ps1 -KeepStaging
```

跳过自检（只用于调试脚本）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-windows.ps1 -SkipDoctor
```

正式发布不要使用 `-SkipDoctor`。

#### 从零准备 Windows 工具链

如果工作目录中没有 `windows/cargo`、`windows/rustup` 或 `windows/toolchain`，先运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\prepare-windows.ps1
```

脚本会下载固定版本的 `rustup-init.exe` 和 WinLibs MinGW-w64。
两者都用 `shared/VERSIONS.md` 中的 SHA256 校验。
然后安装 `versions.env` 的 `RUST_VERSION` 指定的 Rust 版本和常用组件。

GitHub Actions 使用同一个脚本准备工具链。

### 2.2 Linux（x64 / arm64）

前置条件：

- 完整自检需要 Linux，且主机架构与目标架构一致。
- 交叉构建其他架构时使用 `--skip-doctor`；构建脚本也会自动跳过无法运行的自检。
- gcc、g++、make。
- Python 3.11 或更新（`tomllib`）。
- curl、tar、xz。

下载并校验 Rust 官方组件（x64）：

```bash
bash scripts/prepare-linux.sh --arch x64
```

下载 arm64 组件：

```bash
bash scripts/prepare-linux.sh --arch arm64
```

`--arch` 省略时使用本机架构。
组件保存在 `build/linux-packages/<RUST_VERSION>/<arch>/`。
脚本从 `versions.env` 读取 `RUST_VERSION`。不要传入版本参数。

脚本执行以下动作：

1. 下载 `channel-rust-1.100.0.toml` 和 `.sha256`。
2. 校验清单 SHA256。
3. 从清单读取 7 个组件的 `xz_url` 和 `xz_hash`。
4. 下载组件到 `build/linux-packages/1.100.0/<arch>/`。
5. 校验每个组件，生成 `SHA256SUMS`。

使用内网 Rust 镜像：

```bash
bash scripts/prepare-linux.sh \
  --arch x64 \
  --dist-server https://mirror.example.com/rustup
```

然后构建安装包：

```bash
bash scripts/build-linux.sh --arch x64
```

输出：

```text
dist/rust-portable-v1.100.0-linux-x64.tar.gz
dist/SHA256SUMS.linux-x64
```

arm64：

```bash
bash scripts/build-linux.sh --arch arm64
```

输出：

```text
dist/rust-portable-v1.100.0-linux-arm64.tar.gz
dist/SHA256SUMS.linux-arm64
```

打包修订版：

先修改 `versions.env`：

```dotenv
RUST_VERSION=1.100.0
RELEASE_VERSION=1.100.0-r2
```

然后运行同一个命令：

```bash
bash scripts/build-linux.sh --arch x64
```

输出文件名：

```text
dist/rust-portable-v1.100.0-r2-linux-x64.tar.gz
```

脚本执行以下动作：

1. 从 `versions.env` 读取两个版本。
2. 缺少组件时调用 `prepare-linux.sh`。
3. 把 `linux/`、`shared/`、README、LICENSE 和组件包复制到临时目录。
4. 写入 `VERSION`、`RUST_VERSION`、`RELEASE_VERSION` 和 `BUILD-INFO.txt`。
5. 主机可以运行目标架构时，在临时前缀中离线安装，运行 `doctor.sh` 和示例程序。
6. 生成 tar.gz 和 SHA256。

跳过自检（只用于调试脚本）：

```bash
bash scripts/build-linux.sh --arch x64 --skip-doctor
```

保留临时目录：

```bash
bash scripts/build-linux.sh --arch x64 --keep-staging
```

离线容器测试：

```bash
# x64，RHEL 系
bash scripts/test-linux-docker.sh \
  --bundle dist/rust-portable-v1.100.0-linux-x64.tar.gz \
  --arch x64 --image oraclelinux:8 --platform linux/amd64

# arm64，Debian 系
bash scripts/test-linux-docker.sh \
  --bundle dist/rust-portable-v1.100.0-linux-arm64.tar.gz \
  --arch arm64 --image debian:12 --platform linux/arm64
```

`--arch` 省略时从资产名推断。
arm64 默认使用 `debian:12`，x64 默认使用 `oraclelinux:8`。
容器先联网安装 gcc、g++、make、tar、xz、findutils。
然后容器在 `--network none` 下安装、自检、补装组件和卸载。

Linux 包不使用 rustup。
组件清单：

- rustc
- cargo
- rust-std
- rustfmt
- clippy
- rust-analyzer
- rust-src

新增组件时：

1. 在 `scripts/prepare-linux.sh` 的 `COMPONENT_NAMES` 增加清单包名。
2. 重新运行 `prepare-linux.sh` 和 `build-linux.sh`。
3. `install.sh` 会自动安装 `linux/packages/*.tar.xz`，不需要改安装逻辑。
4. 已安装的机器重跑新的 `install.sh`，或用 `add-component.sh` 补装。
5. 更新 `linux/README.md` 和 `shared/VERSIONS.md`。

同一 Rust 版本只增加组件时，按第 5.1 节更新现有 Release。

## 3. 发布前验证

### 3.1 Windows

1. 在一个新目录解压 ZIP。
2. 确认顶层目录是 `rust-portable/`。
3. 确认目录中没有 `dist/`、`.git/`、`target/`、Cargo 缓存。
4. 双击 `windows\configure-env.bat`。
5. 重新打开终端。
6. 运行 `windows\doctor.bat`。
7. 运行示例：

```bat
cargo run --manifest-path shared\examples\hello\Cargo.toml
```

8. 校验 SHA256：

```bat
certutil -hashfile rust-portable-v1.100.0-windows-x64.zip SHA256
```

输出必须与 `SHA256SUMS` 一致。

### 3.2 Linux

1. 在一个新目录解压 tar.gz。
2. 确认顶层目录是 `rust-portable/`。
3. 确认目录中有 `linux/packages/SHA256SUMS`。
4. 确认 `BUILD-INFO.txt` 的 `Rust target` 与 `uname -m` 一致。
5. 运行离线容器测试：
   - x64：`oraclelinux:8`（RHEL 系）。
   - arm64：`debian:12`（Debian 系）。

```bash
bash scripts/test-linux-docker.sh \
  --bundle dist/rust-portable-v1.100.0-linux-x64.tar.gz \
  --arch x64 --platform linux/amd64

bash scripts/test-linux-docker.sh \
  --bundle dist/rust-portable-v1.100.0-linux-arm64.tar.gz \
  --arch arm64 --platform linux/arm64
```

容器测试执行安装、自检、示例、补装组件和卸载。
6. 在干净的目标系统断网安装一次：
   - RHEL 8/9、Oracle Linux 8/9、CentOS Stream。
   - Debian 12、Ubuntu 22.04/24.04。
7. 运行 `doctor.sh` 和示例。
   系统级安装后，普通用户运行示例时用 `--target-dir` 指定可写目录：

   ```bash
   cargo run --target-dir "$HOME/.cache/rust-portable/hello-target" \
     --manifest-path /opt/rust-portable/share/rust-portable/shared/examples/hello/Cargo.toml
   ```

8. 校验 SHA256：

```bash
sha256sum -c SHA256SUMS --ignore-missing
```

输出必须与 `SHA256SUMS` 中对应架构的行一致。

修订版把示例中的 `v1.100.0` 替换为 `v1.100.0-r2`。

## 4. 提交并运行工作流

推荐流程：

1. 修改 `versions.env`。
2. 修改 `CHANGELOG.md`。
3. 新增 `docs/release-notes/v<RELEASE_VERSION>.md`。
4. 提交并推送 `main`。
5. 运行 `Release` 工作流（见第 7 节）。

工作流创建标签和 Release。维护者不要手动创建标签。

```bash
git status
git add versions.env CHANGELOG.md docs/release-notes
git commit -m "Release v1.100.0"
git push origin main
```

确认 `git status` 中没有工具链目录。
`git count-objects -vH` 显示的仓库体积应只有几 MB。

如果手动打标签，标签必须等于 `v<RELEASE_VERSION>`。
标签指向的提交必须包含相同的 `versions.env`。
不匹配时，工作流会拒绝运行。

## 5. 手动创建 GitHub Release（备用）

工作流不可用时，才需要本地构建并手动发布。
需要 GitHub CLI：

```bash
gh auth login
```

合并校验和：

```bash
cat dist/SHA256SUMS dist/SHA256SUMS.linux-* > dist/SHA256SUMS.merged
mv dist/SHA256SUMS.merged dist/SHA256SUMS
```

创建草稿：

```bash
gh release create v1.100.0 \
  dist/rust-portable-v1.100.0-windows-x64.zip \
  dist/rust-portable-v1.100.0-linux-x64.tar.gz \
  dist/rust-portable-v1.100.0-linux-arm64.tar.gz \
  dist/SHA256SUMS \
  --title "rust-portable v1.100.0" \
  --notes-file docs/release-notes/v1.100.0.md \
  --draft
```

检查资产后发布：

```bash
gh release edit v1.100.0 --draft=false
```

### 5.1 同一 Rust 版本重新打包

推荐创建修订 Release。
不修改 `RUST_VERSION`。
把 `RELEASE_VERSION` 设置为新的修订版本：

```dotenv
RUST_VERSION=1.100.0
RELEASE_VERSION=1.100.0-r2
```

本地发布时，标签必须等于 `v<RELEASE_VERSION>`：

```bash
gh release create v1.100.0-r2 \
  dist/rust-portable-v1.100.0-r2-windows-x64.zip \
  dist/rust-portable-v1.100.0-r2-linux-x64.tar.gz \
  dist/rust-portable-v1.100.0-r2-linux-arm64.tar.gz \
  dist/SHA256SUMS \
  --title "rust-portable v1.100.0-r2" \
  --notes-file docs/release-notes/v1.100.0-r2.md \
  --draft
```

原 Release 保持不变。

只有在必须修复已发布 Release 的资产时，才替换现有资产：

```bash
gh release download v1.100.0 -p SHA256SUMS -O dist/SHA256SUMS.existing
cat dist/SHA256SUMS.existing dist/SHA256SUMS.linux-* > dist/SHA256SUMS
gh release upload v1.100.0 \
  dist/rust-portable-v1.100.0-linux-x64.tar.gz \
  dist/rust-portable-v1.100.0-linux-arm64.tar.gz \
  dist/SHA256SUMS --clobber
```

替换后更新 Release Notes。

## 6. Release Notes 模板

```markdown
## rust-portable v1.100.0

### 平台

- Windows 10/11 x64
- Linux x64 和 Linux arm64（RHEL 系、Debian、Ubuntu，glibc 2.17+）

### 工具链

- Rust 1.100.0
- Cargo 1.100.0
- rustup 1.29.2（仅 Windows）
- MinGW-w64 GCC 16.2.0（仅 Windows）
- Windows target: x86_64-pc-windows-gnu
- Linux x64 target: x86_64-unknown-linux-gnu
- Linux arm64 target: aarch64-unknown-linux-gnu
- Linux 组件：rustc、cargo、rust-std、rustfmt、clippy、rust-analyzer、rust-src

### 资产

- rust-portable-v1.100.0-windows-x64.zip
- rust-portable-v1.100.0-linux-x64.tar.gz
- rust-portable-v1.100.0-linux-arm64.tar.gz
- SHA256SUMS

修订版把文件名中的 `v1.100.0` 替换为 `v1.100.0-r2`。

### 安装（Windows）

1. 解压到目标路径。支持含空格的路径，例如 `D:\Program Files\rust-portable`。
2. 运行 `windows\configure-env.bat`。
3. 重新打开终端。
4. 运行 `windows\doctor.bat`。

### 安装（Linux）

1. 下载与 `uname -m` 对应的资产，解压到不含空格的路径。
2. 安装依赖：
   - RHEL 系：`sudo dnf install -y gcc gcc-c++ make tar xz findutils`。
   - Debian/Ubuntu：`sudo apt-get update && sudo apt-get install -y gcc g++ make tar xz-utils findutils`。
3. 安装：`linux/install.sh`。
   没有参数且终端可交互时，脚本询问安装参数并给出推荐默认值。
   系统级非交互式安装：`sudo linux/install.sh --non-interactive`。
4. 打开新终端。
5. 运行 `/opt/rust-portable/share/rust-portable/doctor.sh`。

### 已知限制

- Linux 安装前缀不能包含空格。
- Windows 仅支持 x64。
- Linux 支持 x86_64 和 aarch64，不支持 i686 和 musl。
- Linux 包不包含 GCC；GCC 由系统仓库提供。
- Linux 包默认不包含 rust-docs 和 llvm-tools。
- 第三方 crate 仍需要内网镜像或 vendor 目录。
```

## 7. 自动化发布

仓库包含 `.github/workflows/release.yml`。
版本来自当前提交的 `versions.env`。
工作流不解析修订号。它直接读取两个版本。

推荐流程：

1. 修改 `versions.env`。
2. 提交并推送 `main`。
3. Actions → `Release` → `Run workflow`。
4. 不填写版本输入。
5. 等待构建和自检通过。
6. 工作流创建标签 `v<RELEASE_VERSION>` 和 Release。

工作流输入：

- `draft`：创建草稿 Release。
- `dry_run`：只构建并上传 Actions artifact。
- `npm_only`：只发布已有 Release 的 npm 包。
- `npm_tag`：`npm_only` 使用的已有标签。

工作流不接收 Rust 版本或发布版本输入。

首次验证时，先运行 dry run：

```bash
gh workflow run Release --ref main -f dry_run=true
```

dry run 会完整执行构建和自检，但不改动标签和 Release。
产物在对应 run 的 Artifacts 中下载，保留 7 天。

工作流执行：

1. `resolve`：读取 `versions.env`，校验版本，生成 `tag`、`asset_version` 和 `npm_version`。dry run 时跳过标签检查。
2. `preflight`：校验 Rust 版本存在。失败时不启动长时间构建。
3. `build-windows`：运行 `prepare-windows.ps1` 和 `build-windows.ps1`。脚本读取同一个 `versions.env`。
4. `build-linux`：矩阵构建 x64 和 arm64。
   - x64 在 `ubuntu-latest` 上运行，测试镜像为 `oraclelinux:8`。
   - arm64 在 `ubuntu-24.04-arm` 上运行，测试镜像为 `debian:12`。
5. 每个架构运行 `prepare-linux.sh`、`build-linux.sh --arch <ARCH>` 和 `test-linux-docker.sh`。
6. `publish`：下载全部 artifact，合并 `SHA256SUMS`，创建标签和 Release，上传资产。dry run 时跳过。
7. `publish-npm`：读取标签中的 `versions.env`，构建并发布 npm 包。修订版本自动追加 `r<N>` dist-tag。

推送标签仍然支持：

```bash
git tag -a v1.100.0-r2 -m "rust-portable v1.100.0-r2"
git push origin v1.100.0-r2
```

标签必须等于 `v<RELEASE_VERSION>`，否则工作流在第一步失败。
不要同时使用标签推送和手动运行。

正常发布的资产名：

```text
rust-portable-v1.100.0-windows-x64.zip
rust-portable-v1.100.0-linux-x64.tar.gz
rust-portable-v1.100.0-linux-arm64.tar.gz
```

修订发布的资产名：

```text
rust-portable-v1.100.0-r2-windows-x64.zip
rust-portable-v1.100.0-r2-linux-x64.tar.gz
rust-portable-v1.100.0-r2-linux-arm64.tar.gz
```

工作流启用前，必须先确认：

- 仓库 Settings → Actions → General → Workflow permissions 允许读写。
- 仓库可以使用 arm64 托管运行器（`ubuntu-24.04-arm`）。
- 固定版本的下载地址和 SHA256 不变。
- Windows 自检通过。
- Linux x64 和 arm64 离线容器测试通过。
- 大文件资产没有超过 GitHub 单文件 2 GiB 限制。

## 8. 平台资产命名

```text
rust-portable-v<RELEASE_VERSION>-windows-x64.zip
rust-portable-v<RELEASE_VERSION>-linux-x64.tar.gz
rust-portable-v<RELEASE_VERSION>-linux-arm64.tar.gz
```

全部资产上传到同一个 Release。
每个 Release 附带一个 `SHA256SUMS`。
修订版使用独立 Release 标签 `v<RELEASE_VERSION>`。
`SHA256SUMS` 包含 Windows、Linux x64 和 Linux arm64 三行。

本地构建时：

- Windows 脚本写 `dist/SHA256SUMS`。
- Linux 脚本写 `dist/SHA256SUMS.linux-<arch>`，例如 `SHA256SUMS.linux-x64`。
- 手动发布前合并：

```bash
cat dist/SHA256SUMS dist/SHA256SUMS.linux-* > dist/SHA256SUMS.merged
mv dist/SHA256SUMS.merged dist/SHA256SUMS
```

GitHub Actions 的 `publish` 会自动完成合并。

## 9. npm 发布（可选）

npm 发布默认是可选的人工操作。
npm 发布默认不属于 Release 流程。
可以使用 Release 工作流的 npm 作业发布。
设置仓库变量 `NPM_AUTO_PUBLISH=true` 后，Release 工作流自动发布 npm 包。
npm 发布使用 Trusted Publishing，不保存 token。
已有 Release 可以使用 `npm_only=true` 和 `npm_tag=<tag>` 单独发布 npm 包。
完整步骤见 `docs/NPM-PUBLISHING.md`。
用户安装说明见 `docs/NPM.md`。

npm 包支持 Windows x64、Linux x64 和 Linux arm64。
用户使用：

```bash
npx @ihason/rust-portable setup
```

安装时不访问 GitHub。
所有数据来自 npm 分片包。

脚本位置：

- `scripts/npm/build.mjs`：从 `dist` 中的三个平台资产生成 npm 包。
- `scripts/npm/publish.mjs`：按分片包、平台包、入口包的顺序发布。
- `scripts/npm/cli.js`：入口包的 `rust-portable` 命令。
- `scripts/npm/setup.js`：平台包的交互式 setup。
- `scripts/npm/extract.js`：拼接分片、校验和解压。
- `scripts/npm/install.js`：`npm install` 的 postinstall。

npm 包版本等于 `versions.env` 的 `RELEASE_VERSION`。
修订发布时，`RELEASE_VERSION` 为 `<RUST_VERSION>-r<N>`，例如 `1.100.0-r4`。
同一 Rust 版本重新发布时使用新的修订号。
npm 版本不可覆盖。已发布版本有问题时，发布新的修订号。

npm 包使用三个平台资产。
发布前必须准备：

```text
dist/rust-portable-v<RELEASE_VERSION>-windows-x64.zip
dist/rust-portable-v<RELEASE_VERSION>-linux-x64.tar.gz
dist/rust-portable-v<RELEASE_VERSION>-linux-arm64.tar.gz
dist/SHA256SUMS
dist/SHA256SUMS.linux-x64
dist/SHA256SUMS.linux-arm64
```

`SHA256SUMS` 可以是合并文件。
`build.mjs` 按资产名查找 SHA256。
`SHA256SUMS.linux-*` 不存在时，`build.mjs` 使用 `SHA256SUMS`。

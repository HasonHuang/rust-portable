# Changelog

## 1.100.1-r2 - 2026-12-05

- 修复 Windows 含空格安装路径下的链接失败。
  WinLibs GCC 把可选的 `default-manifest.o` 用长路径加入链接参数，`ld` 在空格处拆开。
- 发布包移除 MinGW 工具链中的 `default-manifest.o`。
- 发布工作流在 Windows 构建前启用 8.3 短路径。
- 含空格路径自检使用系统盘根目录的新目录。
- 自检新增正常路径模式，用于诊断 8.3 不可用的情况。
- 8.3 不可用时，脚本使用正常路径并打印警告，不再报错退出。
- 更新 README、RELEASING、NPM 和 VERSIONS 文档。

## 1.100.1-r1 - 2026-12-03

- 修复 Windows 含空格安装路径下的 `cargo build` 失败。
- Windows 环境脚本使用 8.3 短路径设置 `CARGO_HOME`、`RUSTUP_HOME`、`MINGW_HOME` 和 PATH。
- 如果卷禁用了 8.3 短路径，`configure-env.bat` 报错，并提示改用不含空格的路径。
- `scripts/build-windows.ps1` 新增含空格路径自检。自检默认运行，失败时停止发布。本地快速构建可以使用 `-SkipSpaceCheck`。
- 更新 README 和 RELEASING 文档。

## 1.100.1 - 2026-12-01

- 升级 Rust 到 1.100.1。
- 版本由 Git 标签决定。推送 `v<MAJOR.MINOR.PATCH>` 或 `v<MAJOR.MINOR.PATCH>-r<N>` 触发 Release 工作流。
- 工作流从标签解析 Rust 版本、发布版本和修订号。
- 手动运行使用 `tag` 输入。删除 `npm_tag` 输入。
- 构建脚本接收版本参数。工作流传递标签中的版本。
- 包内新增 `RUST_VERSION` 和 `RELEASE_VERSION`。保留 `VERSION` 以兼容旧安装器。
- 安装器和自检脚本同时显示发布版本和 Rust 版本。重新安装时按发布版本比较。
- npm 修订版自动追加 `r<N>` dist-tag。
- Release 工作流新增预检。Rust 版本不存在时提前失败。
- Release 工作流新增 npm 发布作业。作业使用 Trusted Publishing，不需要 token。
- 设置仓库变量 `NPM_AUTO_PUBLISH=true` 后，Release 工作流自动发布 npm 包。
- Release 工作流新增 `npm_only` 手动入口，用于发布已有 Release 的 npm 包。
- npm 发布后的验证增加重试，容忍 registry 复制延迟。
- npm CLI 的平台包缺失提示增加 npx 缓存清理步骤。
- `scripts/npm/publish.mjs` 支持 npm Trusted Publishing。
- `scripts/npm/build.mjs` 支持合并的 `SHA256SUMS`。
- Windows 的 `configure-env.bat` 和 `remove-env.bat` 改为纯批处理，不再依赖 PowerShell。
- Windows 安装时用户 PATH 超过 7000 字符会明确报错，不会写入不完整的环境变量。
- Windows 安装目录支持空格，例如 `D:\Program Files\rust-portable`。
- Windows 安装和卸载完成后打印已写入的环境变量；写入失败时打印可手动配置的值。
- npm setup 和 npm install 不再拒绝含空格的 Windows 安装目录。

## 1.100.0 - 2026-11-29

- 升级 Rust 到 1.100.0。
- Cargo 为 1.100.0。
- 包含 Linux arm64 离线安装包和 Debian/Ubuntu 支持。
- Linux 安装脚本新增交互式安装。无参数且终端可交互时询问安装参数。
- Linux 示例命令使用 `--target-dir`，支持系统级安装后的普通用户运行。
- npm 包新增 Linux x64 和 Linux arm64 平台包。
- npm 入口包新增 `rust-portable` 命令和 `setup` 子命令。
- `npx @ihason/rust-portable setup` 进入交互式安装，默认值使用推荐值。
- setup 不访问 GitHub，所有数据来自 npm 分片包。
- npm 包同时支持 Windows x64、Linux x64 和 Linux arm64。
- `npm install` 继续自动解压；npx 下由 setup 控制安装。
- 新增 `scripts/npm/cli.js`、`setup.js`、`extract.js`，重写 `install.js`。
- npm 构建脚本支持三个平台资产和按平台输出。
- npm 发布脚本按分片包、平台包、入口包顺序发布。
- 更新 `shared/VERSIONS.md` 中的 1.100.0 组件版本和 SHA256。

## 1.99.1-r3 - 2026-11-29

- 新增 Linux arm64 离线安装包 `rust-portable-v<version>-linux-arm64.tar.gz`。
- Linux 安装脚本同时支持 `x86_64` 和 `aarch64`，并拒绝架构不匹配的安装包。
- Linux 依赖安装支持 `dnf`、`yum` 和 `apt-get`。
- 支持 Debian 和 Ubuntu。
- `prepare-linux.sh`、`build-linux.sh`、`test-linux-docker.sh` 新增 `--arch`。
- 组件包按 `<version>/<arch>` 分开保存，校验和文件按架构命名。
- Release 工作流矩阵构建 Linux x64 和 arm64。
- GitHub Actions `Release` 工作流自动构建 Windows 便携包，发布版本号取自 `VERSION`（即 Rust 版本号）。
- 工作流支持推送 `v<Rust版本>` 标签，也支持在 Actions 页面手动运行并自动创建标签。
- 构建脚本新增校验：打包的 `rustc --version` 必须等于发布版本。
- 打包时按构建版本写入 `VERSION`，避免仓库文件与工具链版本不一致。
- 打包优先使用 7-Zip 最高压缩级别 `-mx=9`，并支持从 PATH 查找 7-Zip。
- 发布包移除未安装组件的 rustup 代理（rls、rust-gdbgui、rust-lldb、cargo-miri），压缩后约减少 20 MB。
- 工具链目录改为动态查找，兼容 CI 的版本命名和本地的 `stable-*` 别名。
- 新增 Linux x64 离线安装包 `rust-portable-v<version>-linux-x64.tar.gz`。
- Linux 包使用 Rust 官方独立组件：rustc、cargo、rust-std、rustfmt、clippy、rust-analyzer、rust-src。
- Linux 包不使用 rustup，不需要外网。
- 新增 `linux/install.sh`、`env.sh`、`doctor.sh`、`uninstall.sh`、`add-component.sh`。
- 新增 `scripts/prepare-linux.sh`、`scripts/build-linux.sh`、`scripts/test-linux-docker.sh`。
- Release 工作流新增 `build-linux`，发布时合并 Windows 和 Linux 的 `SHA256SUMS`。
- 支持同一 Rust 版本的修订标签 `v<version>-r<N>`，资产名包含修订号。
- 构建脚本新增 Windows `-Revision` 和 Linux `--revision` 参数。
- Linux 包在 Oracle Linux 8.10 容器中断网验证安装、组件运行、补装组件和卸载。

## 1.99.1 - 2026-11-02

- 首次发布。
- 项目版本号与 Rust 版本号一致。
- Windows x64 便携包：Rust 1.99.1、Cargo 1.99.1、rustup 1.29.2。
- 目标平台：`x86_64-pc-windows-gnu`。
- 包含 MinGW-w64 GCC 16.2.0（WinLibs、MSVCRT、POSIX 线程、SEH）。
- 包含 rustfmt、clippy、rust-analyzer、rust-src。
- 包含 `windows\configure-env.bat`、`windows\doctor.bat` 等启动和自检脚本。
- `shared/` 包含示例、C 测试、许可证和版本文档。
- Linux 支持尚未包含。

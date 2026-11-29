# Changelog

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

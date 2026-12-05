# 版本与来源

采集日期：2026-12-01

## 发布包版本

- rust-portable：1.100.1
- 项目版本号与 Rust 版本号一致。
- 同一 Rust 版本的修订包使用 `v1.100.1-r<N>` 标签，包内 Rust 版本不变。

## 平台范围

- Windows x64：完整便携工具链。
- Linux x64 和 arm64：离线安装包，包含 Rust 官方独立组件。
- Linux 目标：`x86_64-unknown-linux-gnu`、`aarch64-unknown-linux-gnu`。
- Linux 最低要求：glibc 2.17、kernel 3.2。
- Linux 验证环境：
  - Oracle Linux 8.10 x86_64（glibc 2.28、kernel 4.18）。
  - Debian 12 arm64（CI 容器测试）。
  - AlmaLinux 10.1 arm64（本次发布前本地验证）。

## Windows 已安装工具链

```text
rustc 1.100.1 (20ddd0171 2026-11-25)
cargo 1.100.1 (3acc79c0c 2026-11-05)
rustup 1.29.2 (d8c92c676 2026-10-21)
default host: x86_64-pc-windows-gnu
default toolchain: stable-x86_64-pc-windows-gnu
rustup profile: minimal
```

已安装 Rust 组件：

```text
cargo-x86_64-pc-windows-gnu
clippy-x86_64-pc-windows-gnu
rust-analyzer-x86_64-pc-windows-gnu
rust-mingw-x86_64-pc-windows-gnu
rust-src
rust-std-x86_64-pc-windows-gnu
rustc-x86_64-pc-windows-gnu
rustfmt-x86_64-pc-windows-gnu
```

MinGW-w64（WinLibs personal build）：

```text
gcc-16.2.0-mingw-w64msvcrt-14.0.0-r2
GCC 16.2.0
GDB 18.1
MinGW-w64 14.0.0 (MSVCRT)
GNU Binutils 2.47.20260726
GNU Make 4.4.1
CMake 4.4.3
Ninja 1.13.2
Thread model: posix
Runtime library: MSVCRT
```

## Linux 已安装组件

Linux 包使用 Rust 官方独立安装器。
Linux 包不使用 rustup。

组件版本与 Rust 1.100.1 发布一致：

```text
rustc 1.100.1 (20ddd0171 2026-11-25)
cargo 1.100.1 (3acc79c0c 2026-11-05)
rustfmt 1.11.0-stable (20ddd01716 2026-11-25)
clippy 0.1.100 (20ddd01716 2026-11-25)
rust-analyzer 1.100.1 (20ddd01 2026-11-25)
default target: x86_64-unknown-linux-gnu
```

arm64 包的默认目标是 `aarch64-unknown-linux-gnu`。

系统依赖由目标机提供。
RHEL 系：

```text
gcc
gcc-c++
make
tar
xz
findutils
```

Debian 和 Ubuntu：

```text
gcc
g++
make
tar
xz-utils
findutils
```

Linux 包不包含：

- rust-docs
- llvm-tools
- rust-analysis
- rustc-dev

需要时可以执行 `add-component.sh` 补装。

## 下载来源与校验

### rustup-init.exe

- 文件：`windows/bootstrap/rustup-init.exe`
- URL: <https://static.rust-lang.org/rustup/archive/1.29.2/x86_64-pc-windows-gnu/rustup-init.exe>
- Version: 1.29.2 (d8c92c676 2026-10-21)
- SHA256:

```text
d2845ad914acf5add202100c0a7ddf19ab1c3e52521e12841bafff13888e49bb
```

### WinLibs MinGW-w64

- 位置：`windows/toolchain/mingw64/`
- Release: `16.2.0posix-14.0.0-msvcrt-r2`
- File: `winlibs-x86_64-posix-seh-gcc-16.2.0-mingw-w64msvcrt-14.0.0-r2.zip`
- URL: <https://github.com/brechtsanders/winlibs_mingw/releases/download/16.2.0posix-14.0.0-msvcrt-r2/winlibs-x86_64-posix-seh-gcc-16.2.0-mingw-w64msvcrt-14.0.0-r2.zip>
- SHA256:

```text
1b90ec73c96e6905a913746b56fb6b20122422787029810d3afc6a3b440f2322
```

- 发布包移除了可选的 `default-manifest.o`。
  GCC 会用长路径添加该文件，`ld` 会在空格处拆分参数。

### Windows Rust 工具链

安装命令（等价于本包的安装方式）：

```bat
set CARGO_HOME=<包根目录>\windows\cargo
set RUSTUP_HOME=<包根目录>\windows\rustup
windows\bootstrap\rustup-init.exe -y --no-modify-path --profile minimal --default-host x86_64-pc-windows-gnu --default-toolchain <RUST_VERSION>-x86_64-pc-windows-gnu
windows\cargo\bin\rustup.exe component add rustfmt clippy rust-analyzer rust-src
windows\cargo\bin\rustup.exe set profile minimal
```

> `<RUST_VERSION>` 取发布标签中的 Rust 版本。
> 例如标签 `v1.100.1` 对应 `1.100.1`。
> 包内 `RUST_VERSION` 文件和 `BUILD-INFO.txt` 也记录该值。
> 不要写成 `stable`，否则会安装当时的最新 stable，而不是发布版本。

> 为了控制体积，没有安装 `llvm-tools`、`rust-docs`、`rust-analysis`。
> 需要时可用 `rustup component add <名称>` 重新安装。

## Linux 下载来源与校验

### 发布清单

- URL: <https://static.rust-lang.org/dist/channel-rust-1.100.1.toml>
- SHA256:

```text
5b7037aed7436905b9c8ebc5af92554df9e045408a294a8f08f216ff7687d273
```

`scripts/prepare-linux.sh` 读取该清单，并按 `--arch` 选择 `x86_64-unknown-linux-gnu` 或 `aarch64-unknown-linux-gnu` 的 xz 包。

### 组件包

| 组件 | 文件 | SHA256 |
| --- | --- | --- |
| rustc | `rustc-1.100.1-x86_64-unknown-linux-gnu.tar.xz` | `e8e8f0a79da23a7526aea34f2da59e96ea8f51e4ef5e5a3831f71f41e63a495e` |
| cargo | `cargo-1.100.1-x86_64-unknown-linux-gnu.tar.xz` | `f0a81f7ea2e3238e85fadb3b9f5bc03111ed368697a04dd350567f6ed836d638` |
| rust-std | `rust-std-1.100.1-x86_64-unknown-linux-gnu.tar.xz` | `27c6ff8ce7d6a968dc98c74e0c214a92a1e7b61d7c2b027189040bc649a4bdc1` |
| rust-src | `rust-src-1.100.1.tar.xz` | `7fa2b6310c255785f6567c5745b38a7c75070703f777d0c8c53a867019b31128` |
| rustfmt | `rustfmt-1.100.1-x86_64-unknown-linux-gnu.tar.xz` | `26c96dbf9253c9be9c340233d91ca9e385095335fd8a97a2698373e188620461` |
| clippy | `clippy-1.100.1-x86_64-unknown-linux-gnu.tar.xz` | `b52b5e99cefde12a46f861c39f335a4fc441e5c56bddf1f4884536ebf29a6fd7` |
| rust-analyzer | `rust-analyzer-1.100.1-x86_64-unknown-linux-gnu.tar.xz` | `ccabb1ce7b77e7522f8ff857182630d3c2a459405b31a01dcb2541e8042d41b5` |

官方文件位于：

```text
https://static.rust-lang.org/dist/2026-11-27/<file>
```

上表为 x64 文件。
arm64 使用 `aarch64-unknown-linux-gnu` 的同名文件，SHA256 不同。
`rust-src-1.100.1.tar.xz` 与架构无关，两个包共用。

### 安装命令

官方组件的安装方式：

```bash
tar -xJf rustc-1.100.1-x86_64-unknown-linux-gnu.tar.xz -C /tmp
bash /tmp/rustc-1.100.1-x86_64-unknown-linux-gnu/install.sh \
  --prefix=/opt/rust-portable --disable-ldconfig
```

发布包中的 `linux/install.sh` 会自动完成全部组件的安装和校验。

## 验证记录

- Linux：7 个组件的 SHA256 与官方 1.100.1 发布清单一致。
- Linux：rustc、cargo、rustfmt、clippy、rust-analyzer 均可运行。
- Linux：`cargo new`、`cargo metadata` 和示例在 `CARGO_NET_OFFLINE=true` 下通过。
- Linux：x64 和 arm64 的离线容器测试由 GitHub Actions 在发布时执行。
- Windows：`doctor.bat`、临时 Rust 项目、C/C++ 编译和示例由 GitHub Actions 在发布时执行。
- Windows：安装和卸载脚本在含空格路径（例如 `D:\Program Files\rust-portable`）下通过。

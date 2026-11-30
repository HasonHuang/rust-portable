# 版本与来源

采集日期：2026-11-29

## 发布包版本

- rust-portable：1.100.0
- 项目版本号与 Rust 版本号一致。
- 同一 Rust 版本的修订包使用 `v1.100.0-r<N>` 标签，包内 Rust 版本不变。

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
rustc 1.100.0 (0ef1bc386 2026-11-09)
cargo 1.100.0 (3acc79c0c 2026-11-05)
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

组件版本与 Rust 1.100.0 发布一致：

```text
rustc 1.100.0 (0ef1bc386 2026-11-09)
cargo 1.100.0 (3acc79c0c 2026-11-05)
rustfmt 1.11.0-stable (0ef1bc3860 2026-11-09)
clippy 0.1.100 (0ef1bc3860 2026-11-09)
rust-analyzer 1.100.0 (0ef1bc3 2026-11-09)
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

### Windows Rust 工具链

安装命令（等价于本包的安装方式）：

```bat
set CARGO_HOME=<包根目录>\windows\cargo
set RUSTUP_HOME=<包根目录>\windows\rustup
windows\bootstrap\rustup-init.exe -y --no-modify-path --profile minimal --default-host x86_64-pc-windows-gnu --default-toolchain <RUST_VERSION>-x86_64-pc-windows-gnu
windows\cargo\bin\rustup.exe component add rustfmt clippy rust-analyzer rust-src
windows\cargo\bin\rustup.exe set profile minimal
```

> `<RUST_VERSION>` 取 `versions.env` 中的 Rust 版本，例如 `1.100.0`。
> 包内 `RUST_VERSION` 文件和 `BUILD-INFO.txt` 也记录该值。
> 不要写成 `stable`，否则会安装当时的最新 stable，而不是发布版本。

> 为了控制体积，没有安装 `llvm-tools`、`rust-docs`、`rust-analysis`。
> 需要时可用 `rustup component add <名称>` 重新安装。

## Linux 下载来源与校验

### 发布清单

- URL: <https://static.rust-lang.org/dist/channel-rust-1.100.0.toml>
- SHA256:

```text
3051e859570f64a8c5acb9d09e87425db52c7d97287c67e8f6d57d7d34ef9258
```

`scripts/prepare-linux.sh` 读取该清单，并按 `--arch` 选择 `x86_64-unknown-linux-gnu` 或 `aarch64-unknown-linux-gnu` 的 xz 包。

### 组件包

| 组件 | 文件 | SHA256 |
| --- | --- | --- |
| rustc | `rustc-1.100.0-x86_64-unknown-linux-gnu.tar.xz` | `f1d0b1dec81dab6f523cd098507763487b0d4bd7fd2c87582f154128719be03b` |
| cargo | `cargo-1.100.0-x86_64-unknown-linux-gnu.tar.xz` | `7e29ce07d7c6e92d1826870575ba27d57fff6cb3e754aa57d99099cb88fab35d` |
| rust-std | `rust-std-1.100.0-x86_64-unknown-linux-gnu.tar.xz` | `4591b6486594ded52ecd6135db95bf9355bbd3ca7a380888b141528bbcf9a5d4` |
| rust-src | `rust-src-1.100.0.tar.xz` | `107afa7819b500c573b21a160b08f1a20bc2dfd99550717e1ffbbdb09da7ec6e` |
| rustfmt | `rustfmt-1.100.0-x86_64-unknown-linux-gnu.tar.xz` | `4c9389e4722b16499e5d47d89837ec84a4ef755f105ed2a84c038156064e01ab` |
| clippy | `clippy-1.100.0-x86_64-unknown-linux-gnu.tar.xz` | `0d18df3bff6c852ef8243727fed075ecb33dbf93b8ab8c138c2f45e3f270102a` |
| rust-analyzer | `rust-analyzer-1.100.0-x86_64-unknown-linux-gnu.tar.xz` | `eecc8bc9a73c8b543c3cbf634200cc96887dc466acac56d61861b17d8b1a5674` |

官方文件位于：

```text
https://static.rust-lang.org/dist/2026-11-12/<file>
```

上表为 x64 文件。
arm64 使用 `aarch64-unknown-linux-gnu` 的同名文件，SHA256 不同。
`rust-src-1.100.0.tar.xz` 与架构无关，两个包共用。

### 安装命令

官方组件的安装方式：

```bash
tar -xJf rustc-1.100.0-x86_64-unknown-linux-gnu.tar.xz -C /tmp
bash /tmp/rustc-1.100.0-x86_64-unknown-linux-gnu/install.sh \
  --prefix=/opt/rust-portable --disable-ldconfig
```

发布包中的 `linux/install.sh` 会自动完成全部组件的安装和校验。

## 验证记录

- Linux：7 个组件的 SHA256 与官方 1.100.0 发布清单一致。
- Linux：AlmaLinux 10.1 arm64 中 Rust 1.100.0 离线安装、`doctor.sh` 和示例通过。
- Linux：rustc、cargo、rustfmt、clippy、rust-analyzer 均可运行。
- Linux：`cargo new`、`cargo metadata` 和示例在 `CARGO_NET_OFFLINE=true` 下通过。
- Linux：`add-component.sh` 和 `uninstall.sh` 通过。
- Linux：x64 和 arm64 的离线容器测试由 GitHub Actions 在发布时执行。
- Windows：`doctor.bat`、临时 Rust 项目、C/C++ 编译和示例由 GitHub Actions 在发布时执行。
- Windows：安装和卸载脚本在含空格路径（例如 `D:\Program Files\rust-portable`）下通过。
- Windows：`doctor.bat` 在含空格路径下通过，包括 WinLibs MinGW GCC 16.2 的 C 编译。

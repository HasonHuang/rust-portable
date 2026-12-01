# npm 发布逐步指南

## 1. 范围

本文说明如何构建和发布 rust-portable 的 npm 包。

npm 包支持：

- Windows x64
- Linux x64
- Linux arm64

npm 发布默认是单独的操作。
npm 发布默认不属于 Release 流程。
维护者可以用 Release 工作流的 npm 作业发布，也可以在本地发布，或跳过。

用户安装说明见 `docs/NPM.md`。

## 2. 发布内容

一次完整发布包含以下 npm 包：

| 类型 | 数量 | 示例 |
| --- | --- | --- |
| 入口包 | 1 | `@ihason/rust-portable` |
| 平台包 | 3 | `@ihason/rust-portable-linux-arm64` |
| 分片包 | 按资产大小 | `@ihason/rust-portable-linux-arm64-chunk-01` |

分片大小默认 100 MiB。
典型数量：

- Windows x64：6 个分片。
- Linux x64：2 个分片。
- Linux arm64：2 个分片。

总计约 14 个包。
分片数量按实际资产大小计算。

发布顺序：

1. 全部分片包。
2. 全部平台包。
3. 入口包。

`scripts/npm/publish.mjs` 自动按此顺序发布。
发布失败时停止。
入口包不会在分片缺失时发布。

## 3. 一次性准备

1. 安装 Node.js 18 或更新版本。
2. 登录 npm：

   ```bash
   npm login
   ```

3. 确认 scope 权限：

   ```bash
   npm whoami
   ```

4. 确认 npm registry：

   ```bash
   npm config get registry
   ```

5. 准备至少 5 GB 可用磁盘空间。

scope 默认从 `NPM_SCOPE` 读取。
本文示例使用 `ihason`：

```bash
export NPM_SCOPE=ihason
```

Windows PowerShell：

```powershell
$env:NPM_SCOPE = 'ihason'
```

## 4. 选择版本

npm 包版本来源：

- 发布标签去掉 `v`，例如 `v1.100.1` 对应 `1.100.1`。
- 修订标签 `v1.100.1-r3` 对应 `1.100.1-r3`。
- Rust 版本等于标签中的 `MAJOR.MINOR.PATCH`。

对应 npm 版本：

```text
正常发布：1.100.1
修订发布：1.100.1-r3
```

npm 版本不能覆盖。
已发布版本有问题时，发布新的修订号。

`1.100.1-r3` 是 prerelease 版本。
`npm install pkg@^1.100.1` 不匹配该版本。
需要修订版时，使用 `@latest` 或精确版本，例如 `@1.100.1-r3`。
修订版发布后，`latest` 指向该修订版。

## 5. 准备三个平台资产

构建脚本读取 `dist/` 中的 Release 资产。

需要以下文件：

```text
dist/rust-portable-v1.100.0-r3-windows-x64.zip
dist/rust-portable-v1.100.0-r3-linux-x64.tar.gz
dist/rust-portable-v1.100.0-r3-linux-arm64.tar.gz
dist/SHA256SUMS
dist/SHA256SUMS.linux-x64
dist/SHA256SUMS.linux-arm64
```

正常流程：

1. 运行 Release 工作流。
2. 下载三个资产和校验和。
3. 放入 `dist/`。

本地构建：

```bash
# Windows 包在 Windows 上构建
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-windows.ps1 -Version 1.100.1 -Revision r3

# Linux 包
bash scripts/build-linux.sh --version 1.100.1 --revision r3 --arch x64
bash scripts/build-linux.sh --version 1.100.1 --revision r3 --arch arm64
```

`build-linux.sh` 会自动调用 `prepare-linux.sh` 下载组件。

校验资产：

```bash
cd dist
sha256sum -c SHA256SUMS --ignore-missing
sha256sum -c SHA256SUMS.linux-x64 --ignore-missing
sha256sum -c SHA256SUMS.linux-arm64 --ignore-missing
```

## 6. 生成 npm 包

构建全部平台：

```bash
NPM_SCOPE=ihason node scripts/npm/build.mjs --release-version 1.100.1
```

修订发布使用完整发布版本：

```bash
NPM_SCOPE=ihason node scripts/npm/build.mjs --release-version 1.100.1-r3
```

`--release-version` 必填。值等于标签去掉 `v`。

只构建一个平台（用于调试）：

```bash
NPM_SCOPE=ihason node scripts/npm/build.mjs --release-version 1.100.1-r3 --platform linux-arm64
```

指定资产目录：

```bash
NPM_SCOPE=ihason node scripts/npm/build.mjs --release-version 1.100.1-r3 --dist-dir dist
```

指定分片大小：

```bash
NPM_SCOPE=ihason NPM_CHUNK_MB=50 node scripts/npm/build.mjs --release-version 1.100.1-r3
```

输出目录：

```text
build/npm/
├─ meta/
├─ win32-x64/
│  ├─ chunk-01/ ... chunk-06/
│  └─ platform/
├─ linux-x64/
│  ├─ chunk-01/ ... chunk-02/
│  └─ platform/
└─ linux-arm64/
   ├─ chunk-01/ ... chunk-02/
   └─ platform/
```

构建脚本执行以下动作：

1. 从 `--release-version` 读取版本信息。
2. 检查三个资产存在。
3. 读取对应的校验和文件。
4. 按 100 MiB 切分资产。
5. 校验完整资产的 SHA256。
6. 写入分片包和平台包。
7. 写入入口包。

构建失败时不会留下不完整的输出目录。

## 7. 检查生成结果

入口包：

```bash
cat build/npm/meta/package.json
```

确认：

- `bin` 包含 `rust-portable`。
- `optionalDependencies` 包含三个平台包。
- 版本等于 npm 版本。

平台包：

```bash
cat build/npm/linux-arm64/platform/archive.json
cat build/npm/linux-arm64/platform/package.json
```

确认：

- `platform` 正确。
- `type` 为 `tar.gz` 或 `zip`。
- `bundleVersion`、`releaseVersion` 和 `bundleRevision` 正确。
- `sha256` 与 Release 资产一致。
- `dependencies` 列出的分片包存在。

入口包包含：

```text
cli.js
package.json
README.md
```

平台包包含：

```text
archive.json
extract.js
setup.js
install.js
package.json
README.md
```

## 8. 试运行

```bash
node scripts/npm/publish.mjs --dry-run
```

试运行不登录 npm，也不写入 registry。
试运行会检查：

- 入口包是否存在。
- 三个平台包是否都已构建。
- 平台包依赖的分片是否都存在。

只构建了一个平台时：

```bash
node scripts/npm/publish.mjs --dry-run --allow-partial
```

`--allow-partial` 只用于调试。
正式发布不要使用。

## 9. 正式发布

### 9.1 本地发布

```bash
node scripts/npm/publish.mjs
```

发布顺序：

1. 全部分片包。
2. 全部平台包。
3. 入口包。

已经发布的版本会跳过。
使用修订号发布新版本。
修订版本发布后，`publish.mjs` 自动追加 `r<N>` dist-tag。

可选 provenance：

```bash
NPM_PROVENANCE=1 node scripts/npm/publish.mjs
```

### 9.2 用 GitHub Actions 发布

npm 发布作业在 Release 工作流中。
工作流文件：`.github/workflows/release.yml`。
作业名：`publish-npm`。

工作流使用 npm Trusted Publishing。
工作流不保存 npm token。
GitHub OIDC 提供短时凭证。
provenance 自动生成。

要求：

- npm CLI 11.21.0 或更新版本。
- Node.js 22.14.0 或更新版本。
- GitHub 托管运行器。
- 仓库和包都是公开的。
- 作业有 `id-token: write` 权限。

每个包都要配置 Trusted Publisher：

1. 打开 npm 包设置。
2. 找到 Trusted Publisher。
3. 选择 GitHub Actions。
4. 填写组织或用户：`HasonHuang`。
5. 填写仓库：`rust-portable`。
6. 填写工作流文件名：`release.yml`。
7. 填写 Environment name：`npm`。
8. 在 Allowed actions 中选择 `npm publish`。
   修订发布还要允许 `npm dist-tag`。`publish.mjs` 会自动追加 `r<N>` 标签。
   默认只允许 `npm stage publish`。
9. 保存。

`npm` 环境可以添加审批规则。
审批规则要求发布前人工确认。
如果 npm 配置的 Environment name 为空，删除工作流中的 `environment: npm`。

本项目约 14 个包，全部需要配置：

```text
@ihason/rust-portable
@ihason/rust-portable-win32-x64
@ihason/rust-portable-linux-x64
@ihason/rust-portable-linux-arm64
@ihason/rust-portable-<platform>-chunk-NN
```

注意：

- Trusted Publisher 只能给已存在的包配置。
- 新包必须先发布一次。第一次发布使用本地 `npm login`，或使用临时 token。
- 新建的 Trusted Publisher 配置必须在 2 天内完成第一次成功发布。否则配置过期。
- 配置不能修改。需要删除后重建。

首次发布新包的流程：

1. 在本地登录 npm。
2. 构建并发布一次。

```bash
npm login
NPM_SCOPE=ihason node scripts/npm/build.mjs --release-version 1.100.1
node scripts/npm/publish.mjs
```

3. 给全部包配置 Trusted Publisher。
4. 删除临时 token。不要保留长期 token。

启用自动发布：

1. 给全部包配置 Trusted Publisher。
2. 新增仓库变量 `NPM_AUTO_PUBLISH=true`。
3. 发布新 Release。

发布已有 Release 的 npm 包：

1. 打开 Actions → Release。
2. 点击 Run workflow。
3. 设置 `npm_only=true`。
4. 设置 `tag`，例如 `v1.100.1`。
5. 运行。

`npm_only` 模式执行以下动作：

- 跳过构建和 GitHub Release 发布。
- 使用默认分支的最新 npm 脚本。
- 从标签解析版本。
- 下载该 Release 的资产。
- 使用 Trusted Publishing 发布 npm 包。

其他输入在 `npm_only` 模式下忽略。
`dry_run=true` 不能与 `npm_only=true` 同时使用。

`publish-npm` 作业在 GitHub Release 发布后运行。
草稿 Release 不运行。
dry run 不运行。

失败重试：

1. 打开失败的 Release 运行。
2. 点击 Re-run failed jobs。
3. 只重跑失败的作业。

已发布的包会跳过。
npm 版本不能覆盖。

## 10. 验证发布

### 10.1 检查入口包

```bash
npm view @ihason/rust-portable@1.100.0-r3 optionalDependencies
npm view @ihason/rust-portable@1.100.0-r3 bin
```

### 10.2 检查平台包和分片

```bash
npm view @ihason/rust-portable-linux-arm64@1.100.0-r3 dependencies
npm view @ihason/rust-portable-linux-arm64-chunk-01@1.100.0-r3 version
```

三个平台包都必须存在：

```text
@ihason/rust-portable-win32-x64
@ihason/rust-portable-linux-x64
@ihason/rust-portable-linux-arm64
```

### 10.3 Windows 干净安装

在干净的 Windows x64 环境运行：

```powershell
npx --yes @ihason/rust-portable@1.100.0-r3 setup --dir C:\rp-test --non-interactive
```

检查：

```powershell
C:\rp-test\windows\doctor.bat
```

### 10.4 Linux 干净安装

在干净的 Linux x64 或 arm64 环境运行：

```bash
npx --yes @ihason/rust-portable@1.100.0-r3 setup \
  --non-interactive --user --prefix /tmp/rp-test --install-deps
```

检查：

```bash
/tmp/rp-test/share/rust-portable/doctor.sh
```

测试后卸载：

```bash
/tmp/rp-test/share/rust-portable/uninstall.sh --yes
```

### 10.5 检查 npm install 路径

```bash
mkdir /tmp/rp-npm-install
cd /tmp/rp-npm-install
npm install @ihason/rust-portable@1.100.0-r3
test -f rust-portable/linux/install.sh
```

Linux 上还需要运行：

```bash
bash rust-portable/linux/install.sh
```

## 11. 修订版发布

同一 Rust 版本重新打包时：

1. 不修改 Rust 版本。
2. 使用新的修订标签，例如 `v1.100.1-r4`。
3. 构建三个平台资产。
4. 生成 npm 包：

   ```bash
   NPM_SCOPE=ihason node scripts/npm/build.mjs --release-version 1.100.1-r4
   ```

5. 发布：

   ```bash
   node scripts/npm/publish.mjs
   ```

已发布的 npm 版本不能覆盖。
不要复用旧的修订号。

## 12. 常见问题

### 12.1 缺少资产

错误：

```text
[build-npm] missing release asset: dist/rust-portable-v1.100.0-r3-linux-arm64.tar.gz
```

处理：

1. 构建对应平台资产。
2. 放入 `dist/`。
3. 确认校验和文件存在。

### 12.2 SHA256 不匹配

错误：

```text
[build-npm] SHA256 mismatch for rust-portable-v1.100.0-r3-linux-arm64.tar.gz
```

原因：

- 资产被替换。
- 校验和文件来自旧资产。
- 修订号不匹配。

处理：

1. 重新生成校验和。
2. 重新运行构建脚本。

### 12.3 只构建了一个平台

错误：

```text
[publish-npm] @ihason/rust-portable-linux-x64 is missing.
```

处理：

```bash
NPM_SCOPE=ihason node scripts/npm/build.mjs --release-version 1.100.1-r3
```

不要用 `--allow-partial` 正式发布。

### 12.4 npm 登录失败

```bash
npm login
npm whoami
```

CI 使用 `NODE_AUTH_TOKEN`。

### 12.5 发布被 registry 拒绝

可能原因：

- 版本已存在。
- scope 没有发布权限。
- 分片包超过 registry 限制。

处理：

- 使用新的修订号。
- 检查 npm 组织和 scope 权限。
- 减小 `NPM_CHUNK_MB`。

### 12.6 npm 11 不运行 postinstall

npm 11 可能要求审批安装脚本。
用户可以改用：

```bash
npx @ihason/rust-portable setup
```

或手工运行平台包的 `setup.js`。

### 12.7 发布后查询返回 404

npm registry 有复制延迟。
`npm view` 可能暂时返回 404。

处理：

1. 等待 1 到 5 分钟。
2. 重新运行验证命令。
3. 工作流会自动重试验证 20 次。

不要因为 404 立即重复发布。
npm 版本不能覆盖。

## 13. 检查清单

发布前：

- [ ] 发布标签正确。
- [ ] `node scripts/version.mjs check --tag v1.100.1` 通过。
- [ ] 三个平台资产在 `dist/`。
- [ ] 三个校验和文件在 `dist/`。
- [ ] `NPM_SCOPE` 正确。
- [ ] `build/npm` 已生成。
- [ ] 入口包包含三个平台包。
- [ ] 平台包包含正确分片。
- [ ] `node scripts/npm/publish.mjs --dry-run` 通过。
- [ ] 使用 Actions 时，全部包已配置 Trusted Publisher。
- [ ] Trusted Publisher 的工作流文件名为 `release.yml`。
- [ ] `NPM_AUTO_PUBLISH` 变量符合预期。
- [ ] 新包已完成第一次发布。

发布后：

- [ ] `npm view` 能看到三个平台包。
- [ ] Windows 干净安装通过。
- [ ] Linux x64 干净安装通过。
- [ ] Linux arm64 干净安装通过。
- [ ] `npm install` 解压路径通过。
- [ ] 卸载通过。

## 14. 快速命令

### 14.1 正常发布

```bash
export NPM_SCOPE=ihason
node scripts/npm/build.mjs --release-version 1.100.1
node scripts/npm/publish.mjs --dry-run
node scripts/npm/publish.mjs
```

### 14.2 修订发布

```bash
export NPM_SCOPE=ihason
node scripts/npm/build.mjs --release-version 1.100.1-r4
node scripts/npm/publish.mjs --dry-run
node scripts/npm/publish.mjs
```

`publish.mjs` 自动追加 `r4` dist-tag。

### 14.3 发布后验证

```bash
npm view @ihason/rust-portable@1.100.0-r4 optionalDependencies
npm view @ihason/rust-portable-linux-arm64@1.100.0-r4 dependencies
npx --yes @ihason/rust-portable@1.100.0-r4 setup --help
```

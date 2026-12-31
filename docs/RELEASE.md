# 发布与验收

本页用于维护者在本机构建、检查和打包。脚本不会新建远端仓库、自动推送、向 Apple 提交公证或修改客户端配置。

## 复现

```sh
./scripts/test.sh
./build.sh --universal
./scripts/test.sh --bundle-only dist/1.0.0-rc.2-universal/TraceAlong.app
python3 scripts/preview.py
python3 scripts/package.py
```

打包输出在 `release/1.0.0-rc.2/`，包含干净源码、使用本机签名的验证包、离线演练、发布说明和 SHA-256 校验文件。相同版本的输出目录若已存在，打包会停止，请保留旧交付后另选目录。校验可在输出目录中执行 `shasum -a 256 -c SHA256SUMS`。校验值用于检查内容一致性，不能替代可信的发布身份。

## 自动验证范围

- `AgentFlow.swift` 和 `first_run.py` 用独立临时目录检查首次接入、两端接续、目录授权、进展和成果留版、暂停和清理。设置 `TA_CHECK_CODEX=1` 时使用本机 Codex CLI 读取隔离的模拟配置，无需模型调用。
- `StoreTests.swift` 用合成文件检查副本、版本、回滚和损坏保护。`Advanced.swift` 覆盖引用、移除、重开、监视、备份上限、授权、迁移和分工。
- `Exercise.swift` 对三批真实格式的虚构 Office 文件逐一核对。`BridgeTest.sh` 加载真实网页并用临时应用验证交互。文件选择器被替换为临时测试夹具，不接入真实业务。
- `protocol.py` 启动多个 stdio 进程，覆盖并发写入、读取、错误处理和撤销。仅测试链路包含 `TA_FIXTURE` 编译条件。对最终应用执行 `--bundle-only` 时，使用独立临时用户根目录和实际发行组件。
- 可选的两端交叉测试只依赖测试方自行准备的 SDK 目录。令 `TA_SDK_DIR` 指向含 `node_modules/@modelcontextprotocol/sdk` 和含 Python mcp 包的 `.venv` 的测试目录，然后重复以上测试。开发环境验证的版本为 TypeScript SDK 1.32.3、Python SDK 1.30.0。相关运行环境不随包分发。
- 打包脚本按文件清单收集，核对链接、路径、Office 压缩包成员和常见密钥标记。人工另查文字、图片、授权、可用性和包内资源。自动筛查通过不等于已排除全部隐私或权利风险。

## 正式对外发布前

1. 确认所有源码、演示文件、图标、图片与署名的授权。公开仓库从已复核的源码包起步，避免上传整个开发目录或旧历史。复核 Git 提交署名、邮箱、标签和许可证。
2. 设置有效的私密漏洞反馈渠道。准备中文与英文说明，校验所有文件链接。问题模板只收脱敏的最小复现。
3. 源码发布和原生安装包分发是两个决定。本机 ad hoc 包请留在验证环境。对外 Mac 二进制使用团队自己的 Developer ID Application 签名、时间戳与 hardened runtime；`SIGN_IDENTITY` 可为构建指定证书。此步骤会联系 Apple 时间戳服务，仅在具备明确授权时执行。
4. 参照 [Developer ID](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) 与 [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) 完成公证、装订和验证。提交公证会把应用交给 Apple。请在获准后单独进行，凭据保存在受信任的密钥管理位置。
5. 对**装订后的最终文件**重新压缩并重新生成校验值。以干净账号测试带有下载属性的安装包、首次启动、演练、选件、恢复、MCP 调用与撤权。没有实测的系统和处理器不要标为已通过。
6. 本地 `scripts/package.py` 只接受本机临时签名构建，避免误把公证前的文件当成对外安装包。正式发布使用人工复核过的独立资产清单。不要让用户关闭 Gatekeeper 或移除系统隔离保护。

## 退出与回退

停止发布时说明受影响版本和恢复方式。不要删除用户资料。在更新前使用[存储与迁移说明](STORAGE.md)中的备份步骤。旧版与新版资料分开；早期版本不能直接打开新版资料。

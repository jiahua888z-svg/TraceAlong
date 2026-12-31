# 隐私与数据边界 · Privacy

TraceAlong 使用本机文件和系统 WebView。应用不要求注册，不提供模型网关，不收集遥测，不上传项目，不监听网络端口，不扫描你的聊天、通讯录或浏览器历史。

## 什么会落盘

新库在 `~/Library/Application Support/TraceAlongSpace`。包括事项、标题、记录、版本、文件名、内容指纹、资料卡、授权摘要、协作声明、回执和所选文件副本。启用原件保护时会额外记录本机原件位置。默认使用当前系统用户的私有目录，文件没有额外加密。你手动选择的同步文件夹可能由系统或第三方服务同步。

## 哪些资料会离开本机

- 本地应用不主动将资料传往外部。系统选择器和剪贴板、外部存储位置、客户端本身及其模型连接由各自的软件控制。
- 可以通过「我的 agent」启用长期入口，或在例外事项内单独授权。普通新工作由创建时已经启用且选择参与的长期入口共享；旧事项需单独同意。手工输入的备注、知识内容和模型结果可能包含私人信息，请自行核查。
- 长期连接的密钥保留在本机用户私有目录，客户端使用可执行路径和独立编号。旧的单项入口仍需在对应配置中妥善保存密钥。应用不是系统级隔离机制，不要让其他不受信任的程序读取入口或运行本机专用命令。
- 只有选择了资料目录才按任务检索。获准的 agent 可能收到资料的相对路径、文本片段和通用偏好。选择工作稿目录后，会提供对应工作目录的绝对路径，其中可能包含本机用户目录名称。客户端可能将这些内容发送给外部模型。若不希望透露路径，请不要启用工作稿目录。
- 接入过程只在本人确认后写入列出的配置或技能文件。暂停后入口停止读写。可在应用内解除仍与安装时一致的客户端文件改动。专用入口与外部客户端原有权限分开生效。
- 读写接口不提供磁盘原件和历史副本下载。除非明确额外授权，不通过批次清单返回文件名。手动填写的自由文本、协作分工中的相对文件名和 agent 别名可能包含敏感内容，请自行审阅。协作检查只依赖参与方主动声明。
- 手动交接摘要默认展示标题、期间、共享进展、共享摘要和留存概况。私人备注、已隐藏的进展、版本说明和文件名不自动带入。手动附上文件名时请再次检查。复制不会自动发送。
- 撤权在之后的调用中生效。无法让已收到资料的客户端、外部模型、历史导出包或剪贴板自动忘记已有内容。
- 导入的资料卡与历史记录默认不共享，内容不自动执行。应用边界不能限制同一系统账号下其他有独立文件读取权限的程序。

请使用合成数据报告问题。不得在公共渠道提交真实工作文件、原始日志、账户信息、完整配置或密钥。

## English summary

The app keeps a local index and byte copies in the current user's application support folder. The optional watcher records only explicitly selected paths. The app has no built-in telemetry, model service, cloud sync or network listener. Local data and exports have no additional encryption. Operating system backups, clipboard sync, other local apps and connected model providers are outside this boundary. A client can retain or transmit data it is allowed to read. Revoking a token blocks later calls through this interface, not previously delivered data. Never send real documents or tokens to public support channels.

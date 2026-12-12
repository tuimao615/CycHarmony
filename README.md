# 次元城动画 · 鸿蒙版（ArkTS / Stage）

Android 原版（`com.ynwtandroid.fork.xl`）的鸿蒙重写版：纯 ArkTS + ArkUI，不依赖 Android 兼容层。
播放走系统 `AVPlayer`，失败时自动切到 ArkWeb + hls.js 的兼容模式。

---

## 1. 环境要求

| 项 | 要求 |
|---|---|
| DevEco Studio | 5.0 及以上（本工程在 26.0.1 上验证） |
| SDK | 编译 API 26，兼容 API 12（`5.0.0(12)`） |
| 手机 | HarmonyOS 5.x / 6.x / 7.x |
| 工程路径 | **纯英文、无空格** |

### 关于路径（很重要）

hvigor 不接受中文路径，检测到中文会直接报 `Invalid project path` 并中断构建。所以**克隆时就要挑好位置**，不要事后挪：

- Windows：`D:\Projects\CycHarmony`
- macOS：`~/Projects/CycHarmony`

注意放在桌面、文档这类目录下通常也会失败，因为完整路径里带着中文用户名（如 `C:\Users\张三\Desktop\...`）。

---

## 2. 获取代码

```bash
git clone https://github.com/tuimao615/CycHarmony.git CycHarmony
cd CycHarmony
```

> 这是私有仓库，需要仓库所有者先把你的 GitHub 账号加为协作者（Settings → Collaborators），你才能 clone。没有权限时可以直接让对方打包 ZIP 给你，解压到纯英文路径即可。

**本仓库不含任何签名文件**：`.gitignore` 已排除 `.p12` / `.cer` / `.p7b` 等证书，`build-profile.json5` 里的 `signingConfigs` 也是空的。签名需要你自己用自己的华为账号生成，见第 4 节。

---

## 3. 在 DevEco Studio 中打开

1. `File → Open`，选中**工程根目录**（即同时含 `build-profile.json5`、`oh-package.json5` 的那一层，不要选到 `entry` 子目录）；
2. 首次打开会 Sync，自动下载 ohpm 依赖，等进度条走完；
3. 如果提示缺少 SDK，按提示安装 API 26 对应的 SDK 后再 Sync 一次。

---

## 4. 生成你自己的签名

1. DevEco Studio 右上角登录**华为账号**（需已实名）；
2. `File → Project Structure → Project → Signing Configs`；
3. 勾选 **Automatically generate signature**，等它自动创建调试证书和 Profile。

这一步会改 `build-profile.json5`，属于你的本机配置。**请不要把这个改动提交回仓库**，否则会把别人的签名信息覆盖掉。

手机需要登录同一个华为账号，否则安装时会校验失败。

---

## 5. 构建

### 图形界面

`Build → Build Hap(s)/APP(s) → Build Hap(s)`，或者直接点 `Run 'entry'`（会自动完成构建、签名、安装、启动）。

### 命令行

需要三个环境变量，下面的路径按你自己的安装位置替换。Windows 用 DevEco 默认安装位置举例：

```powershell
$env:JAVA_HOME = "C:\Program Files\Huawei\DevEco Studio\jbr"
$env:DEVECO_SDK_HOME = "C:\Program Files\Huawei\DevEco Studio\sdk"
$env:Path = "$env:JAVA_HOME\bin;C:\Program Files\Huawei\DevEco Studio\tools\node;$env:Path"

& "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat" assembleHap `
  --mode module -p product=default -p buildMode=debug --no-daemon
```

macOS：

```bash
export JAVA_HOME="/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home"
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export PATH="$JAVA_HOME/bin:/Applications/DevEco-Studio.app/Contents/tools/node/bin:$PATH"

"/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw" assembleHap \
  --mode module -p product=default -p buildMode=debug --no-daemon
```

> 找不到安装目录时：Windows 用 `where hvigorw`，macOS 用 `which hvigorw`；也可以直接在 DevEco 里看 `Settings → Build, Execution, Deployment → Hvigor` 显示的路径。

产物在 `entry/build/default/outputs/default/` 下：

| 情况 | 产物 |
|---|---|
| 已配置签名（第 4 节） | `entry-default-signed.hap` |
| 未配置签名 | `entry-default-unsigned.hap`（不能直接装到手机） |

---

## 6. 装到自己的鸿蒙手机

### 手机端准备

1. `设置 → 关于本机`，连续点击**版本号** 7 次，开启开发者模式；
2. `设置 → 系统和更新 → 开发人员选项`，打开 **USB 调试**；
3. 部分机型还需要打开 **“仅充电”模式下允许 ADB 调试**（有的系统叫“允许调试”）。

### 用 DevEco 安装（推荐）

1. USB 连接电脑，手机弹出的授权窗口选**允许**，建议勾选“始终允许”；
2. 如果只弹出充电提示，下拉通知栏把 USB 连接方式改成**传输文件**；
3. DevEco 右上角设备下拉框里出现你的机型后，点 `Run 'entry'`，装完自动启动。

### 用命令行安装

```bash
# 先确认设备已识别，正常会列出设备序列号
hdc list targets

# 安装（-r 表示覆盖安装）
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
```

`hdc` 在 DevEco 安装目录里：

- Windows：`<DevEco 安装目录>\sdk\default\openharmony\toolchains\hdc.exe`
- macOS：`/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc`

国内机型如果 `hdc list targets` 输出 `unauthorized`，说明手机上还没点“允许”，重新插拔一次再点确认。

---

## 7. 目录结构

```
CycHarmony/
├── AppScope/app.json5                  bundleName = top.cycdm.cycapp
├── build-profile.json5                 模块与签名配置（签名留空）
├── oh-package.json5                    根依赖
├── .gitignore                          Git 忽略规则
├── README.md
├── THIRD_PARTY_NOTICES.md
└── entry/
    ├── build-profile.json5
    ├── oh-package.json5
    └── src/main/
        ├── module.json5                权限：INTERNET
        ├── resources/
        │   ├── base/media/             图标（app_icon / ic_* / bili_*）
        │   ├── base/element/           颜色 / 字符串
        │   ├── rawfile/                player.html + hls.min.js（兼容播放）
        │   └── profile/main_pages.json 页面路由表
        └── ets/
            ├── entryability/EntryAbility.ets   入口
            ├── common/
            │   ├── Api.ets             接口层（唯一出网口，含 token 管理）
            │   ├── PlayerLauncher.ets  播放器跳转入口（router.pushUrl）
            │   ├── Theme.ets           配色（#121212 / #EC5C64）
            │   └── Utils.ets           时间/热度/星期/封面占位
            ├── model/Types.ets         数据结构，对齐后端 snake_case
            ├── components/
            │   ├── CommonViews.ets     封面卡（含评分角标）/ 标题 / 加载 / 空 / 错误 / 顶栏
            │   ├── HomeTab.ets         主页（轮播/继续观看/季度新番/推荐分组）
            │   ├── CategoryTab.ets     分类
            │   ├── RankTab.ets         排行榜
            │   ├── ScheduleTab.ets     周表
            │   ├── ProfileTab.ets      我的
            │   └── PlayerView.ets      播放器 + 详情信息面板 + 弹幕 + 兼容模式
            └── pages/
                ├── Index.ets           五页签容器
                ├── PlayerPage.ets      播放/详情页
                ├── SearchPage.ets
                ├── FeedPage.ets        专题 / 排行 / 分区列表
                ├── LoginPage.ets / RegisterPage.ets
                ├── HistoryPage.ets / FavoritesPage.ets
                ├── SettingsPage.ets
                └── NoticePage.ets / TopicListPage.ets / DownloadPage.ets
```

---

## 8. 接口对接

- Base：`https://mapi.cycback.org`
- 默认带 `app_name=cyc_android`、`X-App-Name: cyc_android`
- **首页轮播**单独用 `app_name=cyc_web`（`Api.adverts` 内处理），与网页版轮播一致（3 张超清大海报）
- 登录后带 `Authorization`（**后端返回的 token 本身已含 `Bearer ` 前缀**，代码里做了归一化）
- Token / 用户 / 设置存 `preferences`（`cyc_store`）

| 页面 | 接口 |
|---|---|
| 主页 | `/index/recommend`、`/app/adverts?position=banner`（cyc_web）、`/topics`、`/user/histories` |
| 分类 | `/video-zones`、`/videos?zone_id=&page=&page_size=&year=&tag=&order_by=` |
| 排行榜 | `/ranks`、`/ranks/{id}/videos` |
| 周表 | `/index/weekday` |
| 详情 | `/videos/{id}`、`/videos/{id}/sections`、`/videos/{id}/recommendations` |
| 播放 | `/v2/sections/{id}/play-url`（需登录）→ `{name,url}` |
| 弹幕 | `GET /sections/{id}/danmaku`（返回字段是 `items`；网页端按 5 分钟一段传 `segment_index`，不带该参数后端直接返回全量）、`POST /danmaku {section_id,content,time_point,mode,color}` |
| 搜索 | `/videos/search`、`/videos/search/hot`、`/videos/search/suggest` |
| 账号 | `/auth/login`、`/auth/send-code`、`/v2/auth/register`、`/user/me` |
| 历史 | `GET /user/histories`、`POST /v2/user/histories/report`、`POST /user/histories/batch-delete {video_ids,all}` |
| 收藏 | `GET /user/favorites`、`POST /user/favorites {video_id,category}`、`DELETE /user/favorites/{id}` |

### 容易踩的坑（已验证）

- **弹幕接口返回的是 `items` 不是 `list`**（按 list 解析会永远是空数组）。
- **弹幕 `mode` 只有 `normal / top / bottom` 三种**，`segment_index` 必须 ≥1（传 0 返回 400），且按 300 秒切段；不传就是全量（实测 35 条覆盖 0–1243 秒）。
- **ArkUI `@Builder` 的按值参数不会刷新**：设置面板里用 `on: boolean` 传开关状态时，点按钮状态变了但界面不变，看着像"点了没反应"。要在 Builder 内部读 `this.xxx`（见 `blkOn()/switchOn()`），才会建立状态依赖并重绘。
- **弹幕动画时钟必须按倍速推进**：`smoothTime()` 若恒按 1 秒/秒外推，2 倍速下只能靠 `timeUpdate` 回调一次性追平，观感就是"几乎不动 → 猛跳一下"的锯齿。现在用 `rateEst`（由相邻两次 `timeUpdate` 观测校准，播放器不支持变速时会自动退回 1x）外推，再叠一层 `dmTime()` 帧步长积分（单帧最多推进 50ms，剩余差值 15%/帧缓慢追平），JS 定时器偶发卡顿也不会一次性补跳。实测 2 倍速：`avgFrame≈16.6ms`（≈60fps）、单帧最大推进从 0.11s 降到 0.04s。
- **`display.getDefaultDisplaySync()` 别每帧调用**：它是跨进程调用，60 次/秒会拖慢绘制，改成进出全屏时立即查、其余每 ~0.25s 复核。
- **历史进度单位是毫秒**，`progress / duration` 都是；上报也要传毫秒。
- 收藏分类是 `want` / `watching` / `watched`，不是 doing/intend/done。
- 历史列表**没有 episode_index**，要用 `section_id` 去选集列表里反查第几集。
- 用户资料接口是 `/user/me`（`/user` 是 404）。
- 分区排序参数是 `order_by`，可用值实测为 `hits` / `score`，不传 = 最新。
- **`/app/adverts` 按 `app_name` 区分返回**：`cyc_android` 返回运营广告，`cyc_web` 返回番剧轮播（超清大海报）。
- **`POST /comments` 的返回体不含作者昵称/头像**，直接插进列表会显示「匿名」；客户端用当前登录用户回填 `user_nickname / user_avatar_url` 就行，服务端归属本来就是对的（重进页面即显示真名真头像）。回复走 `{video_id, content, parent_id}`，`parent_id` 为空表示主楼。
- **回复不会改变「评论 N」**：后端总数只统计主楼。接口没有 DELETE，测试评论会真实留在线上，别拿线上数据当草稿纸。
- **图标 SVG 别手写近似路径**：`ic_skip.svg` 原来的第二段 path 顶点算错，渲染成被切平的楔子（看着像右三角形被截断）；`ic_gear.svg` 手绘齿不对称、像一团。改成纯几何双三角形 + Material 官方齿轮 path 后正常。
- **B 站弹幕 XML 是裸 deflate 压缩**（`Content-Encoding: deflate`，且不认 `Accept-Encoding: identity`），JSON 接口不压缩。代码里先试 XML，解析出 0 条就自动退到 `x/v2/dm/web/seg.so` 的 protobuf 分段接口；那条是未压缩二进制，一次请求 6 分钟。
- **搜番剧要用 `search/all/v2`，不要用带 `wbi` 签名的 `search/type`**：后者即使自己算好 `w_rid` 也返回 0 条（反爬），前者匿名就能拿到 `media_bangumi` 分组。
- **`media_id` 不是 `season_id`**：拿 `media_id` 查 `/pgc/view/web/season` 会 `-404 啥都木有`。
- **弹弹play 必须带签名头** `base64(sha256(AppId+Timestamp+Path+AppSecret))`，其中 `Path` **不含 query** 且要 `toLowerCase()`，没凭证一律 403；AppId/AppSecret 只在 App 设置里填，不要写进仓库。403 的原因在响应头 `x-error-message` 里（`Invalid AppId` / 签名错误），现在会带进异常文案，方便直接看出是凭证问题还是网络问题。
- **外部弹幕是否拉取成功看这三处**：①弹幕换源面板对应源下面那行绿字 `哔哩哔哩 第 1 集 · 3600 条`（失败是红字并写明原因）；②弹幕设置面板顶部「来源：…」；③hilog 里 `CYC-DM` 前缀（`bili ok cid=… count=…` / `ddp fail: HTTP 403 Invalid AppId` / `bili search "标题" → N 部`）。`hdc shell hilog -x | grep CYC-DM` 就能看。
- **B 站搜索要用整名去掉季/部/副标题**：`弹珠汽水瓶里的千岁同学 第2部分` 直接搜是 0 条，去掉「第2部分」才有；`第N部分`、`第Nクール`、`～副标题～`、`(xxx)` 这类挂件都在 `baseTitle()` 里剥掉。

- **分类页筛选/排序这类"选中态"控件，一律在 Builder 内部读 state**：`textChip(label, active: boolean, onTap)` 把 `active` 按值传进去，`this.year` 变了 Text 也不会重绘，表现就是"筛选生效了但没选中框"。改成 `filterChip(label, kind, value)`，在 Builder 里直接写 `this.year === value` / `this.tag === value` 才重建。另外点已选中的筛选项必须直接 `return`，别写成 `this.year = this.year === y ? '' : y`（那是 toggle，连点会在"筛选/不筛选"之间来回跳）。
- **`/video-zones` 的 `filters.categories` 第 0 项是指示语不是标签**：内容是"分类资源不代表全部资源"，当成筛选项渲染会变成点了必空的假 chip。现在抽出来挂在分区行（TV番组/剧场番组）右侧空白处当小注，其余才算标签。

---

## 9. 播放

真实片源是 **CMAF/fMP4 的 HLS**：`#EXT-X-MAP` + `EXT-X-BYTERANGE`，分片文件后缀是 `.pdf`、Content-Type 是 `application/pdf`，CDN 支持 Range 且 `Access-Control-Allow-Origin: *`。

所以做了两层：

1. **系统播放器**：`AVPlayer.url = m3u8`，`XComponent(SURFACE)` 显示，Canvas 叠弹幕；
2. **兼容模式**：AVPlayer 报错时自动切 `Web` 组件加载 `resources/rawfile/player.html`，用内置 `hls.min.js` 播放；也可手动在控制条点「兼容播放」切换。

进度上报：每 15 秒一次 + 切集/退出时一次。进度条支持点击/拖动 seek（拖动中暂停 `timeUpdate` 回写）。

**左右滑动快进快退**：竖屏播放区和全屏里，手指左右滑动即可 seek。换算规则是「距离 + 速度」——横向滑满一屏 ≈ 片长的 6%（60~180 秒），手速越快倍率越高（最高 2.5 倍，倍率只增不减，手指停住时目标不会往回跳）。滑动中画面本身就在跟随跳转（约 130ms 一次 `SEEK_PREV_SYNC`），松手后用 `SEEK_CLOSEST` 精确定位，所以不用额外缩略图就是所见即所得的预览。视频区中间会显示目标时间 + 「快进/快退 N 秒」，底部有一条目标位置进度条。**全屏锁定时不响应**，竖屏进度条上起手也不会误触发。

---

## 10. 功能清单

**已实现**：

- 主页：轮播（超清大海报 + 番剧标题/简介，对齐网页版）、继续观看、季度新番、推荐分组、下拉刷新
- 卡片：封面 + **BGM 评分角标**
- 详情：线路 / 选集 / 收藏 / 推荐 / 续播 / **评分卡片（BGM 评分 + 热度 + 更新）** / **番剧信息区（首播/更新/地区/语言/版本/集数/监督/声优/编剧）** / 别名
- 播放：HLS / 弹幕 / 倍速 / 选集 / 跳片头 / 横屏 / 记忆进度 / 进度条拖动 / 左右滑动快进快退（带目标时间提示，全屏锁定时禁用）
- 全屏顶栏：返回 / 片名 / **当前正在播放的集（第01集）** / 跳过片头 / 倍速 / 时钟
- 弹幕（对齐官网页端 ArtPlayer danmuku 插件）：滚动 / 顶部 / 底部三种模式、B 站风格半粗字 + 黑色细描边、速度五档（极慢 10s…极快 1s）、防止重叠、同步视频速度、显示区域（全屏 / 3/4 / 半屏 / 1/4）、字号、不透明度、屏蔽滚动 / 顶部 / 底部 / 彩色，设置全部落盘；发弹幕支持三种模式与官网页端 5 色调色板（100 字上限）
- 评论：列表每条一张独立卡片（圆角、细描边、14 号正文 + 22 行高），头像 / 昵称 / 时间 / 楼层时间 + 点赞态；**无头像时用昵称首字生成彩色初始头像**（同一昵称底色固定，头像加载失败也自动露出首字），楼中楼回复渲染成卡内的浅色子框
- 弹幕换源：详情页那颗按钮（原来的「换源」）现在是**弹幕来源选择**——本站弹幕 / 哔哩哔哩 / 弹弹play 三选一，B 站免登录、首次按番剧名自动匹配（可粘贴 `ep/ss` 链接手动绑），整季 cid 缓存后换集自动跟；对不上时面板里可 ± 微调「对应 B 站第几集」。任一外部源失败都回落本站弹幕并**把原因写在面板里**（例：`弹弹play 拉取失败（HTTP 403 Invalid AppId），已用本站`），成功则是绿字 `哔哩哔哩 第 1 集 · 3600 条`；弹幕设置面板顶部同样显示来源与条数
- 弹幕来源自检：设置页「外部弹幕 · 弹弹play」下面有「测试连接」，会真打一次 `search/episodes` 并回一句人话（`凭证可用（测试搜索命中 N 部）` / `凭证无效：弹弹play 不认这个 AppId` / `签名校验失败` / `连不上弹弹play`）。命令行等价物是 `scripts/ddp-check.js`

- 播放线路：原来的「换源」能力没丢，挪到「选集」那一行的「线路 · XX ›」入口

- 发表评论：列表顶部输入框（`POST /comments`，正文上限 1000 字与网页端一致、实时字数），发送后本地插到列表首位；点某条评论的「回复」带 `parent_id` 发楼中楼、并自动滚回输入框，回复成功后重拉第一页让楼中楼出现
- 分类：分区 / 排序 / 年份 / 题材 / 无限滚动
- 排行榜：分组大标签 + 榜单行
- 周表：星期条 + 网格
- 搜索：热词 / 联想 / 分页
- 账号：登录 / 邮箱验证码注册
- 历史：按今天 / 7日内 / 更早分组、多选删除
- 追番：正在追 / 准备追 / 已追完
- 设置、公告、专题列表

**未实现**：投屏、离线下载（占位页）、赞助会员 / 支付、弹幕关键词片头识别、评论点赞 / 删除（接口未提供）、弹幕发送到外部源（只读）。

外部弹幕的接口细节、匹配模型与来源标注要求见 `docs/external-danmaku.md`；接口变动时先跑 `scripts/danmaku-check.js` 自检。

---

## 11. 调试

看日志：

```bash
hdc hilog | findstr Cyc
```

（macOS / Linux 把 `findstr` 换成 `grep`）

| 现象 | 排查 |
|---|---|
| 打开工程报 `Invalid project path` | 路径含中文，换到纯英文路径重新打开 |
| 编译报缺 SDK | 按提示安装 API 26 SDK 后重新 Sync |
| 构建出的 hap 装不上、提示签名错误 | 手机和 DevEco 登录的不是同一个华为账号，或没做第 4 节的自动签名 |
| `hdc list targets` 显示 `unauthorized` | 手机上还没允许调试，重新插拔并点“允许” |
| 首页空白 | 网络 / DNS；`mapi.cycback.org` 是否可达 |
| 点播放提示登录 | `play-url` 必须登录 |
| 系统播放器黑屏 | 会自动切兼容模式；若仍黑，检查 hls.js 是否加载 |
| 弹幕不动 | 该集无弹幕或已关闭 |
| 全屏画面拉伸 | 已设 `videoScaleType=FIT`，异常请记录片源 |
| 轮播是运营广告不是番剧 | `adverts` 是否用了 `cyc_web`（见 `Api.adverts`） |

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
| 弹幕 | `/sections/{id}/danmaku`（返回字段是 `items`） |
| 搜索 | `/videos/search`、`/videos/search/hot`、`/videos/search/suggest` |
| 账号 | `/auth/login`、`/auth/send-code`、`/v2/auth/register`、`/user/me` |
| 历史 | `GET /user/histories`、`POST /v2/user/histories/report`、`POST /user/histories/batch-delete {video_ids,all}` |
| 收藏 | `GET /user/favorites`、`POST /user/favorites {video_id,category}`、`DELETE /user/favorites/{id}` |

### 容易踩的坑（已验证）

- **弹幕接口返回的是 `items` 不是 `list`**（按 list 解析会永远是空数组）。
- **历史进度单位是毫秒**，`progress / duration` 都是；上报也要传毫秒。
- 收藏分类是 `want` / `watching` / `watched`，不是 doing/intend/done。
- 历史列表**没有 episode_index**，要用 `section_id` 去选集列表里反查第几集。
- 用户资料接口是 `/user/me`（`/user` 是 404）。
- 分区排序参数是 `order_by`，可用值实测为 `hits` / `score`，不传 = 最新。
- **`/app/adverts` 按 `app_name` 区分返回**：`cyc_android` 返回运营广告，`cyc_web` 返回番剧轮播（超清大海报）。

---

## 9. 播放

真实片源是 **CMAF/fMP4 的 HLS**：`#EXT-X-MAP` + `EXT-X-BYTERANGE`，分片文件后缀是 `.pdf`、Content-Type 是 `application/pdf`，CDN 支持 Range 且 `Access-Control-Allow-Origin: *`。

所以做了两层：

1. **系统播放器**：`AVPlayer.url = m3u8`，`XComponent(SURFACE)` 显示，Canvas 叠弹幕；
2. **兼容模式**：AVPlayer 报错时自动切 `Web` 组件加载 `resources/rawfile/player.html`，用内置 `hls.min.js` 播放；也可手动在控制条点「兼容播放」切换。

进度上报：每 15 秒一次 + 切集/退出时一次。进度条支持点击/拖动 seek（拖动中暂停 `timeUpdate` 回写）。

---

## 10. 功能清单

**已实现**：

- 主页：轮播（超清大海报 + 番剧标题/简介，对齐网页版）、继续观看、季度新番、推荐分组、下拉刷新
- 卡片：封面 + **BGM 评分角标**
- 详情：线路 / 选集 / 收藏 / 推荐 / 续播 / **评分卡片（BGM 评分 + 热度 + 更新）** / **番剧信息区（首播/更新/地区/语言/版本/集数/监督/声优/编剧）** / 别名
- 播放：HLS / 弹幕 / 倍速 / 选集 / 跳片头 / 横屏 / 记忆进度 / 进度条拖动
- 分类：分区 / 排序 / 年份 / 题材 / 无限滚动
- 排行榜：分组大标签 + 榜单行
- 周表：星期条 + 网格
- 搜索：热词 / 联想 / 分页
- 账号：登录 / 邮箱验证码注册
- 历史：按今天 / 7日内 / 更早分组、多选删除
- 追番：正在追 / 准备追 / 已追完
- 设置、公告、专题列表

**未实现**：发弹幕、评论、投屏、离线下载（占位页）、赞助会员 / 支付、弹幕关键词片头识别。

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

# 次元城动画 · 鸿蒙版（ArkTS / Stage）

Android 原版（`com.ynwtandroid.fork.xl`）的鸿蒙重写版：纯 ArkTS + ArkUI，不依赖 Android 兼容层。
播放走系统 `AVPlayer`，失败时自动切到 ArkWeb + hls.js 的兼容模式。

---

## 1. 环境要求

| 项 | 要求 |
|---|---|
| 路径 | **必须纯英文**（hvigor 拒绝中文路径，报 `Invalid project path`） |
| DevEco Studio | 5.0+（本工程用 26.0.1 验证） |
| SDK | 编译 API 26，兼容 API 12（`5.0.0(12)`） |
| 真机 | HarmonyOS 5.x / 6.x / 7.x |

> 从 GitHub 拉下来后，把整个目录放到纯英文路径（如 `D:\CycHarmony`）再打开。

---

## 2. 一键部署到 GitHub

本仓库已包含 `.gitignore`（自动忽略 `build/`、`oh_modules/`、`.hvigor/`、`.sign/`、签名文件、`*.hap` 产物等），拉下来后直接推送即可：

```bash
# 解压 / 克隆后进入工程目录
cd CycHarmony

git init
git add .
git commit -m "feat: 次元城动画 鸿蒙版"

# 首次推送到你的 GitHub 仓库
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git branch -M main
git push -u origin main
```

**注意**：`build-profile.json5` 里的 `signingConfigs` 已清空，仓库里**不含任何签名/密钥**。首次本地构建前，在 DevEco Studio 里 `Project Structure → Signing Configs` 勾选「Automatically generate signature」（需登录华为账号）即可生成你自己的 debug 签名。

---

## 3. 构建与运行

### 命令行构建

```bash
export JAVA_HOME="D:/software/DevEco Studio/jbr"
export PATH="$JAVA_HOME/bin:D:/software/DevEco Studio/tools/node:$PATH"
export DEVECO_SDK_HOME="D:/software/DevEco Studio/sdk"
"D:/software/DevEco Studio/tools/hvigor/bin/hvigorw.bat" assembleHap \
  --mode module -p product=default -p buildMode=debug --no-daemon
```

产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`。

### 装到手机

1. DevEco 打开工程 → **Project Structure → Signing Configs** → 勾选 **Automatically generate signature**；
2. 手机开启开发者模式 + USB 调试；
3. 点 **Run**（或 `hdc install` 安装签过名的 hap）。

---

## 4. 目录结构

```
CycHarmony/
├── AppScope/app.json5                  bundleName = top.cycdm.cycapp
├── build-profile.json5                 模块与签名配置（签名已清空）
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

## 5. 接口对接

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

## 6. 播放

真实片源是 **CMAF/fMP4 的 HLS**：`#EXT-X-MAP` + `EXT-X-BYTERANGE`，分片文件后缀是 `.pdf`、Content-Type 是 `application/pdf`，CDN 支持 Range 且 `Access-Control-Allow-Origin: *`。

所以做了两层：

1. **系统播放器**：`AVPlayer.url = m3u8`，`XComponent(SURFACE)` 显示，Canvas 叠弹幕；
2. **兼容模式**：AVPlayer 报错时自动切 `Web` 组件加载 `resources/rawfile/player.html`，用内置 `hls.min.js` 播放；也可手动在控制条点「兼容播放」切换。

进度上报：每 15 秒一次 + 切集/退出时一次。进度条支持点击/拖动 seek（拖动中暂停 `timeUpdate` 回写）。

---

## 7. 功能清单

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

## 8. 调试

```bash
hdc hilog | findstr Cyc
```

| 现象 | 排查 |
|---|---|
| 首页空白 | 网络 / DNS；`mapi.cycback.org` 是否可达 |
| 点播放提示登录 | `play-url` 必须登录 |
| 系统播放器黑屏 | 会自动切兼容模式；若仍黑，检查 hls.js 是否加载 |
| 弹幕不动 | 该集无弹幕或已关闭 |
| 全屏画面拉伸 | 已设 `videoScaleType=FIT`，异常请记录片源 |
| 轮播是运营广告不是番剧 | `adverts` 是否用了 `cyc_web`（见 `Api.adverts`） |

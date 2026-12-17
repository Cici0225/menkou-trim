# menkou-trim

门锁（VideoGo 7.9.9）精简定制：

- 「我的」页（RN `ModuleMyRevision`）仅保留登录按钮，删除其资源目录并重算 `fileList.json` / `bundle.json` 的 MD5；根入口也改为只渲染登录页，避免加载旧组件。
- 底栏第二项由「我的」替换为「设置」（`ModuleMySetting` / entry `setting`），图标换成齿轮 Lottie。
- 通过注入 `MenkouTweak.dylib` 在运行时 hook `-[YSTabbarTool YSTabbarViewController]` 与 `-[YSAnimatedTabbar setConfig:]`。

## 目录

- `tweak/MenkouTweak.m`：Objective-C 版源码（macOS + Xcode SDK 可编译）。
- `tweak/MenkouTweak.c`：无 SDK 头文件的纯 C 版源码（Linux 交叉编译用，zig cc `-target aarch64-ios`）。
- `patch_ipa.py`：本地注入 dylib、替换 Lottie 图标、精简 RN bundle 并重新打包 IPA 的脚本。
- `.github/workflows/build.yml`：GitHub Actions 编译 dylib 并上传 Release。

## 说明

目标 IPA 仅用于 SideStore 自签安装；修改后的 IPA 未做最终签名。

# 函吉的小日子 · Hanji Companion

**繁體中文 · [English](README.en.md)**

四隻貓的原生 macOS 桌面陪伴 App。牠們會散步、吃飯、喝水、睡覺、玩耍與互蹭；也能一起到桌面陪伴使用者。

**完全離線，不需要 ChatGPT 帳號、API 金鑰或訂閱。** 使用 Swift、SwiftUI 與 AppKit 製作。

An offline macOS desktop companion with four cats to care for, play with, and share your day. Switch freely between Traditional Chinese, English, Japanese, and Korean. No ChatGPT account, API key, or subscription required. [Read the English guide →](README.en.md)

![小家與道具列](docs/images/home.png)

## 下載與安裝

到 [Releases 下載最新版](https://github.com/stephenlin0307-dot/hanji-companion/releases/latest) 的 `HanjiCompanion-1.4.0-macOS-arm64.zip`，解壓縮後將「函吉的小日子.app」移到「應用程式」。

- 適用 **Apple Silicon Mac、macOS 13 以上**。
- 安裝於 `/Applications` 後，同一台 Mac 的其他使用者也能開啟，每個帳號各自保存進度。
- 開啟後有獨立 Dock 圖示；可在圖示的「選項」中選擇「保留在 Dock」。
- 關閉主視窗後，桌面貓仍會繼續活動；按 `⌘Q` 完全結束。
- 此下載版使用 ad-hoc 簽章，尚未經 Apple 公證，macOS 可能顯示未知開發者提示。亦可使用下方方式自行編譯。

## 語言切換

左側 Hanji 標誌下方的 **🌐 語言** 選單可切換 **繁體中文、English、日本語、한국어**；「貼心設定」裡也有相同選項。介面、道具說明、右鍵選單與選單列立即更新，不需要重開 App。

每個 macOS 使用者各自記住語言。首次開啟依系統偏好選擇支援的語言，沒有符合項目時使用英文；更新和切換都會保留進度、收藏與道具位置。Finder／Dock 顯示的 App 名稱由 macOS 語言設定決定。

## 四位小夥伴

| 中文名字 | English | 外型 |
| --- | --- | --- |
| 函吉 | Hanji | 奶油色折耳貓 |
| 柑罵 | Ganma | 深色虎斑貓 |
| 黑輪 | Olen | 黑貓 |
| 土豆 | Tudou | 修長的橘白貓 |

四隻貓使用相同的 104 格動作規格。牠們以身體動作和喵叫表達，不顯示對話泡泡或狀態徽章。

## 怎麼一起玩

- 在小家選擇個別貓咪，或按「全部到桌面」／「全部回小家」。
- 用吐司、飼料、水與滑鼠控制的逗貓棒互動；道具移到誰身邊，就由附近的貓回應。
- 已購買的道具與日常道具放在同一道具列，可直接從卡片拖到桌面或小家場景擺放。
- 毛線球會被推動並滾動；紙箱讓貓躲進去探頭；小魚抱枕能抱著翻滾；盆栽會引來咬草；小床供休息；跳台可以跳上去。
- 物品能再次拖移。「收回道具」會收起目前物品並保留收藏，吃喝完的食物與碗會自動消失。
- 透過陪伴、每日禮物與專心計時獲得遊戲內葉子幣，沒有真實付款。
- 可調整喵聲音量、減少動畫、關閉自主活動或視窗邊撒嬌。

![四貓與商店道具的互動](docs/images/shop-actions.png)

完整操作請見 [使用說明](docs/使用說明.txt)。

## 從原始碼建置

需要 Apple Silicon Mac，以及含 Swift 編譯器與 macOS SDK 的 Xcode 或 Command Line Tools。沒有第三方套件依賴。

```sh
git clone https://github.com/stephenlin0307-dot/hanji-companion.git
cd hanji-companion
zsh build.sh "$PWD/build"
open "build/函吉的小日子.app"
```

建置腳本會編譯程式、複製內建素材，並產生 ad-hoc 簽章的 App。

## 驗證

不需開啟 UI 的核心測試：

```sh
"build/函吉的小日子.app/Contents/MacOS/HanjiCompanion" --self-test
```

互動測試會開啟測試視窗，必須使用獨立存檔資料夾：

```sh
test_dir=$(mktemp -d)
"build/函吉的小日子.app/Contents/MacOS/HanjiCompanion" \
  --interaction-test --data-directory "$test_dir"
```

另外提供 `--smoke-test`、`--meal-test`、`--shop-test` 和 `--language-test`；每次都請使用新的獨立資料夾。語言測試會驗證即時更新並輸出四種語言、四個頁面、兩種視窗尺寸的預覽。詳細架構、測試與版本紀錄見 [開發說明](docs/DEVELOPMENT.txt)。

## 資料與隱私

存檔只保存在目前 macOS 帳號的 `~/Library/Application Support/HanjiCompanion/`，包含進度、偏好設定、收藏與道具位置。App 不傳送資料，也不使用任何 AI 登入資訊。

視窗邊撒嬌只查詢前景視窗的擁有者 PID 與邊界位置，不讀取標題、內容或截圖。

儲存庫與下載檔不包含使用者存檔、帳號憑證、開發測試資料或私人備份。首次開啟從 Lv.1、60 葉子幣與空收藏開始。

## 素材與授權

貓咪與道具圖像依角色參考素材製作，新增動畫由 OpenAI ImageGen 生成；相關提示詞保留於根目錄的 `*PROMPT*.json` 與 `ASSET-PROMPTS.txt`，已移除本機產生路徑。

喵叫聲改編自 Dan Crosby（Dcrosby）的 [Meow.ogg](https://commons.wikimedia.org/wiki/File:Meow.ogg)，依 [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) 提供。修改方式與完整致謝見 [Resources/CREDITS.txt](Resources/CREDITS.txt)。

程式碼及其他圖像素材目前尚未另行指定開源授權；音效依上述第三方授權提供。

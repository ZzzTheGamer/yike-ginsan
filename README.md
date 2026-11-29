# Yike (一刻)

Yike is a weekly time-blocking calendar for macOS, with a focus timer and a little Gin-san from *Gintama* who lives on your desktop. Drag across the calendar to set aside time, write down what you want to do, and start the timer when you're ready.

The app interface is currently in Simplified Chinese. The labels below match what you'll see on screen.

## Download

Download the universal ZIP for macOS 13 or later. Unzip it, move `一刻.app` to your Desktop or Applications folder, and double-click to open it. The release runs on Apple silicon and Intel Macs and uses ad hoc signing without Apple notarization. [Download the latest release](https://github.com/ZzzTheGamer/yike-ginsan/releases/latest)

## Plan your first block

1. **Pick a time.** Drag across an empty part of the weekly calendar, or click once for a 30-minute block. To let the app choose a duration between 15 and 45 minutes, select **随机时长**.
2. **Add a task.** Type what you want to do, then choose **添加到日历** to save. Drag the block to reschedule it or drag its bottom edge to change its duration. Click the block to edit its exact start and end times, even when it spans midnight.
3. **Start a focus session.** Click the saved block and choose **开始计时**. You can pause and resume the timer, or choose **标记完成** on the block to check it off directly. Completed tasks earn silver coins. In the calendar toolbar, open **… → 奖品铺** to exchange them for collectibles.

Click Gin-san to bring the calendar back, drag him to a new spot, or right-click him to hide him. To bring him back, choose **银桑 → 显示桌面银桑** in the menu bar.

## Local data

Yike stores calendar entries and focus sessions in `~/Library/Application Support/local.yike.MomentBlock/`. The desktop companion's position and your collectibles are saved in macOS user preferences.

## Build from source

On a Mac running macOS 13 or later, install the Xcode Command Line Tools with a macOS 13 or newer SDK. If you haven't installed the tools yet, run `xcode-select --install`. From the repository root, build and open the app with these commands.

```sh
./Scripts/build.zsh
open "dist/一刻.app"
```

The build script compiles both Apple silicon and Intel versions, combines them into a universal app, and applies an ad hoc signature.

Run the calendar, timer, rewards, and desktop companion regression checks with the test script.

```sh
./Scripts/test.zsh
```

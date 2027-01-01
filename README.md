# DateLyrics 🎵
### Song lyrics in the Lock Screen date view!

DateLyrics puts the lyrics of your song where the Lock Screen shows the date. Line changes and word highlights resemble Apple Music.

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="DateLyricsIconDark.webp">
    <img src="DateLyricsIconLight.webp" width="280" alt="DateLyrics icon" style="border-radius: 18px;">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/adlib-dark.webp">
    <img src="Screenshots/adlib-light.webp" width="30%" alt="A lyric that lights up word by word, with its ad-lib in the line">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/marquee-dark.webp">
    <img src="Screenshots/marquee-light.webp" width="30%" alt="A long line that scrolls as it is sung">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/bars-dark.webp">
    <img src="Screenshots/bars-light.webp" width="30%" alt="Dancing Bars during a break">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/record-dark.webp">
    <img src="Screenshots/record-light.webp" width="30%" alt="A Record during a break">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/sheet-dark.webp">
    <img src="Screenshots/sheet-light.webp" width="30%" alt="Sheet Music during a break">
  </picture>
  <img src="Screenshots/always-on.webp" width="30%" alt="Lyrics on the Always-On Display">
</p>

---

## Compatibility

Supports **rootless jailbreaks** on iOS 16.0 and later (`arm64` / `arm64e`). On semi-jailbreaks like **NathanLR**, inject tweaks into the Music app too.

Download from **[Releases](https://github.com/shalamand3r/DateLyrics/releases)** or **[Add my Sileo Repo](https://shalamand3r.github.io)**

---

## What it does

- **Word by word:** words light up as they're sung. Songs without word timing light up line by line.
- **Breaks:** Dancing Bars, a Record, or Sheet Music when nobody sings.
- **Ad-libs:** on their own small line, inside the line, or off.
- **Always-On Display:** lyrics keep going when your screen dims.
- **Your date or widget:** comes back a few seconds after you pause.
- **Works offline:** lyrics are saved after they're found once.

DateLyrics supports Apple Music best, but works with third-party music apps too. Online lyrics come from **Musixmatch**, **LRCLIB**, **Megalobiz**, **NetEase**, and **QQ Music**.

---

## Settings

Open **Settings → DateLyrics**. A live preview at the top shows what the lyrics look like.

- **Font:** pick any font, or make everything lowercase
- **Split Long Lines:** shows long lines in parts instead of scrolling them
- **Ad-Libs:** Secondary Line (default), In Line, or Off
- **Breaks:** Dancing Bars (default), Record, Sheet Music, or None
- **Lyrics on Always-On Display**
- **Online Lyrics:** turn the services on or off, and drag them into the order you like
- **Clear Lyrics Cache:** deletes all saved lyrics. They're looked up again the next time a song plays.

---

## Works with LyricBridge

[LyricBridge](https://github.com/shalamand3r/LyricBridge) adds lyrics to Apple Music's own lyrics view. Neither one needs the other, but together they share their Online Lyrics settings and saved lyrics. [CoreLyrics](https://github.com/shalamand3r/CoreLyrics) finds and saves them for both, and is installed automatically.

---

## Build

Needs [Theos](https://theos.dev) and an iOS 16.5 SDK.

```sh
gmake package
```

---

## Credits

- Inspired by 82Flex's [AMLyrics](https://github.com/Lessica/AMLyrics).

---

<p align="center">
  <a href="https://github.com/shalamand3r/DateLyrics/releases"><img src="https://img.shields.io/github/downloads/shalamand3r/DateLyrics/total?style=plastic&logo=github&label=Downloads&color=ff86c0"></a>
  <a href="https://ko-fi.com/shalamand3r"><img src="https://img.shields.io/badge/Support%20me-ff5e5b?style=plastic&logo=kofi&labelColor=555" alt="Support me on Ko-fi"></a>
</p>

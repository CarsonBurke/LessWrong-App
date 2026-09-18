# LessWrong App

A Flutter client for reading LessWrong posts and comments.

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="docs/screenshots/feed-light.png" width="230" alt="Post feed in the light theme">
      <br><sub><b>Feed</b> · light</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/post-light.png" width="230" alt="Post reader in the light theme">
      <br><sub><b>Reader</b> · light</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/loading-light.png" width="230" alt="Feed loading in the light theme">
      <br><sub><b>Loading</b> · light</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/screenshots/feed-dark.png" width="230" alt="Post feed in the dark theme">
      <br><sub><b>Feed</b> · dark</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/post-dark.png" width="230" alt="Post reader in the dark theme">
      <br><sub><b>Reader</b> · dark</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/loading-dark.png" width="230" alt="Feed loading in the dark theme">
      <br><sub><b>Loading</b> · dark</sub>
    </td>
  </tr>
</table>

Enriched, Latest, Curated and Top feeds; karma, comment count and read time on
every row; the reader in both themes.

The frames are generated from raw device screenshots by
[`tool/frame_screenshots.py`](tool/frame_screenshots.py):

```sh
python tool/frame_screenshots.py <screenshot.png> docs/screenshots/<name>.png
```

## App

The Flutter project lives in [`lesswrong_app/`](lesswrong_app) — see
[its README](lesswrong_app/README.md) for setup, flavors and architecture.

## TODO

- [ ] Simplify the Enriched, Curated, Latest, and Top feed tabs so navigation is clearer and less cluttered.

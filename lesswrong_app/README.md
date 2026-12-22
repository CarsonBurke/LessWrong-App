# The app

Needs Flutter 3.50 or later, and JDK 21 for Android.

```sh
flutter run --flavor development --target lib/main_development.dart
```

The `development`, `staging` and `production` flavors install next to each
other. All of them talk to lesswrong.com, so what you post from any of them is
public. Use a site of your own to try out anything that writes (see below).

## Finding your way around

Each feature has a directory in `lib/`, with its pages in `view/`. What they
share is here:

| Directory       | What it does                                                       |
| --------------- | ------------------------------------------------------------------ |
| `api/`          | Sends GraphQL to the site and caches the answers                   |
| `repositories/` | Turns what the app wants to know or do into queries                |
| `models/`       | Posts, comments, votes and so on, parsed from JSON                 |
| `resource/`     | Loading: `ResourceCubit` for one thing, `PagedCubit` for a list    |
| `storage/`      | What is kept on the phone: the cache, drafts, saved posts, history |
| `content/`      | Parses a post's HTML into blocks, and draws them                   |
| `audio/`        | Reads posts aloud                                                  |
| `navigation/`   | Works out where a link leads, inside the app or out                |
| `voting/`       | Votes, bookmarks and subscriptions, shown before the site confirms |
| `theme/`        | Colours, type and spacing                                          |

Some things to know before changing it:

- Pages show the cached answer at once and replace it when the site replies.
  A repository's `watch…` methods give both; its `fetch…` methods only ask the
  site.
- Everything that goes wrong with a request is an `ApiException`. It is sealed,
  and knows how to describe itself to the user.
- Colours, type and spacing come from the theme, never from a widget. That is
  what makes all four themes work.
- Text for the user goes into both `lib/l10n/arb/app_en.arb` and `app_es.arb`,
  followed by `flutter gen-l10n`. `tool/l10n_add.py` adds to both files.

## Tests

```sh
flutter test
```

This needs no connection. It includes a check of every query against a copy of
the site's schema, `test/support/schema.json`, which `tool/update_schema.py` renews.

`flutter test --run-skipped -t live` reads from lesswrong.com, to notice when
the site has changed.

`tool/dev_backend/test.sh ~/ForumMagnum` starts the site from a checkout of
[ForumMagnum](https://github.com/ForumMagnum/ForumMagnum) and does there
everything the app can do with an account, from publishing a post to signing
out. It needs Docker, and the checkout's dependencies installed.

## A site of your own

```sh
tool/dev_backend/with_backend.sh ~/ForumMagnum \
  flutter run --flavor staging --target lib/main_staging.dart \
  --dart-define=LW_BASE_URL=http://10.0.2.2:3456
```

This starts the site for as long as the command runs, with the accounts `alice`
(password `correct-horse-1`, an administrator) and `bob` (`correct-horse-2`).
`10.0.2.2` is what the Android emulator calls your computer.

Search does not work there, since it needs Elasticsearch. Pictures still go to
LessWrong's image host unless `LW_IMAGE_UPLOAD_URL` says otherwise.

## Releases

Publishing a GitHub release builds a signed APK and attaches it. The workflow
needs the `ANDROID_KEYSTORE_*` secrets listed in
[`android-release.yml`](../.github/workflows/android-release.yml).

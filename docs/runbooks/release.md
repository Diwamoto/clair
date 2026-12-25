# Release and update distribution

## Purpose

Stable の `Clair.app` をこのリポジトリ(`Diwamoto/clair`、public)の GitHub Release へ配布し、
インストール済みの Stable が署名検証付きで更新する。判断は
[ADR-0009](../decisions/0009-stable-github-update-distribution.md)。Dev はローカル build 専用で feed を持たない。

## 仕組み

- **実行場所**: オーナーの Mac で `scripts/release.sh` を実行する(2026-12-25 オーナー決定。GitHub hosted の macOS runner が
  確保できず、15 分待って失敗することが続いたため。AppKit・Metal・codesign が要るので Linux では build できない)。
  main や tag の push では配布しない。
- **予備**: `.github/workflows/release.yml` は、配布する tag を選んで `workflow_dispatch` で動かす。libghostty(zig + Metal toolchain)は
  `actions/cache` に載せ、`config/ghostty-pin.json` か `scripts/ghostty.sh` が変わったときだけ再ビルドする。
  タグの実行が保存したキャッシュは他のタグから読めないため、`ghostty-cache.yml` が main で温める。
- **本体**: `scripts/release.sh`。CI には依存しない。
  1. `swift build -c release` で `ClairMacApp`・`ClairDaemon`・`clair` をビルドし、`Clair.app` を組み立てる
     (3 つとも `Contents/MacOS`、SwiftPM の resource bundle は `.app` 直下)。
  2. 使い捨ての `HOME` で起動し、最初の frame まで到達することを確認する(bundle の欠落は起動時に crash するため)。
  3. `Clair-<version>-macos-arm64.zip` と、Ed25519 署名付きの `latest.json` を作る。
  4. (tag が無ければ push し、)Release を作って `--latest` にする(notes は `CHANGELOG.md` の `## [<version>]` 節。無ければ失敗する)。
     既に Release がある version は何もせず終了する。
- **クライアント**: `ClairUpdateConfiguration.manifestURL` は
  `https://github.com/Diwamoto/clair/releases/latest/download/latest.json` を見る。
  起動 5 秒後と 1 時間ごとに確認し、適用は利用者の操作だけで行う。`/Applications/Clair.app` だけが更新対象。

## 初回セットアップ(1 回だけ)

署名鍵を作る。秘密鍵はログイン Keychain(`clair-update-signing`)と Actions secret
`CLAIR_UPDATE_PRIVATE_KEY` にだけ保存され、画面には出ない。公開鍵が書かれる `config/update-public-key` は commit する。

```sh
scripts/setup-update-key.sh
git add config/update-public-key && git commit -m "build: add Stable update public key" -- config/update-public-key
```

秘密鍵をなくすと、インストール済みのアプリは二度と更新を受け取れない。Keychain の項目は消さないこと。
アプリのコード署名用に自己署名証明書を作る(Actions secret `CLAIR_CODESIGN_P12` と Keychain `clair-codesign-p12`)。
ad-hoc 署名だと macOS のプライバシー許可(TCC)が更新のたびに消えるため、publish にはこの secret が必須。
証明書を作り直すと全員の許可が一度消えるので、Keychain の項目は消さないこと。

```sh
scripts/setup-codesign-cert.sh
```

Mac からの配布は、この 2 つの Keychain の項目を使う。Actions secret は予備の workflow と RC が使う。

## リリース手順

通常は `clair-release` skill(`.agents/skills/clair-release/SKILL.md`)が 1〜3 をまとめて行う。

1. `CHANGELOG.md` の `## [Unreleased]` を `## [<version>] - <date>` にし、`VERSION` を同じ値へ上げる(SemVer)。
2. `make test` を通し、その commit を main に push する。その commit だけの worktree で、Keychain の鍵を渡して
   `scripts/release.sh` を実行する(コマンドは skill の手順 8)。build → smoke → tag の push → publish を行う。
3. <https://github.com/Diwamoto/clair/releases> に zip と `latest.json` が出ていることを確認する。

手元で配布物だけ作るには `CLAIR_UPDATE_PRIVATE_KEY="$(security find-generic-password -s clair-update-signing -w)" scripts/release.sh --dry-run`
を使う(`.build/release/` に出力され、tag も publish もしない)。

## RC

main の HEAD を `Clair RC` として別の Mac で試すための channel([ADR-0023](../decisions/0023-rc-channel.md))。

- 起動: `gh workflow run rc.yml --ref main`(clair-task の完了時にオーナーが選ぶと skill が行う)。
  `scripts/release.sh --rc` が `Clair RC.app`(version `VERSION.<commit 数>`)を作り、tag `rc` の prerelease を作り直す。
- 初回インストール: `curl -fsSL https://raw.githubusercontent.com/Diwamoto/clair/main/scripts/install.sh | CLAIR_CHANNEL=rc sh`。
  以降はアプリ内 updater が `releases/download/rc/latest.json` を見て更新する。

## 初回インストール

`scripts/install.sh` を使う。最新 Release の `latest.json` から arm64 の zip を取り、sha256 を確かめて
`/Applications/Clair.app` に置き、起動する。curl で取った zip には quarantine が付かないので Gatekeeper に止められない
(Developer ID 署名と notarization は未導入)。

```sh
curl -fsSL https://raw.githubusercontent.com/Diwamoto/clair/main/scripts/install.sh | sh
```

再実行すると最新版で入れ直す(起動中の Clair は終了させる)。2 回目以降の更新はアプリ内の updater が行い、
こちらは Ed25519 署名まで検証する。install.sh は TLS 越しの manifest の sha256 だけを信頼する。
ブラウザで zip を落とした場合は quarantine が付くので、`xattr -dr com.apple.quarantine /Applications/Clair.app` が要る。

## 停止条件

- `latest.json` の署名が検証できない(`config/update-public-key` と secret の鍵が食い違っている)
- 起動スモークが最初の frame に届かない
- Release に asset か `latest.json` が欠けている

いずれの場合も `VERSION` を上げ直さずに原因を直し、同じ version で `scripts/release.sh` を再実行する(push 済みの tag はそのまま使う)。途中で止まった Release は、
Release と tag を消してから再実行する。

## 対象外と今後

Developer ID 署名と notarization(Gatekeeper 警告をなくす)、resource bundle の `Contents/Resources` への移動
(bundle 全体の codesign)、x86_64 / universal は扱わない。

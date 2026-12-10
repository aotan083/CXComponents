# CX Components

![コンポーネントパレット(CX)](demo/Lazarus/20261028-122432-コンポーネントパレット.jpg)

![コンポーネントパレット(EXT)](demo/Lazarus/20261208-071245-extパレット.jpg)

![コンポーネントパレット(Grid)](demo/Lazarus/20261208-071321-cxgridパレット.jpg)

私は、delphi/lazarusが大好きで、いつも利用しています。ただ日本では、ほぼだれもlazarusを知らないし、利用している人が殆どいません。使いたいツールを探しても日本では見つからないのです。仕方がないので、自分で作成して利用しています。

ここに上げたのは、Lazarus（Free Pascal）用の部品集です。フォームに置くだけで、エクスプローラーと同じファイル操作、タブ付きブラウザ、タブ付きエディタ（Monaco・SynEdit）、Markdown のプレビュー、ブックマーク管理、そして、入力欄・表・Excel のように使える表計算（TCsheet）などが使えます。

まだWindows版しかありません。使い方は、Usageを参照して下さい。英語が苦手なので、コードのコメントは日本語のままです。

CX Components は個人で開発・保守しています。個別支援・カスタマイズ、サポート・保守対応をお受けしています（[サポート](#サポート) を見てください）。ご支援いただける、スポンサー・企業・団体を募集しております。

---
作者: aotan083 ／ ライセンス: MIT

[English Documentation](README.md) | [日本語ドキュメント](README.ja.md)

* 対話型AIドキュメント（Q&Aポータル）
* **AIマニュアルポータル** を公開しています。 コンポーネントの組み合わせ方やプロパティの仕様について、AIに直接質問・検索できます。

 [対話型AIドキュメント](https://notebook.google.com/notebook/56c78d45-c7c5-4f17-9a81-c83314215247)

---

## 第1章　CX Components の概要

各章は、部品を用途ごとに分けて説明します。詳しい使い方は、各部品の取扱説明書（Usage）を見て下さい。

| 章 | 中身 | 部品 |
|---|---|---|
| 第2章 | ファイル操作・検索 | TCTreeView、TCListView、TCAddressBar、TCSearchBox、TCFindFile、TCGrepFile |
| 第3章 | 画像 | TCImage、TCImageList、TCCapture |
| 第4章 | エディタ・ファイルツリー・ブックマーク | TCSynEdit、TCsEditor、TCMonacoEditor、TCStatusBar、TCFileTree、TCBookmark、TCPreview |
| 第5章 | ブラウザ | TCTabBrowser |
| 第6章 | AI・コマンド実行 | TCcmd、TCaiClient |
| 第7章 | レイアウト・分割 | TCSideBar、TCExpandPanel、TCSplitter、TCPairSplitter、TCCheckListBox、TCGroupBox、TCCheckGroupBox |
| 第8章 | タブ化・拡張コントロール | TCTitleBar + TCPageControl、TCTabBar |
| 第9章 | 入力・表・表計算 | TCedit、TCgrid、TCeditGrid、TCgDBLink、TCsheet（TCsheetBook・TCsheetToolbar・TCsFormulaBar・TCsSheetTabs・TCsStatusBar）、TCsDBLink |

### 部品

| 部品 | 中身 | 取扱説明書 |
|---|---|---|
| TCTreeView | エクスプローラーの左側と同じフォルダーのツリー | [Usage](docs/TCTreeView_Usage.md) |
| TCListView | エクスプローラーの右側と同じファイルの一覧 | [Usage](docs/TCListView_Usage.md) |
| TCAddressBar | エクスプローラーのアドレスバー（パンくず・「>」で下のフォルダーの一覧・パスの入力・戻る/進む/上へ/更新・最近の場所）。TCListView・TCTreeView とつなぐだけで動く | [Usage](docs/TCAddressBar_Usage.md) |
| TCSearchBox | エクスプローラーの検索ボックス。Enter でフォルダーの中を名前で探し（部分一致・ワイルドカード・正規表現）、結果を TCListView に出す。TCListView・TCTreeView とつなぐだけで動く | [Usage](docs/TCSearchBox_Usage.md) |
| TCFindFile | ファイル・フォルダーを名前で探す部品（画面なし）。別スレッドで探し、見つかったものを少しずつ届ける。TCSearchBox が使っている。単独でも使える | [Usage](docs/TCFindFile_Usage.md) |
| TCGrepFile | フォルダーの中のファイルを、中身の文字で探す（grep 検索）部品（画面なし）。ファイルの名前（`*.pas;*.lfm`）で絞り、部分一致・正規表現で行を探す。結果は「パス(行番号): 文字」の形で、`OnFound` で受け取るか、ファイルへ書き出す。TCMonacoEditor・TCsEditor の `TagJump` で、その行へ飛べる | [Usage](docs/TCGrepFile_Usage.md) |
| TCImage | TImage と同じ使い方で、bmp・jpg・png・svg・tif・ico を扱える画像。読み込み・保存を拡張子の形式で行い、保存のときに形式を変換できる（bmp → jpg など。svg は読み込みだけ） | [Usage](docs/TCImage_Usage.md) |
| TCImageList | TImageList と同じ使い方の画像リスト。画像ファイル・TCImage・フォルダーから画像を足せる（svg・透明も可）。TCPageControl・TCSideBar などの `Images` にそのまま使える | [Usage](docs/TCImage_Usage.md) |
| TCCapture | デスクトップの画面を取り込んで、画像ファイルに保存する部品（画面なし）。範囲は、デスクトップ全体・アクティブなウィンドウ・任意の長方形。保存先のフォルダーがなければ作る | [Usage](docs/TCCapture_Usage.md) |
| TCFileTree | 指定したフォルダーを根にして、フォルダーとファイルを 1 本のツリーに並べる（VS Code のエクスプローラーのように使える。TCListView は不要。TCMonacoEditor・TCsEditor・TCTabBrowser とつなぐだけで、ダブルクリックや右クリックで開ける） | [Usage](docs/TCFileTree_Usage.md) |
| TCSynEdit | TSynEdit に、ファイルの読み書き・配色（VS Code のライト・ダークを含む）・拡張子に合わせた色分け（Markdown を含む）・右クリックメニューを足したエディタ | [Usage](docs/TCSynEdit_Usage.md) |
| TCCheckListBox | チェックを 1 つだけにできる TCheckListBox | [Usage](docs/TCCheckListBox_Usage.md) |
| TCGroupBox・TCCheckGroupBox | 中の部品が消えないグループボックスと、チェック付きの見出しのグループボックス | [Usage](docs/TCGroupBox_Usage.md) |
| TCSideBar | Edge のようなアイコン列と開閉するパネル | [Usage](docs/TCSideBar_Usage.md) |
| TCExpandPanel・TCRollout | VS Code のエクスプローラーのような、タイトルバー付きの伸縮するパネル（上下左右・複数並べる・アニメーション・右側にボタンとメニュー・境界のドラッグで大きさを変える） | [Usage](docs/TCExpandPanel_Usage.md) |
| TCSplitter | マウスを乗せたとき・ドラッグ中に青い線が出る分割線（TSplitter と同じ使い方。色・カーソルを指定できる） | [Usage](docs/TCSplitter_Usage.md) |
| TCPairSplitter | 2 つの側を持つ TPairSplitter と同じ使い方の分割線。側ごとに隠す・出すことができる（片方を隠すともう片方が全体に広がり、出すと元に戻る）。マウスを乗せたとき・ドラッグ中に青い線が出る。設計時も境目をドラッグできる | [Usage](docs/TCPairSplitter_Usage.md) |
| TCPageControl・TCTitleBar | ブラウザのようなタブと、タブを並べられるタイトルバー | [Usage](docs/TCPageControl_Usage.md) |
| TCTabBar | ページを持たない、タブ列だけの部品（エディタのタブなど。画面の切り替えはアプリが行う） | [Usage](docs/TCTabBar_Usage.md) |
| TCTabBrowser | WebView2 を使ったタブ付きの Web ブラウザ | [Usage](docs/TCTabBrowser_Usage.md) |
| TCMonacoEditor・TCMFindDialog | WebView2 と Monaco Editor によるエディタ（タブ・プレビュー・検索・印刷を内蔵）と、標準アクション 25 個 | [Usage](docs/TCMonacoEditor_Usage.md) |
| TCsEditor・TCsFindDialog | TCSynEdit をタブで複数持つエディタ。使い方は TCMonacoEditor と同じ（検索・置換ダイアログ・ミニマップ・タブの分離を含む）。標準アクション 25 個 | [Usage](docs/TCsEditor_Usage.md) |
| TCPreview | TCsEditor のプレビュー（Markdown・コード）と印刷（PDF 保存）。エディタとは別の場所に置き、複数のエディタで共有できる | [Usage](docs/TCPreview_Usage.md) |
| TCStatusBar | エディタを結ぶだけで、挿入／上書・行と桁・文字コード・選択した文字数と総行数・言語をステータスバーに出す部品。TCMonacoEditor・TCSynEdit・TCsEditor に対応。TCListView・TCFileTree・TCSearchBox も結ぶと、項目の数・選んでいるパス・検索の件数を、メッセージのパネルに出す | [Usage](docs/TCStatusBar_Usage.md) |
| TCcmd | フォームの中のコマンドプロンプト（cmd.exe・PowerShell・ssh・vi などをエミレート。リダイレクト・パイプが使える。ログ・コマンド履歴のファイル保存、`RunCapture` でコマンドの結果の取得） | [Usage](docs/TCcmd_Usage.md) |
| TCaiClient | AI の API を呼ぶ部品（画面なし）。文と添付ファイル（テキスト・CSV・PDF・画像）を送り、回答を文字列で受け取る。`AskAndWaitText`（普通の文章）・`AskAndWaitMD`（Markdown）が、回答が来るまで待って返す（待つ間も画面は固まらない）。混雑・回数制限は自動でやり直す。API キーは環境変数に入れる。Gemini・Ollama（自分の PC で動かす LLM）・ChatGPT・Meta・Claude の 5 つに対応（ChatGPT・Meta・Claude は疎通確認済み） | [Usage](docs/TCaiClient_Usage.md) |
| TCBookmark | Firefox のようなブックマーク管理（TCTabBrowser・TCMonacoEditor で開く） | [Usage](docs/TCBookmark_Usage.md) |
| TCedit | データ型（文字・整数・小数・金額・割合・日付・時刻・日時・真偽）・書式・入力の制限を指定できる入力欄。値は `Value` で読み書きする。フォーカスがないときは書式で整えた表示（`¥1,234`）、あるときは編集しやすい形（`1234`） | [Usage](docs/TCedit_Usage.md) |
| TCgrid | データを「見る」ための表。読込（CSV など）・並べ替え・絞り込み・検索・置換・コピー・保存ができる。100 万行程度でも使える | [Usage](docs/TCgrid_Usage.md) |
| TCeditGrid | TCgrid に、行の編集（新規登録・修正・削除・貼り付け）を足した表。セルごとの入力の部品（入力欄・ドロップダウン・ラジオ・チェックなど）を選べる | [Usage](docs/TCeditGrid_Usage.md) |
| TCgDBLink | データベースの表（TDataSet）を TCeditGrid・TCgrid につなぐ部品（画面なし）。表に出し、利用者が直したデータを書き戻す | [Usage](docs/TCgDBLink_Usage.md) |
| TCsheet・TCsheetBook ほか | Excel のシートのように使える表計算。数式（関数 362 個）・書式・並べ替え・検索と置換・元に戻す・複数のシート・条件付き書式。xlsx・ods・xls・CSV・HTML・Markdown・独自形式（.cxls）を読み書きする。TCsheetBook を 1 つ置くだけで、ボタン列・数式バー・シートのタブ・状態バーが付く。画面のないプログラムでも使える。印刷プレビューと PDF 出力は、別のパッケージ。TCsDBLink でデータベースの表を出して直せる | [Usage](docs/TCsheet_Usage.md) |
| CXLang（日英切り替え） | すべての部品の画面の文字（メニュー・ボタン・メッセージ）を、日本語と英語で切り替える。WebView2.ini の `[CX]` の `Language` で指定する（使い方は各部品の取扱説明書の 2章） | 各部品の取扱説明書の 2章 |

---
TCedit・TCgrid・TCeditGrid・TCgDBLink・TCsheet は、パレット [cx/grid] に、TCsheetBook・TCsheetToolbar・TCsFormulaBar・TCsSheetTabs・TCsStatusBar・TCsDBLink は、パレット [cx/ext] に出ます。ほかの部品は、パレット [CX] に出ます。

![コンポーネントパレット(CX)](demo/Lazarus/20261028-122432-コンポーネントパレット.jpg)

![コンポーネントパレット(EXT)](demo/Lazarus/20261208-071245-extパレット.jpg)

![コンポーネントパレット(Grid)](demo/Lazarus/20261208-071321-cxgridパレット.jpg)

---
### サンプル（表・表計算）

| サンプル | 内容 |
|---|---|
| `demo\Lazarus\cxSheet` | Excel 風の表計算アプリ。メインメニュー・ボタン列・数式バー・シートのタブ・状態バー。xlsx・ods・CSV などを開いて保存できる。印刷プレビューと PDF 出力つき |
| `demo\Lazarus\tcSheet` | 部品を置いただけの、小さな表計算（TCsheetBook と 2 枚のシート） |
| `demo\Lazarus\tcSheetDB` | データベースの表を TCsheet に出して直す（TCsDBLink） |
| `demo\Lazarus\tcSheetHeadless` | 画面のないプログラムで、表を作り・計算し・xlsx などにする（`cxsheetcore` だけ） |
| `demo\Lazarus\tcEditGrid` | 住所録を、読込・新規登録・検索・修正・削除・保管する（TCeditGrid） |
| `demo\Lazarus\tcEditGridDB` | データベースの表を TCeditGrid に出して直す（TCgDBLink） |

### 動作環境

| 項目 | 内容 |
|---|---|
| Lazarus | 5.0 以降（4.8 以前は対象外） |
| FPC | 3.2.2 |
| OS | Windows 11（64 ビット） |

### フォルダー

| フォルダー | 中身 |
|---|---|
| `packages` | パッケージ（`.lpk`）。下の「パッケージ」の表を見る |
| `source` | 部品のソース（実行時）。表・表計算は、サブフォルダー `grid`（TCedit・TCgrid・TCeditGrid・TCgDBLink）・`sheet`（TCsheet の画面と部品・TCsDBLink）・`sheetcore`（数式・データ層・ファイルの読み書き。画面なし）・`print`・`printcore`（印刷プレビューと PDF）に分けてある |
| `source\design` | 設計時のソース（パレットへの登録・コンポーネントエディタ） |
| `source\res` | パレットのアイコン（.lrs） |
| `docs` | 部品ごとの取扱説明書（`*_Usage.md`）。英語版は `docs\en` |
| `runtime` | WebView2 の部品が実行時に使うファイル（`monaco`・`preview`） |
| `demo` | 部品ごとのサンプル（`demo\Lazarus`）。表・表計算のサンプルは、下の「サンプル」の表を見る |

### パッケージ

| パッケージ | 中身 | いつ要るか |
|---|---|---|
| `cx` | 実行時。エクスプローラー・エディタ・ブラウザ・レイアウトなど、第2〜8章の部品すべて | 第2〜8章の部品を使うとき。表・表計算（`cxgrid`）も、これに依存する |
| `cxdsgn` | 設計時。パレット [CX] への登録・アイコン・コンポーネントエディタ（IDE だけで使う） | IDE で第2〜8章の部品を置くとき |
| `cxsheetcore` | 表計算の核。数式・データ層・ファイルの読み書き。LCL を使わない | 表計算を使うとき。画面のないプログラムは、これだけでよい |
| `cxgrid` | 実行時。TCedit・TCgrid・TCeditGrid・TCgDBLink・TCsheet と部品・TCsDBLink | 第9章の部品を使うとき |
| `cxgriddsgn` | 設計時。パレット [cx/grid]・[cx/ext] への登録・アイコン・TCedit の設定の窓（IDE だけで使う） | IDE で第9章の部品を置くとき |
| `cxsheetprintcore`・`cxsheetprint` | TCsheet の印刷の割り付けと PDF（画面なし）・印刷プレビューと印刷の設定の窓 | TCsheet の印刷プレビュー・PDF を使うとき（任意） |
| `cxsheetshapecore`・`cxsheetshape`・`cxsheetchartcore`・`cxsheetchart` | TCsheet の図形・グラフ | **開発中**（取扱説明書には載せていない。）。使うときは、動作を確かめてから |

### インストール

1. 先に、次のパッケージを Lazarus に入れる。
   - WebView4Delphi の Lazarus 用パッケージ（https://github.com/salvadordf/WebView4Delphi）
   - SynEdit は Lazarus に最初から入っている
2. `packages\cx.lpk` を開き、「コンパイル」する。
3. `packages\cxdsgn.lpk` を開き、「インストール」する（IDE が作り直される）。
4. 再起動後、パレット [CX] に部品が出る。
5. 表・表計算（第9章）も使うときは、続けて、`packages\cxsheetcore.lpk`・`packages\cxgrid.lpk` を開いて、それぞれ「コンパイル」し、`packages\cxgriddsgn.lpk` を「インストール」する（IDE が作り直される）。再起動後、パレット [cx/grid]・[cx/ext] に部品が出る。`cxgrid` は `cx` を使うので、先に 2・3 をしておく。
6. 印刷プレビュー・PDF を使うときは、`packages\cxsheetprintcore.lpk`・`packages\cxsheetprint.lpk` を開いて「コンパイル」する。

### アプリで使う

- 部品をフォームに置くと、プロジェクトの必要パッケージに `cx`（表・表計算なら `cxgrid`）が自動で追加される（`cxdsgn`・`cxgriddsgn` はアプリには要らない）。
- 表・表計算（`cxgrid`）だけを使うアプリは、`WebView2.ini` も `WebView2Loader.dll` も要らない。画面のないプログラムで表計算だけを使うなら、`cxsheetcore` だけでよい（[TCsheet の取扱説明書](docs/TCsheet_Usage.md) の 10 章）。
- TCsheet の PDF 出力は、PDF に使うフォントのファイルが要る。既定は、アプリのフォルダーの `fonts\BIZUDGothic-Regular.ttf` で、ライセンスの文 `OFL.txt` を添える（`demo\Lazarus\cxSheet\fonts` を見る。くわしくは [TCsheet の取扱説明書](docs/TCsheet_Usage.md) の 9.8）。
- .lpr には何も書かない。

TCTabBrowser・TCMonacoEditor・TCBookmark・TCPreview・TCcmd を使うアプリは、EXE と同じフォルダーに次のファイルを置く。

| ファイル | 中身 |
|---|---|
| `WebView2.ini` | 必ず置く。キーの値は空でもよい（空なら EXE のフォルダーの既定の場所を使う） |
| `WebView2Loader.dll` | 64 ビット版。WebView4Delphi のリポジトリから入手する |
| `monaco\` | TCMonacoEditor のエディタ（TCMonacoEditor だけ。`runtime\monaco`。`vs` は npm の `monaco-editor` の `min\vs`） |
| `preview\` | TCMonacoEditor・TCPreview のプレビュー（`runtime\preview`） |
| `terminal\` | TCcmd の画面（`runtime\terminal`） |

```ini
[WebView2]
LoaderDllPath=
UserDataFolder=
MonacoFolder=
PreviewFolder=
TerminalFolder=

[CX]
Language=
```

| キー | 中身 | 空のとき |
|---|---|---|
| `LoaderDllPath` | WebView2Loader.dll のファイル | EXE のフォルダーの WebView2Loader.dll |
| `UserDataFolder` | WebView2 のユーザーデータのフォルダー | EXE のフォルダー\WebView2Data |
| `MonacoFolder` | `editor.html` と `vs` があるフォルダー | EXE のフォルダー\monaco |
| `PreviewFolder` | `preview.html` と `lib` があるフォルダー | EXE のフォルダー\preview |
| `TerminalFolder` | `terminal.html` と `lib` があるフォルダー（TCcmd） | EXE のフォルダー\terminal |
| `Language`（`[CX]`） | 画面の言語 `ja`・`en` | Windows の表示言語（日本語なら `ja`、それ以外は `en`） |

- 値の中の `%名前%` は、同じ `[WebView2]` のキー、なければ Windows の環境変数で置き換える。たとえば `CXROOT=C:\CX\runtime` と書いて、`TerminalFolder=%CXROOT%\terminal` とする。見つからない名前は、そのまま残る。
- 相対パスは EXE のフォルダーから数える。複数のアプリで 1 か所の `monaco`・`preview` を使うこともできる（[TCMonacoEditor の取扱説明書](docs/TCMonacoEditor_Usage.md)）。
- 実行には Microsoft Edge WebView2 ランタイム（Windows 11 には最初から入っている）が要る。
- TCsEditor だけなら、実行時のファイルは要らない。TCPreview を使うときだけ置く。

#### TCaiClient を使うとき

TCaiClient は WebView2 を使わない（`WebView2Loader.dll`・`monaco\` などは要らない）。EXE と同じフォルダーの `WebView2.ini` に、AI ごとのセクションを書く。通信は Windows の WinHTTP を使うので、DLL は不要。

```ini
[CaiClient]
TimeoutSeconds=120
RetryCount=2
RetryWaitSeconds=3
LogFolder=

[CaiGemini]
Url=https://generativelanguage.googleapis.com/v1beta/models/%Model%:generateContent
Model=gemini-3.8-flash
ApiKeyEnv=GEMINI_API_KEY
```

- **API キーは ini に書かない**（`WebView2.ini` は GitHub に上がるため）。`ApiKeyEnv` に書いた名前の環境変数に、キーを入れる。環境変数が無いときは `ceSettings` のエラーになり、送信しない。
- キーの入れ方と、全キーの説明は [TCaiClient の取扱説明書](docs/TCaiClient_Usage.md) の 3 章。

#### 画面の言語（日本語・English）

すべての部品の画面の文字（メニュー・ボタン・メッセージ）は、日本語か英語で出る。言語は、EXE と同じフォルダーの `WebView2.ini` の `[CX]` の `Language` で決める（`ja`・`en`）。書かないときは Windows の表示言語に合わせる。

```ini
[CX]
Language=en
```

- WebView2 を使わないアプリでも、言語を指定するときは `WebView2.ini` を置く（`[CX]` だけを書けばよい）。
- 起動してから最初に文字を出すときに 1 回だけ読む。くわしくは各部品の取扱説明書の 2章。

### ライセンス

MIT ライセンス（[LICENSE](LICENSE)）。外部のライブラリのライセンスは [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) にある。

### サポート

このリポジトリの部品は、すべて無料（MIT ライセンス）で、商用でも使えます。エンジニア、企業、団体様向けに、次の有償の対応をお受けしています。

1. **個別支援・カスタマイズ**：お使いのアプリに合わせた機能の追加・変更、部品の導入のお手伝い。
2. **サポート＆個別・保守対応**：質問への回答、不具合の修正、Lazarus や Windows の新しい版でも動かし続けるための保守。

ご支援いただける、スポンサー・企業・団体を募集しております。

お問い合わせ・ご相談は、メール（shanqing083@gmail.com）でお願いします。

> ⚡ **1分で構築！コード0行（ノーコード）でアプリにプロ品質のモダンUIを標準搭載**  
> フォームに配置してプロパティを繋ぐだけ。タブの切り離し（Tear-off）、Drag & Drop、完全なWindows Explorer機能、Markdown/Mermaidプレビューなどが、**Pascalコードを1行も書かずに**動作します。

---

### ⚡ なぜ CXComponents なのか？（RAD体験の革命）

従来のLazarus開発では、Windows Explorer同等のファイル操作やVS Code風のタブ切り離し、Markdownプレビューなどを実現するために、**数千行の複雑なコードやShell API呼び出しをガリガリ書く必要**がありました。

**CXComponents** は、すべての実体処理・イベントハンドラ・標準アクションをコンポーネント内部に完全内蔵しています。そのため、**「配置してプロパティを繋ぐだけ」の完全ノーコード**で、プロ仕様のモダンアプリケーションを即座に構築できます。

#### 📊 開発効率の対比（Before / After）

| 機能・動作 | 従来のLazarus開発 | CXComponents（ノーコード） |
| :--- | :--- | :--- |
| **Windows Explorer同等のファイル操作** | Shell API呼び出し、D&D、移動/コピー処理を数千行自作 | **コード0行**（`TCTreeView` / `TCListView` を貼るだけ） |
| **アドレスバー・検索ボックス** | パンくず・フォルダーの一覧・入力・履歴、別スレッドの検索と結果の表示を自作 | **コード0行**（`TCAddressBar` / `TCSearchBox` を貼って、一覧・ツリーを選ぶだけ） |
| **タブの分離・ドッキング（Tear-off / Tear-on）** | フォーム生成、イベントハンドラ、ドッキング処理を自作 | **コード0行**（`TCsEditor` / `TCMonacoEditor` で標準動作） |
| **26言語ハイライト対応エディタ** | SynEditの個別設定やエンコーディング判別コードを記述 | **コード0行**（`TCSynEdit` / `TCsEditor` を置くだけ） |
| **Markdown & Mermaid図プレビュー** | 外部描画エンジンの組み込み・同期スクロールコードの記述 | **コード0行**（`TCPreview` を配置するだけ） |
| **WebView2ベース タブブラウザ** | WebView呼び出し、ソース取得、PDF出力処理を実装 | **コード0行**（`TCTabBrowser` を配置するだけ） |
| **タイトルバー一体型タブ & サイドバー** | ウィンドウ非クライアント領域の複雑な自作描画 | **コード0行**（`TCTitleBar` + `TCSideBar` を配置するだけ） |
| **エディタのステータスバー** | 各エディタのイベントから、カーソル・モード・文字コード・選択をパネルに書く処理を自作 | **コード0行**（`TCStatusBar` を貼って、エディタを選ぶだけ） |
| **コマンドプロンプト** | cmd.exeの完全なエミレート自作描画 | **コード0行**（`TCcmd` を配置するだけ） |
| **データ型・書式つきの入力欄、入力できる表** | 入力の制限・書式・セルごとの入力部品・行の登録/修正/削除を自作 | **コード0行**（`TCedit` / `TCeditGrid` を配置して、列を決めるだけ） |
| **Excel のような表計算（数式・xlsx）** | Excel を OLE で動かす（不安定・Excel が必要）か、数式・書式・ファイルの読み書きを自作 | **コード0行**（`TCsheetBook` を配置するだけ。Excel は不要） |

---

## 第2章　ファイル操作・検索

エクスプローラーと同じ操作を、フォームに置くだけで使えます。

### `TCTreeView` / `TCListView`
* **見た目も動作も、完全に Windows Explorer そのもの！**
* ファイルのコピー、移動、削除、新規作成、名前変更などの**実体処理を完全内蔵**。
* エクスプローラー左ペイン（ナビゲーションウィンドウ）＆右クリックコンテキストメニュー（「新規作成」「送る」等）にフル対応。
* デスクトップや他アプリからの **Drag & Drop**、ショートカット作成、アプリ関連付けに標準対応。
* Windows Theme（ダークモード/ライトモード）に完全追従。
* ⚡ **ノーコード効果**: フォームに貼るだけで、本格的なエクスプローラー機能があなたのアプリの標準機能になります。

### `TCAddressBar`
* エクスプローラーのアドレスバーと同じ、**パンくず**（名前をクリックで移動、「>」でその下のフォルダーの一覧）。幅が足りないときは「...」にまとまる。
* クリックして**パスを直接入力**できる（Ctrl+L・Alt+D・F4）。`"` 付き・環境変数（`%USERPROFILE%`）・`/` 区切りも受ける。
* **戻る・進む・上へ・更新**、右端の「v」で**最近の場所**（履歴）の一覧。Alt+←・Alt+→・Alt+↑・F5 に対応。
* `TCListView`・`TCTreeView` のどちらか（または両方）を選ぶだけで連動し、一覧・ツリーで移ったときも、自動で変わる。
* ⚡ **ノーコード効果**: 貼って、一覧とツリーを選ぶだけで、エクスプローラーと同じアドレスバーが付きます。

### `TCSearchBox` / `TCFindFile`
* エクスプローラーの検索ボックスと同じ操作。**Enter でフォルダーの中を、名前で探す**（入力のたびには探さない）。
* 探し方は、**部分一致・ワイルドカード（`*.pas;*.lfm`）・正規表現**。大文字・小文字、サブフォルダー、隠しファイルの扱いも、虫眼鏡のメニューで切り替えられる。
* 探す処理は別スレッドで動くので、画面は止まらない。見つかったものは少しずつ、`TCListView` の**検索結果の表示**（名前と場所が並ぶ）に出る。開く・コピー・削除なども、ふつうの一覧と同じようにできる。
* 探す部品 `TCFindFile` は、画面を持たない部品として単独でも使える（`OnFound`・`OnFinished`、`FindAll`）。
* ⚡ **ノーコード効果**: 貼って、一覧を選ぶだけで、エクスプローラーと同じ検索が付きます。

### `TCGrepFile`
* **ファイルの中身で探す（grep 検索）**。対象のファイルを名前（`*.pas;*.lfm`）で絞り、行ごとに、部分一致・正規表現で探す。
* 文字コード（UTF-8・UTF-16・Shift-JIS）は自動で判定。バイナリと大きすぎるファイルは飛ばす。別スレッドで探すので、画面は止まらない。
* 結果は「パス(行番号): 文字」の形（タグジャンプに使える形）。`OnFound` で受け取るか、ファイルへ書き出す（`OutputMode`）。あとから `SaveResults` で保存もできる。
* `TCMonacoEditor`・`TCsEditor` の `TagJump` に、結果の 1 行を渡すと、そのファイルを開いて、その行へ飛ぶ。
* ⚡ **ノーコード効果**: 置いて、フォルダーと探す文字を決めるだけで、grep 検索が付きます。

---

## 第3章　画像

画像の読み書き・変換・一覧、画面の取り込みです。

### `TCImage` / `TCImageList`
* `TImage`・`TImageList` と同じ使い方で、**bmp・jpg(jpeg)・png・svg・tif(tiff)・ico** を扱える。
* `SaveToFile` は、保存先の拡張子の形式に**変換して保存**し、フォルダーがなければ作る（bmp → jpg など。svg は読み込みだけ）。
* `TCImageList` は、`AddFromFile`・`AddFromImage`・`AddFromFolder` で画像を足せる。大きさは縦横比を保って合わせ、透明も保つ。
* `TImageList` の子クラスなので、`TCPageControl`・`TCSideBar`・`TCExpandPanel` などの `Images` に、そのまま選べる。
* ⚡ **ノーコード効果**: 置いて、フォルダーを指定するだけで、アイコンの一覧が付きます。

### `TCCapture`
* デスクトップの画面を**取り込んで、ファイルに保存**する（画面なし）。bmp・jpg・png・tif・ico で保存。
* 範囲は、**デスクトップ全体（複数モニター可）・アクティブなウィンドウ・任意の長方形（x, y, x1, y1）**。
* `SaveToFile` は、フォルダーがなければ作り、拡張子の形式に変換する。`LoadFromFile` で、画像を読むこともできる。
* マウスカーソルを含める、取り込む前に待つ（`Delay`）、jpg の画質、にも対応。

---

## 第4章　エディタ・ファイルツリー・ブックマーク

SynEdit と Monaco Editor のエディタ、フォルダーのツリー、ブックマーク、プレビューです。つなぐだけで、ファイル管理つきのエディタ環境ができます。

### `TCSynEdit`
* フォームに貼るだけで、**新規作成 / 名前を付けて保存 / 上書き保存チェック / 検索・置換** が即座に利用可能。
* 拡張子を自動判別し、**26種類のプログラミング言語・ファイル形式の構文ハイライト**に対応。
* **Markdown標準対応**、文字エンコーディング・BOMの自動判別。
* ズームイン・ズームアウト、更新箇所表示、Undo/Redo、折りたたみ・折り返し対応。
* Windows Explorerからの Drag & Drop、Windows Theme にフル対応。
* ⚡ **ノーコード効果**: 1行もコードを書かずに、プロ仕様の単体コードエディタが完成します。

### `TCsEditor`
* `TCSynEdit` の全機能を備えた**マルチタブエディタ**。
* Tear-off（タブ切り離し）/ Tear-on（ドッキング）をコード0行で実現。
* `TCPreview` と連動したリアルタイムプレビュー対応。
* シングルエディタ / タブエディタの動的切り替え、タブのドラッグ移動・破棄・独自ポップアップメニュー追加に対応。
* `TCMonacoEditor` とイベント・プロパティの**完全互換性**を確保（コンポーネントを張り替えるだけでエディタエンジンの切り替えが可能）。
* ⚡ **ノーコード効果**: 置くだけでタブ型マルチウィンドウエディタがあなたのアプリの標準機能になります。

### `TCMonacoEditor`
* VS Codeの核である **Monaco Editor** をLazarusアプリに組み込み。
* ミニマップ表示、Markdownプレビュー、プレビューからの**PDF印刷**に対応。
* シングル/タブ切り替え、**Tear-off / Tear-on**、新規作成・開く・全ファイル一括保存・エンコード自動判別。
* 行単位のワード編集・分割、検索・置換、Undo/Redo、クリップボード操作、**F1キーでのコマンドパレット起動**に対応。
* Windows Explorerからの Drag & Drop、Windows Theme にフル対応。
* ⚡ **ノーコード効果**: コード0行で本物のVS Code開発環境をアプリ内に再現できます。

### `TCFileTree`
* 指定したフォルダーを根にして、**フォルダーとファイルを 1 本のツリー**に並べる（VS Code のエクスプローラーのように使える。`TCListView` は不要）。
* 操作・ドラッグ＆ドロップ・右クリックメニュー・開く動作が、コードを書かずに動く。
* `TCMonacoEditor`・`TCsEditor`・`TCTabBrowser` とつなぐだけで、ダブルクリックや右クリックで開ける。
* ⚡ **ノーコード効果**: 置いて、エディタをつなぐだけで、ファイル一覧つきのエディタが完成します。

### `TCBookmark`
* **Firefox のようなブックマーク管理**。URL のリンクと、ローカル PC のファイルのリンクの 2 種類に、フォルダーと区切り線が使える。
* URL は `TCTabBrowser`、ファイルは `TCMonacoEditor` で開く（左クリック・右クリックメニュー・Enter）。
* 追加・編集・削除・切取り・コピー・貼り付け・ドラッグでの移動、名前と URL・ファイルパスの検索ができる。
* エクスプローラーのファイル・フォルダー・.url・ショートカット、ブラウザの URL をドロップして登録できる。
* Chrome・Edge・Firefox と、HTML ファイルでインポート・エクスポートできる。
* 操作のたびに自動で保存し、次に起動したとき、フォルダーの開閉も含めて元どおりに表示する。
* ⚡ **ノーコード効果**: 置いて、開く先をつなぐだけで、ブックマーク管理が付きます。

### `TCPreview`
* **Markdown & Mermaid図**に完全対応した高性能プレビューエンジン。
* **対応Mermaid図（11種類）**: フローチャート（上下/左右）、シーケンス図、ユースケース図、クラス図、ER図、Gitグラフ、ユーザージャーニー、XYグラフ（棒・折れ線）、象限図、アーキテクチャ図。
* 拡大・縮小、同期スクロール＆スクロール幅調整、外部URL画像取得のON/OFF制御。
* **PDF印刷・出力**に対応。Windows Theme にフル対応。
* ⚡ **ノーコード効果**: コード0行でドキュメントや図形のインタラクティブなプレビュー環境を実現します。

### `TCStatusBar`
* **エディタ（`Editor`）を選ぶだけ**で、挿入／上書・行と桁・文字コード・選択した文字数と総行数・言語を、ステータスバーに出します。`TCMonacoEditor`・`TCSynEdit`・`TCsEditor` に対応し、エディタの付け替えも代入 1 回です。
* `OnCursorChange` などアプリ側のイベントは横取りしません（エディタ側に足した通知に、ステータスバーが登録する形です）。
* `ListView`・`FileTree`・`SearchBox` も選ぶと、項目の数・選んだ数、選んでいるパス、検索の件数（「検索中… 128 件」）を、メッセージのパネルに出します。
* パネルの番号は `ModePanel`・`PositionPanel` などで変えられ（`-1` でその項目を出さない）、文字は CXLang の言語（日本語・英語）に従います。
* ⚡ **ノーコード効果**: 置いてエディタを選ぶだけで、ステータスバーが完成します。

### `TCsEditor` / `TCMonacoEditor` の組み合わせ
* **`TCFileTree` と組み合わせる**と、ファイル編集機能付きのタブテキストエディターが、ノーコードで完成します。
* **`TCBookmark` と組み合わせる**と、ファイルのバインダ管理と、編集・プレビュー・印刷（PDF 出力）まで行えます。`TCBookmark` は元のファイルの所在を集めたリンク集として働くので、元のファイルの所在を気にする必要がありません。テキスト・HTML・Markdown のどれでも、グループごとにフォルダーで分類して管理できます。
* 折り畳み・折り返し・行番号の ON/OFF はもちろん、ハイライトと `TagJump` にも標準で対応しています。
* ⚡ **ノーコード効果**: 部品を置いてつなぐだけで、ファイル管理つきのエディタ環境が完成します。

---

## 第5章　ブラウザ

WebView2 を使った、タブ付きの Web ブラウザです。

### `TCTabBrowser`
* WebView2ベースの**モダンタブブラウザ**。
* 表示中ページのHTMLソース取得、ファイル保存・読み込み機能。
* タブのドラッグ移動・破棄、右クリックポップアップメニューの独自カスタマイズ。
* **画面キャプチャ保存**機能、**PDF化保存**機能を内蔵。
* 外部JavaScriptの流し込み・実行、完了復帰時のページ切り替えに対応。
* Windows Theme にフル対応。
* ページの表示は**非同期・同期の両方**に対応しているので、任意のページを表示し終えてから、次の処理を実行できます。
* 表示したページの HTML コードの取得、`UserAgent` の指定もできます。
* ページを表示したあとで **JavaScript を実行**できるので、Web ページの解析ができます。ブラウザのデバッグ機能（開発者ツール）も呼び出せます。
* 自作アプリの中に、Web ページの解析・編集・表示の機能を作り込めます。
* **`SingleTab`**（既定値 `True`）: 1 枚固定の Web ブラウザとして動く（タブ列を隠し、新しいウィンドウの要求も同じタブで開く）。`False` にすると、タブブラウザとして動く。
* ⚡ **ノーコード効果**: コード0行で高機能なWebブラウザ環境をアプリに統合できます。

---

## 第6章　AI・コマンド実行

コマンドプロンプトと、AI の API を呼ぶ部品です。

### `TCcmd`
* **フォームの中で動くコマンドプロンプト**。cmd.exe・PowerShell・ssh・vi・python などエミレート（色・カーソル・全角・選択・検索）します。
* リダイレクト（`>`・`2>&1`）とパイプ（`|`）は cmd.exe と同じように動く。コンソールの窓は出ない。
* 出力のログとコマンド履歴をファイルに保存。`RunCapture` で、コマンドの標準出力・エラー出力・終了コードを別々に受け取れる。
* フォント・色・ライト/ダークの配色・カーソル・保持する行数を、オブジェクトインスペクタで設定できる。
* 自作アプリの中で**コマンドを実行**できます。**シェルを指定**できるので、sh・bash・csh・PowerShell などが使えます。
* ssh でサーバへ接続して、ファイルを編集したり、スクリプトをその場で出力して実行したりできます。
* `TCsEditor`・`TCMonacoEditor` と組み合わせると、コード編集＋コンソールでの git 操作、その場での Python 実行などの機能を、ほんの数行で自作アプリに組み込めます。
* ⚡ **ノーコード効果**: 置くだけで、アプリにコマンドプロンプトが付く。

### `TCaiClient`
* **AI の API を呼ぶ**部品（画面なし）。文と添付ファイル（テキスト・CSV・PDF・画像）を送り、回答を文字列で受け取る。
* `AskAndWaitText`（Markdown の記号を使わない文章）と `AskAndWaitMD`（Markdown）の 2 つだけ。**回答が来るまで戻る**ので、`S := CaiClient1.AskAndWaitMD(Memo1.Text);` のように書ける。待つ間も画面は固まらず、`Cancel` で止められる。
* 混雑（HTTP 503）・回数制限（429）・通信の失敗は、**自動でやり直す**。待ち時間・やり直す回数は `WebView2.ini` で指定する。
* API キーは `WebView2.ini` に書かず、**環境変数**に入れる（`ApiKeyEnv`）。通信は Windows の WinHTTP なので、DLL は要らない。
* `TCMonacoEditor` と組み合わせて、エディタの文を AI に送り、回答をエディタへ入れる、といった使い方ができる。
* Gemini・Ollama（ローカル LLM。API キーも課金も不要）・ChatGPT・Meta・Claude の 5 つに対応。ChatGPT・Meta・Claude は、Ollama の互換の入口で疎通確認済み。
* ⚡ **ノーコード効果**: 置いて ini に URL・モデル・環境変数の名前を書くだけで、AI への質問が 1 行で書けます。

---

## 第7章　レイアウト・分割

サイドバー・伸縮するパネル・分割線・グループボックスなど、画面を組み立てる部品です。

### `TCSideBar`
* VS Codeスタイルの**ナビゲーションサイドバー**を即座に構築。
* 表示・非表示切り替え、表示幅の可変変更など、サイドバーに必要な全機能を標準装備。
* Windows Theme にフル対応。
* ⚡ **ノーコード効果**: 貼るだけでプロフェッショナルなサイドバーレイアウトが完成します。

### `TCExpandPanel`
* アコーディオンのように**伸縮・折りたたみが可能なPanel**。
* パネルの間の境界を**マウスでドラッグして大きさを変更**（実行時・設計時）。開いている最後のパネルが、余った場所を自動で埋める。
* Windows Theme にフル対応。

### `TCSplitter`
* 標準 `TSplitter` と同じ使い方で、**マウスを乗せたとき・ドラッグ中に青い線が出る**分割線。線の色（`HighlightColor`）とカーソル（`SplitCursor`）を指定でき、`OnMouseEnter`・`OnMouseLeave` も使える。

### `TCPairSplitter`
* 標準の `TPairSplitter` と同じ使い方で、2 つの側（`Side1`・`Side2`）とその間の境目を持つ。
* **側ごとに隠す・出すことができる**（`Side1.Visible := False`・`Show`・`Hide`）。片方を隠すともう片方が全体に広がり、出すと元に戻る。両方は隠せない（全体は `TCPairSplitter` の `Visible` で隠す）。
* `TCSplitter` と同じ、**マウスを乗せたとき・ドラッグ中に青い線**が出る。線の色（`HighlightColor`）は設計時に変えられ、フォームデザイナで境目をドラッグできる。
* ⚡ **ノーコード効果**: 置くだけで、隠す・出すができる 2 画面のレイアウトが完成します。

### `TCCheckListBox`
* シングルライン / マルチライン選択に対応。Windows Theme にフル対応。

### `TCGroupBox`
* 標準 `TGroupBox` の描画不具合を改善した高品質バージョン。Windows Theme にフル対応。

### `TCCheckGroupBox`
* GroupBoxとCheckBoxが一体化。チェック状態に応じて**子コントロールの活性/非活性をコード0行で自動連動**。
* Windows Theme にフル対応。

---

## 第8章　タブ化・拡張コントロール

ブラウザのようなタブを作る部品です。ページごとに部品を置くなら `TCPageControl`、タブの管理だけで画面の切り替えは自分で行うなら `TCTabBar` を使います。

### `TCTitleBar` + `TCPageControl`
* ウィンドウの**タイトルバー上にタブを直接配置**。
* タイトルバー内にポップアップメニュー、アイコン、スピードボタンを直接搭載可能。
* タブの移動・削除・タイトル変更・スクロール表示に対応。
* Windows Theme にフル対応。
* ページごとに部品を置く使い方（切り替えは部品がやる）。**既定では、タブを閉じられない**（設計時に作ったページが実行時に壊れないため）。［×］・［＋］は `Options`（`nboShowCloseButtons`・`nboShowAddTabButton`）で足す。［∨］の一覧の［×］と右クリックの「タブを閉じる」も、これに連動する。
* 外部のタブ部品は使わず、CX 自前の描画。システムの色に従う。
* ⚡ **ノーコード効果**: ChromeやEdgeのようなタイトルバー一体型タブUIがコード0行で実現します。

### `TCTabBar`
* **ページを持たない、タブ列だけ**の部品（`TCPageControl` の子クラス）。エディタのタブのように、**画面の切り替えはアプリが自前で行う**とき使う。
* 新規（［＋］）・閉じる（［×］・中ボタン）・並べ替え（ドラッグ）・名前の変更（右クリック）などのタブ操作を受け持つ。ページの中身の生成・表示の切り替え・破棄は、アプリが書く。
* `OnTabClick`・`OnTabPlusClick`・`OnTabMouseUp`・`OnTabDragOut`（タブをドラッグして列の外で離した）と、`OnPageClose`・`OnPageMoved` で受ける。タブの分離・結合の処理は、アプリが行う。
* `TCsEditor`・`TCMonacoEditor` のタブに使われている。
* ⚡ **ノーコード効果**: 置くだけで、ブラウザのようなタブ列が付きます。

---

## 第9章　入力・表・表計算

入力欄・表・Excel のシートのように使える表計算です。パッケージ `cxgrid`（実行時）と `cxgriddsgn`（設計時）に入っていて、パレット [cx/grid]・[cx/ext] に出ます（インストールは、上の「インストール」の 5）。Excel も、Excel を動かすための DLL も要りません。

### `TCedit`
* **データ型（文字・整数・小数・金額・割合・日付・時刻・日時・真偽）・書式・入力の制限**を指定できる入力欄。値は `Value` で読み書きする（`Text` は使わない）。
* フォーカスがないときは、書式で整えた表示（`¥1,234`）。フォーカスがあるときは、編集しやすい形（`1234`）。Enter かフォーカスを外すと確定、Esc で取り消す。
* ⚡ **ノーコード効果**: `DataType` と `Format` を決めるだけで、数や日付の入力チェック付きの入力欄になります。

### `TCgrid` / `TCeditGrid`
* **`TCgrid`**: データを「見る」ための表。CSV などの**読込**・**並べ替え**・**絞り込み**・**検索・置換**・コピー・保存ができる。行数の上限はメモリが許す範囲（100 万行程度でも使える）。
* **`TCeditGrid`**: `TCgrid` に、**行の編集（新規登録・修正・削除・貼り付け）**を足した表。セルごとに、入力欄・ドロップダウン・ラジオ・チェックなどの入力の部品を選べる。
* どちらも、取扱説明書の第 1 部が、住所録のサンプル（`demo\Lazarus\tcEditGrid`）で、作りながら覚える形になっている。
* ⚡ **ノーコード効果**: 列を決めて置くだけで、読込・検索・登録・修正・削除のできる入力画面が完成します。

### `TCgDBLink`
* **データベースの表（`TDataSet`）を `TCeditGrid`・`TCgrid` につなぐ**部品（画面なし）。表に出し、利用者が直したデータを、データベースへ書き戻す。
* `TSQLQuery`・`TBufDataset` など、`TDataSet` ならつなげる（サンプル：`demo\Lazarus\tcEditGridDB`）。
* ⚡ **ノーコード効果**: 置いて、表とデータセットを選ぶだけで、データベースの入力画面ができます。

### `TCsheet` / `TCsheetBook` ほか

**対応関数の一覧**

- 集計・数学（77 個）
- 統計（79 個）
- 条件つき集計（8 個）
- 論理・分岐（13 個）
- 情報（21 個）
- 文字（42 個）
- 日付・時刻（25 個）
- 検索・参照（15 個）
- 動的配列（17 個）
- 財務（24 個）
- データベース（12 個）
- エンジニアリング（19 個）
- LAMBDA（7 個）
- 乱数（3 個）

* **Excel のシートのように使える表計算**。セルに値や数式を打ち、書式（表示形式・フォント・色・罫線・配置）・条件付き書式・並べ替え・検索と置換・コピーと貼り付け・フィル・元に戻す／やり直し・複数のシートが、Excel と同じ操作で使える。
* **数式は、関数 362 個**。結果が Excel と同じになるように作ってあり、配列・こぼれ出し・名前の定義・番地の自動の直し（行や列の挿入・削除）にも対応する。
* **ファイルは、xlsx（Excel）・ods（LibreOffice）・xls（Excel 97〜2003）・CSV・HTML・Markdown・独自の形式（.cxls）**を読み書きする。
* **`TCsheetBook` を 1 つ置くだけ**で、ボタン列（`TCsheetToolbar`）・数式バー（`TCsFormulaBar`）・シートのタブ（`TCsSheetTabs`）・状態バー（`TCsStatusBar`）が付く。部品を分けて、好きな場所に置くこともできる。ボタン・メニュー・イベントは、アプリが足せる。
* **コードから、Excel の VBA でするようなこと**（セルの読み書き・書式・並べ替え・ファイルの読み書き）を Pascal で書ける。
* **画面のないプログラム**（コンソール・サーバー・バッチ）でも、表を作り・計算し・ファイルにできる（`cxsheetcore` だけ。サンプル：`demo\Lazarus\tcSheetHeadless`）。
* **データベースのフロントエンド**にできる（`TCsDBLink`。サンプル：`demo\Lazarus\tcSheetDB`）。
* **印刷プレビューと PDF 出力**は、別のパッケージ（`cxsheetprint`）。紙への直接の印刷はしない（PDF にすれば、どの PC からでも印刷できる）。
* 図形・グラフ（別のパッケージ）は開発中で、取扱説明書には載せていない。
* Microsoft Excel のコード・画像・文書は使っていません。動作を確かめるときに Excel の結果を参考にしていますが、TCsheet は Excel とは完全に別のものです（詳しくは、[TCsheet の取扱説明書](docs/TCsheet_Usage.md)の「Microsoft Excel との関係」）。
* 動く見本は、Excel 風のアプリ `demo\Lazarus\cxSheet`。
* ⚡ **ノーコード効果**: `TCsheetBook` を置くだけで、Excel のシートがあなたのアプリの画面に付きます。

（以下は TCsheet の仕様書の 2・3 節です。「8.6」のような数字だけの節番号は [取扱説明書](docs/TCsheet_Usage.md) の節、「本書」は仕様書を指します）

#### 2. 機能の比べ

TCsheet を選ぶときの材料として、関数の数と、そのほかの機能を、FPSpreadsheet と Excel と比べます。

##### 2.1 関数の数

| | TCsheet | FPSpreadsheet | Excel（2026-12 時点） |
|---|---|---|---|
| 関数の数 | **362** | 111 | 524 |
| Excel の関数のうち、持っているもの | 363（本書 5.2 の対比表。Excel の DBCS は JIS と同じ関数として数える） | 111 より少ない | 524 |
| FPSpreadsheet の関数 | 全部持つ | 111 | |
| 結果が Excel と同じか | Excel2021との照合をした（同じ式 約 3,100 個） | Excel との照合の記録はない | |
| 動的配列（こぼれ出し）・`FILTER`・`SORT`・`UNIQUE`・`XLOOKUP` | **ある**（8.6） | ない | ある |
| `LET`・`LAMBDA`（自分の関数を式で作る） | **ある** | ない | ある |
| アプリが Pascal で関数を足す | できる（8.10） | できる | VBA・アドイン |

- **よく使う関数**（集計・条件つき集計・検索・文字・日付・論理）は、ほぼ全部あります。
- 財務（返済の内訳・減価償却・不規則な日付の利回り）・行列・正規分布などの統計・データベース関数（`DSUM` など）・2 進や 16 進の変換も、あります。
- **ない**のは、主に専門の分野です：正規分布のほかの統計の分布と検定（`T.DIST`・`CHISQ.TEST` など）・財務の債券（`PRICE` など）・複素数とベッセル関数・単位の変換（`CONVERT`）・キューブ・Web。どれがないかは、本書 5.2 の対比表にあります。
- 関数ごとの書き方と例は、関数の一覧の文書（このリポジトリには載せていません）にあります。

##### 2.2 そのほかの特徴

| 特徴 | TCsheet | FPSpreadsheet |
|---|---|---|
| 画面 | Excel に近い画面（ボタン列・数式バー・シートのタブ・状態バー・右クリックのメニュー・書式の画面・関数の挿入の画面）が、部品を置くだけで付く | 表を出す部品（グリッド）と、ボタンの部品。画面はアプリが組む |
| 元に戻す・やり直し | コードで変えたことも含めて、元に戻せる（6.5） | ない |
| 計算し直し | 変わったセルに依る式だけを計算し直す。同じ範囲の集計は使い回す | 全部を計算し直す |
| 日本語 | 画面・知らせの言葉・IME（変換中の文字をセルの中に出す）・Shift_JIS の CSV | IME は一部 |
| 画面なし | 画面と同じデータ層を、フォームのないプログラムで使える（10 章） | できる |
| ファイルの形式 | xlsx・xls・ods・CSV・HTML・Markdown・Wiki・独自の形式 .cxls（1.2） | 同じくらい多い |
| データベース | `TDataSet` とつなぐ部品 TCsDBLink（11 章） | — |
| グラフ・印刷 | ない（1.3） | グラフは書き出しが中心。印刷の設定は読み書きする（印刷はしない） |

#### 3. 速さの比べ

##### 3.1 何のために測ったか

「TCsheet は、大きな表でも実用になるか。FPSpreadsheet や Excel と比べて、どうか」に、数で答えるために測りました。選ぶときの材料です。数は、測ったときの PC・データでの**参考の値**です。

##### 3.2 結論

| 知りたいこと | 答え |
|---|---|
| 100 万行でも使えるか | **使えます**。100 万行・式 100 万個を入れるのに約 6 秒。そのあと 1 つ変えても、計算し直しは一瞬（16 ms 未満）です |
| 1,000 万行でも使えるか | **画面なしなら使えます**（10.5）。読み込みが約 2 分 40 秒、検索 1.7 秒、並べ替え 55 秒、CSV の保存 18 秒、式 1,000 万個を入れるのに 50 秒です。画面の TCsheet は 1,048,576 行までです |
| FPSpreadsheet と比べて | **ほとんどの操作で TCsheet が速い**です。式の計算し直し・集計は特に大きな差です（100 万行の SUM・COUNT を 200 個：TCsheet 0.03 秒、FPSpreadsheet 283 秒）。負けるのは、1 行目への挿入（TCsheet 3.5 秒、FPSpreadsheet 1.1 秒）・xlsx の保存・1,000 万行の置換だけです |
| スクロールは滑らかか | **滑らかです**。ホイール 1 目盛りの描き直しは、セルの埋まった画面で 16〜23 ms、フル HD の大きさでも 30〜45 ms です（本書 3.6） |
| Excel と比べて | **式を入れる・集計・1 つ変えたあとの計算し直しは、同じくらいか TCsheet が速い**です。**行の挿入・並べ替え・下へのコピー・表を引く式（INDEX・MATCH、COUNTIF）は Excel が速い**です（100 万行の 1 行目への挿入：TCsheet 3.5 秒、Excel 0.24 秒） |

**どうすればよいか**
- 100 万行までの表を、Excel のように操作する画面は、TCsheet で使えます。
- 大きな表の先頭に、行を何度も挿入する使い方は、遅いので避けてください。
- 100 万行を超える表を、式つきで計算するときは、画面なしの TCsheet を使います。値を見るだけなら TCgrid です（CXGrids の取説）。

##### 3.3 100 万行での比べ（画面あり・画面なし・FPSpreadsheet・Excel）

時間は、ミリ秒（ms）です。数が小さいほど速く、**太字**が、その行でいちばん短い（速い）ものです。「16 未満」は、測れる細かさ（約 16 ms）より短かったことです。表の「—」は、その製品で測っていないものです。

| 操作（ms） | 画面（TCsheet） | 画面なし（データ層） | FPSpreadsheet | Excel |
|---|---|---|---|---|
| 100 万行（数と式）を入れる | 6,750 | **6,063** | 7,110 | 10,975 |
| 1 行目に挿入 | 3,641 | 3,469 | 1,141 | **237** |
| 100 万行の並べ替え（降順） | 3,515 | 3,406 | 4,594 | **1,398** |
| 100 万行の下へのコピー | 2,438 | 2,391 | 5,875 | **1,335** |
| 100 万式のシートで A1 を変える | **16 未満** | **16 未満** | 3,140 | 30 |
| SUM・COUNT（100 万行の範囲）を 200 個 | **31** | **31** | 283,062 | 388 |
| 100 万セルの表で SUM を 100 個 | **16 未満** | **16 未満** | 2,469 | 344 |
| そのあと A1 を変える | **16 未満** | 15 | 2,266 | 9 |
| 関数の混じった式を 100 万個 | 11,672 | **11,297** | 134,672 | 13,912 |
| INDEX・MATCH を 1,000 個 | 266 | 250 | 162,734 | **92** |
| COUNTIF を 100 個 | 1,421 | 1,407 | 70,500 | **639** |
| xlsx の保存 | 10,156 | 9,734 | **6,984** | — |
| xlsx の読み込み（計算を含む） | 10,578 | **10,328** | 15,234 | — |
| 独自の形式（.cxls）の読み込み | 6,125 | **6,109** | — | — |

##### 3.4 1,000 万行：CSV を読んで、探す・並べ替える・保存する・式で計算する

画面なしの TCsheet（データ層。行の上限は外しています。10.5）と FPSpreadsheet に、同じ CSV（3.5）を読ませて、次の作業をさせた時間です。時間は ms、メモリは MB、太字が、その行でいちばん短い・小さいものです。

**作業の内容**：
- 読む：CSV を全部読む。
- 検索：全セルから「Tx99999」を含むセルを数える（大文字小文字を区別）。
- 置換：その文字を「Tz99999」に置き換える。
- 並べ替え：ID（A 列）の小さい順。
- 行・列の挿入と削除：2 行目に 1 行入れて消す。A 列の前に 1 列入れて消す。
- 移動：J 列（全部の行）を L 列へ動かす。
- 保存：CSV に書く。
- 式を入れる：K 列の 2 行目から下に `=C*D`（数量×金額）を全行に入れ、M1 にその合計 `=SUM(K2:K…)` を入れる（計算を含む）。
- 計算し直し：全部の式を計算し直す。1 つ変える：C2 を変えて計算し直す。

**1,000 万行**

| 操作 | TCsheet（画面なし） | FPSpreadsheet |
|---|---|---|
| 読む | **161,344** | 296,375 |
| 検索 | **1,657** | 89,922 |
| 置換 | 2,843 | **2,375** |
| 並べ替え | **55,235** | 533,250 |
| 行の挿入 | **1,844** | 13,297 |
| 行の削除 | **1,515** | 18,344 |
| 列の挿入 | **1,641** | 13,031 |
| 列の削除 | **1,578** | 18,218 |
| 移動（1 列） | **13,172** | 19,562 |
| 保存（CSV） | **18,203** | 108,063 |
| 式を入れる（計算を含む） | **49,625** | 154,219 |
| 計算し直し（全部） | **11,609** | 113,188 |
| 1 つ変えて計算し直す | **563** | 114,375 |
| メモリ（最大、MB） | **26,997** | 30,704 |

**読み方**
- **答えは両方で同じ**です（見つけた数・置き換えた数・先頭の ID・式の合計が一致）。
- FPSpreadsheet の置換は、部品の置換の命令では 2 件目から先が置き換わらなかったので、セルを全部たどって書き換えました（その時間です）。
- メモリは、1,000 万行で約 27 GB（FPSpreadsheet は約 31 GB）です。1 セルあたり約 250 バイトです。大きな表は、メモリの大きなコンピュータが要ります。

##### 3.5 測り方

| 項目 | 内容 |
|---|---|
| PC | CPU Ryzen 5 5600X（6 コア 12 スレッド）・Windows 11 Pro |
| TCsheet | 画面（`TCsheet`）と、画面なし（データ層。10 章）。Lazarus 5.0 RC1・FPC 3.2.2・64 ビット |
| FPSpreadsheet | Lazarus 用の、ほかの表計算の部品（同じ中身を、FPSpreadsheet の命令で書いたもの） |
| Excel | Excel 2021（16.0・日本語版）。PowerShell から COM で動かす。画面の更新は止め、計算は自動（Excel の既定。複数のスレッドで計算する）。値と式は、配列で 1 回にまとめて渡す |
| 回数 | 1 回（100 万行・1,000 万行は 1 回が長いため）。単位は ms（1/1000 秒） |
| 確かめ | 測ったあと、決まったセルの値（`B1000000 = 2000000` など）を読み、4 つで同じことを確かめた |

**測ったデータ**：

- 3.3 の表：A 列は数（1〜1,000,000）、B 列は式 `=A1*2`〜`=A1000000*2`。
- 3.4 の表：10 列の CSV（ID・名前・数量・金額・日付・メモなど）1,000 万行（955 MB）。`test\TCsData\gen_big.exe` で作る。同じ CSV を、両方に読ませた。

**測った操作**（3.3）：

| 項目 | 測った操作 |
|---|---|
| 100 万行（数と式）を入れる | 空のシートに、もとの表（数 100 万・式 100 万）を入れて、計算し終わるまで |
| 1 行目に挿入 | もとの表の 1 行目の前に、行を 1 つ挿入する（式 100 万の番地が、全部ずれる） |
| 100 万行の並べ替え（降順） | A1:B1000000 を、A 列の大きい順に並べ替える（式も一緒に動く） |
| 100 万行の下へのコピー | B1 の式を、B1:B1000000 に下へコピーする（Ctrl+D と同じ） |
| 100 万式のシートで A1 を変える | もとの表の A1 を 7 にする（B1 だけが計算し直される） |
| SUM・COUNT（100 万行の範囲）を 200 個 | もとの表の D1:D200 に、`=SUM(A1:A1000000)+COUNT(B1:B1000000)` を 200 個入れる（**同じ範囲の集計が 200 個**） |
| 100 万セルの表で SUM を 100 個 | 5 万行 × 20 列（100 万セル）の数の表に、`=SUM(A1:A50000)` を 100 個入れる |
| 　そのあと A1 を変える | 上の表の A1 を 7 にする（SUM 100 個が計算し直される） |
| 関数の混じった式を 100 万個 | もとの表の C 列に、`=IF(MOD(A1,3)=0,ROUND(SQRT(A1),2),LEN(CONCATENATE("x",A1)))` を 100 万個入れる |
| INDEX・MATCH を 1,000 個 | もとの表の D 列に、`=INDEX(B1:B1000000,MATCH(97,A1:A1000000,0))` の形（探す数は 97 の倍数）を 1,000 個入れる |
| COUNTIF を 100 個 | もとの表の E 列に、`=COUNTIF(A1:A1000000,">"&1000)` の形（1,000 から）を 100 個入れる |
| xlsx の保存・読み込み | もとの表を xlsx に保存する・その xlsx を読み込む（読み込みは、読んだあとの計算を含む） |
| 独自の形式（.cxls）の読み込み | もとの表を、独自の形式（.cxls）で保存して、読み込む（読み込みだけを測る） |

##### 3.6 スクロールの速さ（画面の描き直し）

**何を測ったか**：ホイールを 1 目盛り回すと、表は 3 行動き、画面を描き直します。この描き直しにかかる時間が、スクロールの滑らかさを決めます。1 回 50 ms を超えると、1 秒に 20 回描けず、引っかかって見えます（試験仕様書 P-01 の目標は、1 回 50 ms 以内）。

**結論**：版 4.11 で描き方を直し、**3〜4 倍速く**なりました。前は、セルの埋まった画面で 1 回 70〜85 ms（フル HD の大きさでは 130〜160 ms）かかっていましたが、今は 16〜23 ms（同じく 30〜45 ms）です。どの中身でも目標の 50 ms を下回ります。

**時間（1 目盛りの中央値、ms）**

| 中身 | 前（1280×800） | 今（1280×800） | 前（1920×1050） | 今（1920×1050） |
|---|---|---|---|---|
| 空のシート | 6.6 | **2.8** | 12.2 | **4.0** |
| 数（標準の表示形式） | 75.6 | **21.1** | 151.6 | **40.9** |
| 数（`#,##0.00`） | 76.9 | **17.8** | 154.4 | **34.5** |
| 文字 | 66.9 | **15.7** | 131.9 | **29.6** |
| 書式入り（1 列おきに太字・5 行ごとに塗り・全部に罫線） | 81.5 | **22.3** | 162.9 | **44.4** |
| 条件付き書式（3 色スケール・値で太字と色・データバー） | 77.2 | **23.1** | 155.8 | **45.0** |
| A 列だけに長い文字（右へはみ出す。ほかは空） | 10.0 | **6.3** | 16.9 | **9.0** |

**何が遅かったか・どう直したか**：時間の 9 割は、OS（Windows）の描画の呼び出しでした。1 回ずつ測ると、次の 3 つが大きく占めていました。

| 遅かったもの | 1 回の時間 | 直し方 |
|---|---|---|
| フォントの作り直し | 約 30 µs | セルごとに作り直していた。今のフォントと同じなら、作り直さない。書式の混じった画面では、同じフォントのセルを続けて描き、切り替えを減らす |
| 文字を描く `DrawText` | 約 20 µs | 1 行の文字は、位置を自分で求めて `ExtTextOut`（約 4 µs）で描く。折り返し・改行のある文字は、今までどおり `DrawText` |
| 背景と目盛りの線の塗り | 約 3 µs × セルごとに 3 回 | 画面の部分ごとに、背景を 1 回で塗り、目盛りの線は列・行ごとに 1 本ずつ通して引く。塗りのあるセルだけ、上から塗る |

**見た目**：前と後の画面を、画素ごとに比べました。上の 7 つの中身は、画素まで同じです。いろいろな書式を詰めたシート（結合・固定・折り返し・縮小・回転・リッチテキスト・アイコン・罫線・非表示の行と列など）では、1 か所だけ違いがあります。英字の「To」のような組で、文字の間隔が 1 画素違うことがあります。`DrawText` は文字の組を詰めて（カーニング）描き、`ExtTextOut` は詰めないためです。はみ出しや配置を決める文字の幅は、もとから詰めない幅で測っているので、今は描く位置とその幅がそろっています。日本語と数字は、画素まで同じでした。

**測り方**

| 項目 | 内容 |
|---|---|
| PC | 3.5 と同じ（Ryzen 5 5600X・Windows 11 Pro。Lazarus 5.0 RC1・FPC 3.2.2・64 ビット） |
| 道具 | `test\TCsheet\csheet_scroll.exe`（比べるための道具。試験ではない）。窓を画面に出し、ホイールを 1 目盛りずつ 100 回下へ回して（1 目盛り 3 行・300 行ぶん）、そのたびに描き終わるまでの時間を測る。表は中央値 |
| データ | 2,000 行 × 40 列。数は `(行×37＋列×101) mod 100000 ÷ 7`、文字は `Item` ＋番号。標準のフォント（9 ポイント） |
| 窓の大きさ | 1280×800（見えるセルは約 600）と 1920×1050（約 1,300）。窓の大きさは環境変数 `CX_W`・`CX_H` で変える |
| 見た目の比べ | 同じ道具の `shot` で、描いた画面を画像に出し、前と後を画素ごとに比べた |


---
* デモアプリのキャプチャー画像

![コンポーネントパレット](demo/Lazarus/20261028-122432-コンポーネントパレット.jpg)

![TCTreeView_TCListView](demo/Lazarus/20261028-122756-TCTreeView_TCListView.jpg)

![TCsynEdit](demo/Lazarus/20261028-124621-TCsynEdit.jpg)

![tcTabBrowser01](demo/Lazarus/20261028-125612-tcTabBrowser01.jpg)

![tcTabBrowser02](demo/Lazarus/20261028-130138-tcTabBrowser02.jpg)

![tcTabBrowser03](demo/Lazarus/20261028-130217-tcTabBrowser03.jpg)

![tcTabBrowser04](demo/Lazarus/20261028-130419-tcTabBrowser04.jpg)

![tcMonacoEditor](demo/Lazarus/20261028-131941-tcMonacoEditor.jpg)

![tcSideBar](demo/Lazarus/20261029-043741-tcSideBar.jpg)

![tcSideBar02](demo/Lazarus/20261030-045432-tcSideBar02.jpg)

![tcPageControl](demo/Lazarus/20261029-084726-tcPageControl.jpg)

![tcBookmarks](demo/Lazarus/20261028-133312-tcBookmarks.jpg)

![tcExpandPanel](demo/Lazarus/20261105-140515-tcExpandPanel.jpg)

![tcFileTree](demo/Lazarus/20261105-173106-tcFileTree.jpg)

![tcCmd](demo/Lazarus/20261107-221839-tcCmd.jpg)

![tcEditGrid](demo/Lazarus/20261206-225233-tcEditGrid.jpg)

![tcSheet](demo/Lazarus/20261206-225516-tcSheet.jpg)

![tcSheetDB](demo/Lazarus/20261206-225626-tcSheetDB.jpg)

![cxSheetサンプル](demo/Lazarus/20261208-230252-cxSheetサンプル.jpg)

![cxSheetサンプル図](demo/Lazarus/20261210-085856-図.jpg)

![cxSheetサンプルグラフ](demo/Lazarus/20261210-085924-グラフ.jpg)


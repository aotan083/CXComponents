{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCXLang - CX の部品が画面に出す文字列を、日本語と English で切り替える（CXLang_Design.md）
  環境: Lazarus 4.8 / FPC 3.2.2 / Windows 11 x64

  言語は cx 全体で 1 つ。起動時（initialization）に 1 回だけ、次の順で決める。
    ① EXE と同じ場所の WebView2.ini の [CX] セクションの Language（ja または en）
    ② それ以外（ini が無い・Language が無い・空・ja en 以外）は Windows の表示言語
       （日本語なら ja、それ以外は en）

    [CX]
    Language=en

  ・実行中に ini を書き換えても、次の起動まで効かない。
  ・ini を読めなくても例外は出さない（②へ進む）。
  ・WebView2 や LCL の部品は使わない（TCListView などが WebView4Delphi を巻き込まないため）。
  ・initialization で言語を決め、.po を適用する（uses に入れると、起動時に動く）。finalization は持たない。

  文字列は resourcestring（値は日本語。名前は s で始まる）。日本語以外のときは、起動時に、EXE に埋め込んだ
  .po（source\lang\cx.<言語>.po。cx.rc で埋め込む）で値を置き換える。Format に渡す文字列は、% の並びを日本語と同じにする。 }
unit uCXLang;

{$mode objfpc}{$H+}

interface

uses
  Classes, Graphics;

type
  { 言語。cx 全体で 1 つ }
  TCXLanguage = (cxlJa, cxlEn);


resourcestring
  { A. 無題の名前 }
  sUntitled = '無題';
  sUntitledTxt = '無題.txt';
  { B. 標準アクション（Caption と Hint） }
  sActNewCap = '新規(&N)';
  sActNewHint = '新しい文書';
  sActOpenCap = '開く(&O)...';
  sActOpenHint = 'ファイルを開く';
  sActSaveCap = '上書き保存(&S)';
  sActSaveHint = '上書き保存';
  sActSaveAsCap = '名前を付けて保存(&A)...';
  sActSaveAsHint = '名前を付けて保存';
  sActCloseCap = '閉じる(&C)';
  sActCloseHint = '文書を閉じる';
  sActPrintCap = '印刷(&P)...';
  sActPrintHint = 'プレビューを印刷（PDF として保存もできる）';
  sActSaveAllCap = 'すべて保存(&L)';
  sActSaveAllHint = '変更のあるタブをすべて保存';
  sActCloseAllCap = 'すべて閉じる(&E)';
  sActCloseAllHint = 'すべての文書を閉じる';
  sActUndoCap = '元に戻す(&U)';
  sActUndoHint = '元に戻す';
  sActRedoCap = 'やり直し(&R)';
  sActRedoHint = 'やり直し';
  sActCutCap = '切り取り(&T)';
  sActCutHint = '切り取り';
  sActCopyCap = 'コピー(&C)';
  sActCopyHint = 'コピー';
  sActPasteCap = '貼り付け(&P)';
  sActPasteHint = '貼り付け';
  sActSelectAllCap = 'すべて選択(&A)';
  sActSelectAllHint = 'すべて選択';
  sActDupLineCap = '行の複製(&D)';
  sActDupLineHint = 'カーソル行を複製して下へ';
  sActDelToEndCap = '末尾まで削除';
  sActDelToEndHint = 'カーソル位置から文書の末尾まで削除';
  sActDelToStartCap = '先頭まで削除';
  sActDelToStartHint = 'カーソル位置から文書の先頭まで削除';
  sActFindCap = '検索・置換(&F)...';
  sActFindHint = '検索・置換ダイアログを開く';
  sActFindNextCap = '次を検索(&N)';
  sActFindNextHint = '直前の検索語で次を検索';
  sActFindPrevCap = '前を検索(&V)';
  sActFindPrevHint = '直前の検索語で前を検索';
  sActMinimapCap = 'ミニマップ(&M)';
  sActMinimapHint = 'ミニマップの表示・非表示';
  sActPreviewCap = 'プレビュー(&V)';
  sActPreviewHint = 'プレビューの表示・非表示';
  sActLineNumbersCap = '行番号(&L)';
  sActLineNumbersHint = '行番号の表示・非表示';
  sActWordWrapCap = '折り返し(&W)';
  sActWordWrapHint = '折り返し表示の切り替え';
  sActRemoteImagesCap = 'ネットの画像を表示(&I)';
  sActRemoteImagesHint = 'プレビューで、ネット（http）の画像を表示するか';
  { C. ファイル選択の絞り込み }
  sFilterText = 'テキスト (*.txt)|*.txt|すべてのファイル (*.*)|*.*';
  { D. 検索・置換ダイアログ }
  sFindTitle = '検索・置換';
  sFindLblFind = '検索(&F):';
  sFindLblRepl = '置換(&R):';
  sFindChkCase = '大文字小文字を区別する(&C)';
  sFindChkWord = '単語単位で検索(&W)';
  sFindChkLoop = 'ループ検索(&L)';
  sFindBtnNext = '次を検索(&N)';
  sFindBtnPrev = '前を検索(&P)';
  sFindBtnReplace = '置換(&E)';
  sFindBtnReplaceAll = 'すべて置換(&A)';
  sFindBtnClose = '閉じる';
  sFindNotFound = '見つかりません';
  sFindReplaced = '%d 件置換しました';
  { E. エディタの右クリックメニュー・プレビューの右クリックメニュー }
  sMnCut = '切り抜き';
  sMnCopy = 'コピー';
  sMnPaste = '貼り付け';
  sMnSelectAll = 'すべて選択';
  sMnUndo = '元に戻す';
  sMnRedo = 'やり直し';
  sMnQuoteCopy = '引用付きコピー';
  sMnAppendCut = '追加切り抜き';
  sMnAppendCopy = '追加コピー';
  sMnDelete = '削除';
  sMnToHalfKana = 'ﾊﾝｶｸに変換';
  sMnToHalfKanaSyn = 'ハンカクに変換';
  sMnToHiragana = '全角ひらがなに変換';
  sMnToKatakana = '全角カタカナに変換';
  sMnTabToSpace = 'TAB -> 空白';
  sMnTabToSpaceSyn = 'TAB -> 空白 変換';
  sMnSpaceToTab = '空白 -> TAB';
  sMnSpaceToTabSyn = '空白 -> TAB 変換';
  sMnIndent = 'インデント';
  sMnOutdent = '逆インデント';
  sMnMinimap = 'ミニマップ';
  sMnPreview = 'プレビュー';
  sMnPrint = '印刷...';
  { F. 確認・入力・エラーのメッセージ }
  sUnsavedTitle = '未保存の変更';
  sUnsavedLine1 = '%s は変更されています。';
  sUnsavedLine2 = '保存しますか？（いいえ = 保存せずに閉じる）';
  sGoToLineTitle = '行へ移動';
  sGoToLinePrompt = '行番号（1〜%d）';
  sErrCp932 = 'CP932(Shift_JIS)で表現できない文字が含まれています。Encoding を UTF-8 に変更してください。';
  sErrEditorHtml = 'editor.html が見つかりません: ';
  sErrMonacoLoader = 'Monaco の vs\loader.js が見つかりません: ';
  sErrPreviewHtml = 'preview.html が見つかりません: ';
  sErrPrintDialog = '印刷ダイアログを表示できませんでした';
  sErrPageRange = 'Pages[%d]: ページの番号が範囲外です（ページの数 %d）';
  sErrAlreadyOpen = 'そのファイルは別のタブで開いています: ';
  sErrFileNotFound = 'ファイルが見つかりません: ';
  sErrOpenOtherWindow = '別のウィンドウで開けませんでした: ';
  sErrMoveOtherWindow = 'ほかのウィンドウへ移せませんでした';
  sErrNoPrintPage = '印刷するページがありません';
  sErrPreviewBinder = 'TCMPreviewBinder.Attach: エディタまたはプレビューが nil です';
  sErrTabBinder = 'TCMTabBinder.Attach: エディタが nil です';
  sErrIniMissing = 'WebView2.ini が見つかりません: ';
  sErrWebView2Start = 'WebView2 を起動できません';
  { G. TCTabBrowser }
  sTbClose = '閉じる';
  sTbNew = '新規作成';
  sTbTabTitle = 'タブ %d';
  { H. TCPageControl・TCSideBar・TCTitleBar }
  sPcNew = '新しいタブ';
  sPcClose = 'タブを閉じる';
  sPcRename = 'タブ名の変更';
  sPcNewPage = '新しいタブ';
  sPcErrParent = '%s の親にできるのは TCPageControl だけです（%s は指定できません）';
  sSbErrParent = 'TCSideBarPage は TCSideBar の上にだけ置けます';
  sTitleErrOnlyOne = 'TCTitleBar は1つのフォームに1つだけ置けます';
  { H2. TCExpandPanel }
  sEpErrChild = 'TCExpandPanel には TCRollout だけを入れられます';
  { I. TCListView・TCTreeView }
  sLvColName = '名前';
  sLvColSize = 'サイズ';
  sLvColType = '種類';
  sLvColDate = '更新日時';
  sLvFolderType = 'フォルダ';
  sLvErrOpen = 'ファイルを開けませんでした。エラーコード: ';
  sLvErrBadChars = 'ファイル名に以下の文字は使用できません:';
  sLvViewLarge = '大アイコン(&R)';
  sLvViewSmall = '小アイコン(&N)';
  sLvViewList = '一覧(&L)';
  sLvViewDetail = '詳細(&D)';
  sLvSortName = '名前(&N)';
  sLvSortSize = 'サイズ(&S)';
  sLvSortType = '種類(&T)';
  sLvSortDate = '更新日時(&D)';
  sLvSortAsc = '昇順(&A)';
  sLvSortDesc = '降順(&E)';
  sLvMenuView = '表示(&V)';
  sLvMenuSort = '並べ替え(&O)';
  sLvMenuNewFolder = '新規フォルダー(&N)';
  sLvMenuNewText = '新規テキスト ドキュメント(&T)';
  sLvMenuPaste = '貼り付け(&P)';
  sTvQuickAccess = 'クイックアクセス';
  sTvNetwork = 'ネットワーク';
  sTvErrBadChars = 'フォルダ名に以下の文字は使用できません:';
  { J. TCBookmark }
  sBmMenuTextOpen = 'Text開く';
  sBmMenuTextOpenNew = 'Text新しいタブで開く';
  sBmMenuBrowserOpen = 'Browserで開く';
  sBmMenuBrowserOpenNew = 'Browserで新しいタブで開く';
  sBmMenuEdit = 'ブックマークを編集';
  sBmMenuDelete = 'ブックマークを削除';
  sBmMenuCut = '切取り';
  sBmMenuCopy = 'コピー';
  sBmMenuPaste = '貼り付け';
  sBmMenuAddBookmark = 'ブックマークを追加';
  sBmMenuAddFolder = 'フォルダーを追加';
  sBmMenuAddSeparator = '区切り線';
  sBmMenuImport = 'インポート...';
  sBmMenuExport = 'エクスポート...';
  sBmSearchHint = 'ブックマークを検索';
  sBmFileMissing = 'ファイルがありません：%s';
  sBmUnsaved = '保存されていない変更があります。新しいタブで開きますか？';
  sBmDeleteFolder = 'フォルダー「%s」と中の %d 件を削除しますか？';
  sBmTooMany = '%d 件を登録しますか？';
  sBmSaveError = 'ブックマークを保存できません：%s';
  sBmLoadError = 'ブックマークを読み込めませんでした。元のファイルは %s に残しました。';
  sBmDlgAdd = 'ブックマークを追加';
  sBmDlgEdit = 'ブックマークを編集';
  sBmDlgAddFolder = 'フォルダーを追加';
  sBmDlgEditFolder = 'フォルダー名を編集';
  sBmDlgName = '名前';
  sBmDlgLocation = 'URL またはファイルパス';
  sBmNewFolder = '新しいフォルダー';
  sBmOK = 'OK';
  sBmCancel = 'キャンセル';
  sBmImportFolder = 'インポート %s';
  sBmImportNone = 'ブックマークが見つかりませんでした。';
  sBmImportError = 'インポートできません：%s';
  sBmExportError = 'エクスポートできません：%s';
  sBmOpenError = '開けません：%s';
  sBmHtmlFilter = 'ブックマーク HTML (*.html;*.htm)|*.html;*.htm|すべてのファイル (*.*)|*.*';
  { K. TCFileTree }
  sFtMenuCopy = 'コピー';
  sFtMenuCut = '切取り';
  sFtMenuPaste = '貼付け';
  sFtMenuRename = '名前の変更';
  sFtMenuDelete = '削除';
  sFtMenuShowInExplorer = 'エクスプローラーで表示';
  sFtMenuCopyPath = 'パスのコピー';
  sFtMenuNewFolder = 'フォルダ作成';
  sFtMenuTextOpen = 'text開く';
  sFtMenuTextOpenNew = 'text新規タブで開く';
  sFtMenuSide = '横に並べて表示';
  sFtMenuWebOpen = 'Web開く';
  sFtMenuWebOpenNew = 'Web新規タブで開く';
  sFtMenuOpenProgram = 'プログラムで開く';
  sFtMenuShowHidden = '隠しファイルを表示';
  sFtMenuWindowsMenu = 'windowsメニュー';
  sFtErrBadChars = 'ファイル名・フォルダー名に以下の文字は使用できません:';
  sFtErrCreateFolder = 'フォルダーを作れませんでした：%s';
  { N. ファイルの保存 }
  sErrFileLocked = 'ほかのアプリがこのファイルを使用中で、保存できません';
  { O. TCcmd（端末） }
  sCcmdMenuCopy = 'コピー(&C)';
  sCcmdMenuPaste = '貼り付け(&P)';
  sCcmdMenuSelectAll = 'すべて選択(&A)';
  sCcmdMenuClear = '画面を消す(&L)';
  sCcmdExited = '[プロセスが終了しました（コード %d）]';
  sCcmdErrStart = 'シェルを起動できませんでした：%s';
  sCcmdErrNoPage = 'terminal.html が見つかりません：%s';
  sCcmdErrNoPty = 'この Windows には、ConPTY（擬似コンソール）がありません';
  { アドレスバー・検索ボックス・検索（TCAddressBar・TCSearchBox・TCFindFile） }
  sAddrBack = '戻る';
  sAddrForward = '進む';
  sAddrUp = '上へ';
  sAddrRefresh = '最新の情報に更新';
  sAddrRecent = '最近の場所';
  sAddrPC = 'PC';
  sAddrErrNotFound = 'フォルダーが見つかりません：%s';
  sSbHint = '%s の検索';
  sSbHintNone = '検索';
  sSbMenuContains = '部分一致(&P)';
  sSbMenuWildcard = 'ワイルドカード（* ?）(&W)';
  sSbMenuRegex = '正規表現(&R)';
  sSbMenuCase = '大文字と小文字を区別する(&C)';
  sSbMenuSub = 'サブフォルダーを含める(&S)';
  sSbMenuHidden = '隠しファイル・システムファイルを含める(&H)';
  sSbClear = '検索を消す';
  sSbStop = '検索を中止';
  sSbErrRegex = '正規表現が正しくありません：%s';
  sSbErrNoFolder = '検索するフォルダーがありません';
  sSbErrNoRoot = '検索を始めるフォルダーがありません：%s';
  sLvColFolder = 'フォルダー';
  sFfErrEmpty = '検索する名前を入力してください';
  sGrErrEmpty = '検索する文字を入力してください';
  sGrErrOutput = '結果のファイルを書けません：%s';
  sGrErrNoResult = '保存する結果がありません（結果を、ファイルへ直接書き出す設定です）';
  sImgUnsupported = '扱えない画像形式です：%s';
  sImgLoadFailed = '画像を読めません：%s';
  sImgSaveFailed = '画像を保存できません：%s';
  sImgEmpty = '保存する画像がありません';
  sImgSvgWrite = 'svg は保存できません';
  sCapNoWindow = '取り込めるウィンドウがありません';
  sCapBadRegion = '取り込む範囲が正しくありません';
  sCapFailed = '画面を取り込めません';
  sCapNoFolder = '保存先のフォルダーを作れません：%s';
  sCapEmpty = '保存する画像がありません';
  { TCaiClient：AI への回答の形の指示（AskAndWaitText・AskAndWaitMD） }
  sAiInstrText = '回答は、Markdown の記号（#、*、```、表など）を使わない、普通の文章で書いてください。';
  sAiInstrMD = '回答は、Markdown 形式で書いてください。';
  { TCaiClient：TestConnection で送る文 }
  sAiTestPrompt = 'OK とだけ答えてください。';
  { TCaiClient：テキストの添付を本文につなぐときの見出し }
  sAiFileHeader = '--- ファイル: %s ---';
  { TCaiClient：エラー }
  sAiErrBusy = '処理中です';
  sAiErrAITypeBusy = '処理中のため AIType は変更できません';
  sAiErrInputEmpty = '質問（AText）と Prompt の両方が空です';
  sAiErrPromptMissing = 'Prompt のファイルがありません: %s';
  sAiErrFileMissing = 'Files のファイルがありません: %s';
  sAiErrFileRead = 'ファイルを読めません: %s';
  sAiErrFileType = 'この形式は送れません。CSV・PDF にしてください: %s';
  sAiErrFileSize = '添付の合計が %d MB を超えています';
  sAiErrIniKey = 'WebView2.ini [%s] の %s がありません';
  sAiErrEnvMissing = '環境変数 %s がありません（WebView2.ini [%s] ApiKeyEnv）';
  sAiErrNotSupported = '%s にはまだ対応していません';
  sAiErrConnect = '接続できません（WinHTTP %d）: %s';
  sAiErrTimeout = '待ち時間（%d 秒）を過ぎました';
  sAiErrHttp = 'HTTP %d: %s';
  sAiErrBlocked = 'AI が回答を拒みました: %s';
  sAiErrParse = '回答を読み取れません: %s';
  sAiErrCanceled = '中止しました';
  sAiErrNoText = '回答の文字がありません（%s）';
  { TCaiClient：OnMessage で知らせる文 }
  sAiMsgStart = '[開始] %s %s';
  sAiMsgRetry = '[再送 %d/%d] %s（%d 秒後）';
  sAiMsgDone = '[完了] %.1f 秒';
  sAiMsgError = '[エラー] %s';
  { TCaiClient：この AI には送れない添付（Ollama は PDF を受けない など） }
  sAiErrFileAI = 'この AI には、この形式は送れません（テキスト・画像だけ）: %s';
  { TCaiClient：Ollama に接続できないとき }
  sAiErrOllamaConnect = 'Ollama に接続できません。ollama serve が動いているか確かめてください（WinHTTP %d）';
  { TCaiClient：HTTP 504（ゲートウェイの待ち時間切れ）のとき、エラーの文の最後に添える対処 }
  sAiHintGateway = 'ゲートウェイの待ち時間を過ぎました。入力を短くするか、MaxTokens を小さくするか、別のモデルを試してください';

resourcestring
  { TCStatusBar（ステータスバー） }
  sStbInsert = '挿入';   { TCStatusBar：挿入モード }
  sStbOverwrite = '上書';   { TCStatusBar：上書きモード }
  sStbPosition = '%d 行 : %d 桁';   { TCStatusBar：カーソルの行・桁 }
  sStbSelection = '選択 %d 文字 / 全 %d 行';   { TCStatusBar：選択した文字数と総行数 }
  sStbLines = '全 %d 行';   { TCStatusBar：総行数（選択なし） }
  sStbItems = '%d 個の項目';   { TCStatusBar：一覧の項目数 }
  sStbSelItems = '%d 個の項目を選択';   { TCStatusBar：一覧の選択数 }
  sStbSearching = '検索中… %d 件';   { TCStatusBar：検索中 }
  sStbFound = '%d 件';   { TCStatusBar：検索の結果 }
  sStbFoundMax = '%d 件（上限に達しました）';   { TCStatusBar：検索の結果（上限に達した） }

{ 今の言語。最初に呼ばれたとき決め、あとは同じ値を返す }
function CXLanguage: TCXLanguage;

{ 'ja' または 'en'（HTML 側へ渡す値） }
function CXLangCode: string;


{ ---- ファイルの保存（TCMonacoEditor・TCsEditor・TCSynEdit で共通） ----
  保存のために、ファイルを作り直して開く（TFileStream.Create(名前, fmCreate) の代わり）。
  fmCreate だけでは共有モードが「誰とも共有しない」になり、ウイルス対策・検索・プレビューなどが、
  書き込みを許す形でそのファイルを開いているだけでも、保存が共有違反（エラー 32）で失敗する。
  ここでは、書き込みを許す相手とは共有して開く。共有違反は 0.1 秒おき 3 回まで再試行し、
  それでも開けなければ、つかんでいるアプリ名を添えた EFCreateError にする（相手が書き込みを許さないとき）。
  使う側は、これまでどおり try ... finally で Free する。 }
function CXCreateFileShared(const AFileName: string): TFileStream;

{ ダーク表示のときの、エディタ（TCMonacoEditor・TCsEditor・TCSynEdit）の背景色。
  ダーク表示のアプリ（MetaDarkStyle など。clWindow が暗い）なら、clWindow の色（ツリー・リストなど、ほかの部品の背景と同じ色）。
  そうでなければ #1E1E1E（VS Code の色） }
function CXDarkEditorBack: TColor;

{ 上の色を '#rrggbb' にしたもの（ページ・JavaScript へ渡す形） }
function CXDarkEditorBackHex: string;

{ 分割線（TCSplitter・TCSideBar・TCPairSplitter・TCPreview の境目）の、マウスを乗せたとき・ドラッグ中の線の色。
  AColor が clHighlight（既定値）のとき、Windows の選択色が暗すぎる（明るさ 0〜255 が 80 より小さい。MetaDarkStyle で選択色を暗い灰色にしたときなど）と、
  暗い背景で見えないので、アクセントの青（#0078D4。TCMonacoEditor のタブのアクセントと同じ）にする。それ以外の色は、そのまま。
  戻り値は RGB の値（システム色ではない） }
function CXSplitLineColor(AColor: TColor): TColor;

{ そのファイルを今開いているアプリ名（'a.exe, b.exe'）。Windows の再起動マネージャーで調べる。調べられないときは '' }
function CXFileHolders(const AFileName: string): string;

implementation

uses
  SysUtils, IniFiles, Translations{$IFDEF MSWINDOWS}, Windows{$ENDIF};

{$R lang/cx.rc}

const
  { 埋め込んだ .po の名前の前につける語（CX_EN など） }
  LangResPrefix = 'CX_';

{$I lang/uCXLangLoad.inc}


function CXLanguage: TCXLanguage;
begin
  if LangCode = 'ja' then Result := cxlJa else Result := cxlEn;
end;

function CXLangCode: string;
begin
  Result := LangCode;
end;



{ ---------- ファイルの保存 ---------- }

const
  ERROR_SHARING_VIOLATION = 32;
  ERROR_LOCK_VIOLATION = 33;

type
  { 再起動マネージャー（rstrtmgr.dll）の宣言。FPC の windows ユニットには無いので、自分で宣言する }
  TRmFileTime = record
    dwLowDateTime, dwHighDateTime: LongWord;
  end;
  TRmProcessInfo = record
    dwProcessId: LongWord;
    ProcessStartTime: TRmFileTime;
    strAppName: array[0..255] of WideChar;
    strServiceShortName: array[0..63] of WideChar;
    ApplicationType: LongWord;
    AppStatus: LongWord;
    TSSessionId: LongWord;
    bRestartable: LongBool;
  end;

function RmStartSession(var pSessionHandle: LongWord; dwSessionFlags: LongWord;
  strSessionKey: PWideChar): LongWord; stdcall; external 'rstrtmgr.dll';
function RmRegisterResources(dwSessionHandle: LongWord; nFiles: LongWord; rgsFileNames: PPWideChar;
  nApplications: LongWord; rgApplications: Pointer; nServices: LongWord;
  rgsServiceNames: Pointer): LongWord; stdcall; external 'rstrtmgr.dll';
function RmGetList(dwSessionHandle: LongWord; var pnProcInfoNeeded: LongWord; var pnProcInfo: LongWord;
  rgAffectedApps: Pointer; var lpdwRebootReasons: LongWord): LongWord; stdcall; external 'rstrtmgr.dll';
function RmEndSession(dwSessionHandle: LongWord): LongWord; stdcall; external 'rstrtmgr.dll';

function CXFileHolders(const AFileName: string): string;
var
  Session, Need, Count, Reasons: LongWord;
  Key: array[0..32] of WideChar;
  FileW: UnicodeString;
  PFile: PWideChar;
  Info: array of TRmProcessInfo;
  I: Integer;
  Name: string;
begin
  Result := '';
  try
    FillChar(Key, SizeOf(Key), 0);
    if RmStartSession(Session, 0, @Key[0]) <> 0 then Exit;
    try
      FileW := UTF8Decode(AFileName);
      PFile := PWideChar(FileW);
      if RmRegisterResources(Session, 1, @PFile, 0, nil, 0, nil) <> 0 then Exit;
      Need := 0;
      Count := 0;
      Reasons := 0;
      RmGetList(Session, Need, Count, nil, Reasons);
      if Need = 0 then Exit;
      SetLength(Info, Need);
      Count := Need;
      if RmGetList(Session, Need, Count, @Info[0], Reasons) <> 0 then Exit;
      for I := 0 to Integer(Count) - 1 do
      begin
        Name := UTF8Encode(WideString(PWideChar(@Info[I].strAppName[0])));
        if Name = '' then Continue;
        if Pos(Name, Result) > 0 then Continue;           { 同じ名前は 1 回だけ }
        if Result <> '' then Result := Result + ', ';
        Result := Result + Name;
      end;
    finally
      RmEndSession(Session);
    end;
  except
    Result := '';                    { 調べられなくても、保存の失敗はそのまま伝える }
  end;
end;

function CXDarkEditorBack: TColor;
var
  C: LongInt;
begin
  C := ColorToRGB(clWindow);
  { 明るさ（0〜255）が 96 より小さければ、暗いとみなす }
  if ((C and $FF) * 299 + ((C shr 8) and $FF) * 587 + ((C shr 16) and $FF) * 114) div 1000 < 96 then
    Result := TColor(C)
  else
    Result := TColor($1E1E1E);
end;

function CXDarkEditorBackHex: string;
var
  C: LongInt;
begin
  C := LongInt(CXDarkEditorBack);
  Result := '#' + IntToHex(C and $FF, 2) + IntToHex((C shr 8) and $FF, 2) + IntToHex((C shr 16) and $FF, 2);
end;

function CXSplitLineColor(AColor: TColor): TColor;
var
  C: LongInt;
begin
  C := ColorToRGB(AColor);
  Result := TColor(C);
  if AColor = clHighlight then
    if ((C and $FF) * 299 + ((C shr 8) and $FF) * 587 + ((C shr 16) and $FF) * 114) div 1000 < 80 then
      Result := TColor($D47800);        { #0078D4 }
end;

function CXCreateFileShared(const AFileName: string): TFileStream;
var
  Attempt, Err: Integer;
  Holders: string;
begin
  Attempt := 0;
  while True do
  begin
    try
      Result := TFileStream.Create(AFileName, fmCreate or fmShareDenyNone);
      Exit;
    except
      on E: EStreamError do
      begin
        Err := GetLastOSError;
        if (Err <> ERROR_SHARING_VIOLATION) and (Err <> ERROR_LOCK_VIOLATION) then raise;
        if Attempt < 3 then
        begin
          Inc(Attempt);
          Sleep(100);                { ウイルス対策などが一瞬つかむことがあるので、少し待つ }
          Continue;
        end;
        Holders := CXFileHolders(AFileName);
        if Holders <> '' then
          raise EFCreateError.Create(sErrFileLocked + ' (' + Holders + ')')
        else
          raise EFCreateError.Create(sErrFileLocked);
      end;
    end;
  end;
end;
initialization
  LangApply;                     { 言語を決め、ja 以外なら .po で resourcestring を置き換える }
end.

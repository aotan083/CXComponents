{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData
  TCsheet のデータ層（画面を持たない）。設計書：TCsheet_DataLayer_Design.md
  段階 D1：型（セル・書式・範囲）・セルの辞書（TCsCellMap）を、uCsheet から移した。
  段階 D2：シートのデータ（TCsSheetData）に、セル・書式の表・行と列・結合の置き場を移した。
  段階 D3：値の種類・数の表示・書式コード（uCsData_value.inc。もとは uCsheet_value.inc）を移した。
  段階 D4：変化の知らせ（AddListener・Changed）と、まとめての更新（BeginUpdate・EndUpdate）。
  段階 D5：元に戻す（記録・積む・戻す・やり直す・上限・枠の固定）。
  LCL を使わない（FCL と LazUtils だけ）。uCsheet は、ここの型を同じ名前で受け直す。 }
unit uCsData;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Types, Math, DateUtils, StrUtils, Generics.Collections, GraphType,
  LazUTF8, fpjson, uCsfTypes, uCsfParse, uCsfHost, uCsfEngine, uCsfRefs, uCsPaint;

const
  CsExcelMaxRows = CsfExcelMaxRows;   // Excel と同じ行の上限（1,048,576 行）。既定
  CsNoRowLimit = CsfNoRowLimit;       // 「上限なし」（20 億行。実際はメモリの許すかぎり）
  CsMaxCols = 16384;

var
  { いまの行の上限（既定 1,048,576 行）。CsSetRowLimit で変える。読むだけにする }
  CsMaxRows: Integer absolute CsfMaxRows;

{ 画面なしで使うとき、行の上限を変える。CsSetRowLimit(CsNoRowLimit) で、上限なし（メモリの許すかぎり）。
  アプリ全体に効くので、ブックを作る前に 1 回だけ呼ぶ。画面の TCsheet は、これにかかわらず 1,048,576 行まで }
procedure CsSetRowLimit(ARows: Integer);

type
  { 色（LCL の TColor と同じ型。LazUtils の GraphType） }
  TCsColor = TGraphicsColor;

  ECsRef = class(Exception);
  ECsSort = class(Exception);
  ECsFormat = class(Exception);        // 読み込むファイルの形式が正しくない
  ECsTooLarge = class(Exception);      // xlsx・ods の行の上限（1,048,576 行）を超えて、保存できない（xls は、外のセルを書かずに報告する）

  { 検索・置換の選び方（画面の TCsheet と同じ。データ層では cfSelectionOnly は使わない：範囲を引数で渡す） }
  TCsFindOption = (cfMatchCase, cfWholeCell, cfRegExp, cfInDisplay, cfSelectionOnly);
  TCsFindOptions = set of TCsFindOption;

  { 値の種類（設計書 3.1） }
  TCsKind = (ckEmpty, ckText, ckNumber, ckBool, ckFormula, ckError);

  { 欄の並びは、大きさを詰めるため（8 バイトの欄を先に、1 バイトの欄をまとめる。段階 F4 で 48 バイト） }
  TCsCell = record
    Raw: string;        // 打ったとおりの文字（UTF-8）。年のない日付だけは、年を補う
    Num: Double;        // ckNumber の数（日付・時刻は Excel のシリアル値）。ckBool は 0 か 1。数式の結果が数・真偽のときも
    CText: string;      // 計算結果が、文字・エラーのときの文字
    Note: string;       // コメント（Excel のメモ。段階 F3）。コメントだけのセルも残す
    Link: string;       // ハイパーリンクのリンク先（段階 F4）。ブックの中は # で始める（#Sheet2!B3）
    Rich: string;       // リッチテキスト（段階 F9）：文字の一部の書式の並び（CsRichEncode の形）。ckText のときだけ。打ち直すと消える
    Style: Integer;     // 書式の表の番号
    Kind: TCsKind;
    CKind: TCsKind;     // ckFormula のとき、計算結果の種類（ckNumber・ckText・ckBool・ckError。ckEmpty は結果なし）
    SpillOf: Boolean;   // こぼれ出しの子（エンジンの持ち物。値は、アンカーの式から導かれる）
  end;

  { 書式（設計書 3.3・5.1） }
  TCsLineStyle = (lsNone, lsThin, lsMedium, lsThick, lsDashed, lsDotted, lsDouble, lsHair, lsMediumDashed, lsDashDot,
    lsMediumDashDot, lsDashDotDot, lsMediumDashDotDot, lsSlantDashDot);
  TCsBorder = record
    Style: TCsLineStyle;
    Color: TCsColor;
  end;
  TCsHAlign = (haGeneral, haLeft, haCenter, haRight, haFill, haJustify, haCenterContinuous, haDistributed);
  TCsVAlign = (vaTop, vaMiddle, vaBottom, vaJustify, vaDistributed);
  TCsUnderline = (ulNone, ulSingle, ulDouble, ulSingleAccounting, ulDoubleAccounting);
  TCsFontScript = (fvNormal, fvSuperscript, fvSubscript);
  { 塗りつぶしの模様（xlsx の patternType）。solid 以外は、前景色の一様な塗りで近似して描く }
  TCsFillPattern = (fpSolid, fpMediumGray, fpDarkGray, fpLightGray, fpDarkHorizontal, fpDarkVertical, fpDarkDown,
    fpDarkUp, fpDarkGrid, fpDarkTrellis, fpLightHorizontal, fpLightVertical, fpLightDown, fpLightUp, fpLightGrid,
    fpLightTrellis, fpGray125, fpGray0625);
  TCsNumCategory = (ncGeneral, ncNumber, ncCurrency, ncAccounting, ncDate, ncTime, ncPercent, ncText, ncCustom);

  TCsStyle = record
    FontName: string;           // '' は、シートの Font の名前
    FontSize: Double;           // 0 は、シートの Font の大きさ（ポイント。10.5 のような小数）
    Bold, Italic, Strike: Boolean;
    Underline: TCsUnderline;
    FontScript: TCsFontScript;  // 上付き・下付き（持つだけ）
    FontColor: TCsColor;          // clDefault は、シートの Font の色
    FillColor: TCsColor;          // 塗りつぶしの前景色。clNone は、塗りつぶしなし
    FillBack: TCsColor;           // 塗りつぶしの背景色（模様があるときだけ。持つだけ）
    FillPattern: TCsFillPattern;
    HAlign: TCsHAlign;
    VAlign: TCsVAlign;
    Wrap: Boolean;
    Indent: Integer;            // 字下げ（0〜250）
    ShrinkToFit: Boolean;       // 縮小して全体を表示
    Rotation: Integer;          // 文字の回転 0〜180、255＝縦書き（持つだけ）
    ReadingOrder: Integer;      // 0 文脈・1 左から・2 右から（持つだけ）
    NumCategory: TCsNumCategory;
    NumFormat: string;          // Excel の書式コード（設計書 18.4）。'' は標準
    Borders: array[0..3] of TCsBorder;   // 0 左・1 上・2 右・3 下
    Diagonal: TCsBorder;        // 斜めの線（持つだけ）
    DiagUp, DiagDown: Boolean;
    Unlocked, FormulaHidden: Boolean;    // セルの保護（持つだけ。xlsx の locked の反対）
  end;

  TCsStyleField = (spFontName, spFontSize, spBold, spItalic, spUnderline, spStrike, spFontColor, spFill,
    spHAlign, spVAlign, spWrap, spNumber, spBorderLeft, spBorderTop, spBorderRight, spBorderBottom,
    spFontScript, spIndent, spShrink, spRotation, spReadingOrder, spFillPattern, spDiagonal, spProtection);
  TCsStyleFields = set of TCsStyleField;

  { 書式の変更：Fields に入っている項目だけを変える }
  TCsStylePatch = record
    Fields: TCsStyleFields;
    Style: TCsStyle;
  end;

  { 範囲（0 から。両端を含む） }
  TCsRange = record
    Col1, Row1, Col2, Row2: Integer;
  end;

  { 条件付き書式（段階 F5。TCsheet_TestSpec.md 31 章） }
  TCsCondKind = (cfCellIs, cfExpression, cfTop10, cfAverage, cfDuplicate, cfUnique, cfText, cfBlanks, cfNoBlanks,
    cfErrors, cfNoErrors, cfColorScale, cfDataBar, cfIconSet);
  TCsCondOp = (coBetween, coNotBetween, coEqual, coNotEqual, coGreater, coLess, coGreaterEqual, coLessEqual,
    coContains, coNotContains, coBeginsWith, coEndsWith);
  TCsScaleKind = (skMin, skMax, skNum, skPercent, skPercentile);
  TCsScalePoint = record
    Kind: TCsScaleKind;
    Value: Double;
    Color: TCsColor;
    Gt: Boolean;                 // アイコンセットの境：値より大きい（既定は、値以上）
  end;
  { アイコンセットの種類（xlsx の名前と同じ順。段階 F5 の残り） }
  TCsIconSet = (is3Arrows, is3ArrowsGray, is3Flags, is3TrafficLights1, is3TrafficLights2, is3Signs, is3Symbols, is3Symbols2,
    is4Arrows, is4ArrowsGray, is4RedToBlack, is4Rating, is4TrafficLights, is5Arrows, is5ArrowsGray, is5Rating, is5Quarters);
  TCsCondRule = record
    Range: TCsRange;
    Kind: TCsCondKind;
    Op: TCsCondOp;               // cfCellIs（間〜以下）・cfText（含む〜終わる）
    F1, F2: string;              // 式（= なし）。範囲の左上から見た相対の番地
    Text: string;                // cfText の文字
    Rank: Integer;               // cfTop10 の順位（％のときは ％）
    Bottom, Percent: Boolean;    // cfTop10：下位・％
    Below, EqualAvg: Boolean;    // cfAverage：平均より下・平均を含む
    StopIfTrue: Boolean;
    Format: TCsStylePatch;       // spFontColor・spBold・spItalic・spUnderline・spStrike・spFill だけ
    ScaleN: Integer;             // cfColorScale の点の数（2・3）・cfDataBar は 2（最小・最大）・cfIconSet はアイコンの数（3〜5）
    Scale: array[0..4] of TCsScalePoint;
    BarColor: TCsColor;          // cfDataBar の棒の色
    BarMinLen, BarMaxLen: Integer;   // cfDataBar の棒の長さ（セルの幅の ％。最小の値・最大の値のとき）
    Icons: TCsIconSet;           // cfIconSet の種類
    Reverse: Boolean;            // cfIconSet：アイコンの順を逆に
    HideValue: Boolean;          // cfDataBar・cfIconSet：値（文字）を描かない
  end;
  { セルに描く棒とアイコン（TCsSheetData.CondVisualAt） }
  TCsCondVisual = record
    HasBar: Boolean;
    BarLen: Double;              // 棒の長さ（セルの幅に対する 0〜1）
    BarColor: TCsColor;
    HasIcon: Boolean;
    Icons: TCsIconSet;
    IconIndex: Integer;          // 0 が、いちばん小さい値（悪い）の側
    HideValue: Boolean;
  end;
  TCsCondRules = array of TCsCondRule;
  { 規則ごとの覚え（統計・コンパイルした式） }
  TCsCondCache = record
    Gen: Integer;                // 数えたときの世代（-1 は、まだ）
    Comp1, Comp2: TObject;       // F1・F2 のコンパイル（エンジンのプールの持ち物）
    Compiled: Boolean;
    Eng: TObject;                // コンパイルしたエンジン（ブックが変われば、コンパイルし直す）
    Nums: array of Double;       // 範囲の数（小さい順）
    Keys: array of string;       // 範囲の空でない値の鍵（並べたもの。重複・一意）
    Avg, Cut: Double;            // 平均・上位（下位）の境
    Pt: array[0..4] of Double;   // カラースケール・データバー・アイコンセットの点の値
  end;

  PCsCell = ^TCsCell;
  TCsIntArray = array of Integer;
  TCsInt64Array = array of Int64;
  { セルの置き場の 1 つ（キー = 行 * CsMaxCols + 列） }
  TCsCellPair = record
    Key: Int64;
    Value: TCsCell;
  end;
  PCsCellPair = ^TCsCellPair;
  { 1 行のセル（列の小さい順。N 個を使う） }
  TCsCellRow = record
    N: Integer;
    Items: array of TCsCellPair;
  end;
  PCsCellRow = ^TCsCellRow;
  TCsCellMap = class;
  { Pairs の、たどり方（行の順・行の中は列の順。たどる間に、足す・消すをしない） }
  TCsPairEnum = class
  private
    FMap: TCsCellMap;
    FRow, FIdx: Integer;
    FCur: PCsCellPair;
  public
    constructor Create(AMap: TCsCellMap);
    function GetEnumerator: TCsPairEnum;
    function MoveNext: Boolean;
    property Current: PCsCellPair read FCur;
  end;
  { セルの置き場（段階 P1。TCsheet_DataLayer_Design.md 4.2）：行の並び（番号で直接引く）と、行の中は列の順の配列（2 分探索）。
    使い方は、前の辞書（TDictionary<Int64, TCsCell>）と同じ名前。Keys・Pairs は、行の順・行の中は列の順。
    Find の指す先は、その行に、足す・消すをするまで使える }
  TCsCellMap = class
  private
    FRows: array of PCsCellRow;        // 行 → その行のセル（なければ nil）
    FRowEnd: Integer;                  // 使っている行の数（いちばん下の行 + 1 まで）
    FCount: Integer;
    function RowOf(ARow: Integer; ACreate: Boolean): PCsCellRow;
    function GetCell(const AKey: Int64): TCsCell;
    procedure SetCell(const AKey: Int64; const AValue: TCsCell);
  public
    type
      PDictionaryPair = PCsCellPair;   // 前の辞書と同じ名前（Pp^.Key・Pp^.Value）
    destructor Destroy; override;
    procedure Clear;
    { キーのセルを指す（ないときは nil） }
    function Find(const AKey: Int64): PCsCell;
    function TryGetValue(const AKey: Int64; out AValue: TCsCell): Boolean;
    function ContainsKey(const AKey: Int64): Boolean;
    procedure Add(const AKey: Int64; const AValue: TCsCell);
    procedure AddOrSetValue(const AKey: Int64; const AValue: TCsCell);
    { AddOrSetValue と同じに置いて、置いた所を返す（呼んだ側が、写さずに欄を直せる） }
    function Put(const AKey: Int64; const AValue: TCsCell): PCsCell;
    procedure Remove(const AKey: Int64);
    function Keys: TCsInt64Array;      // 全部のキー（行の順・行の中は列の順）。写しなので、たどりながら変えてもよい
    function Pairs: TCsPairEnum;       // 写さずに、中をたどる（for Pp in Cells.Pairs do …）
    { 行の中を、直接見る（行 ARow の、列 ACol1 以上の最初の位置。行がなければ nil） }
    function RowAt(ARow: Integer): PCsCellRow; inline;
    function RowEnd: Integer; inline;
    function LowerCol(ARowP: PCsCellRow; ACol: Integer): Integer;
    { 行（列）全体の挿入・削除で、セルをまとめてずらす（1 つずつ消して足さない。2026-12-06）。
      挿入：AAt から後ろを ACount だけ下（右）へ。ALimit 以上に押し出されたセルは消す（呼ぶ側が、中身のないことを確かめる）。
      削除：AAt から ACount 個の行（列）を消し、後ろを詰める }
    procedure ShiftRowsBulk(AAt, ACount, ALimit: Integer; AInsert: Boolean);
    procedure ShiftColsBulk(AAt, ACount, ALimit: Integer; AInsert: Boolean);
    property Count: Integer read FCount;
    property Items[const AKey: Int64]: TCsCell read GetCell write SetCell; default;
  end;
  TCsCellMapBase = TCsCellMap;
  TCsIntMap = specialize TDictionary<Integer, Integer>;
  TCsStyleMap = specialize TDictionary<string, Integer>;

  { 元に戻す記録（設計書 13章）：変えたものの、前と後 }
  TCsCellEnt = record
    Key: Int64;
    HadB, HasA: Boolean;
    B, A: TCsCell;
  end;
  TCsIntEnt = record
    Kind, Key: Integer;
    HadB, HasA: Boolean;
    B, A: Integer;
  end;
  { 他のシートの式の、前の文字と後の文字（行列の挿入・削除で、他のシートの参照を直したとき） }
  TCsForeignEnt = record
    Sheet: TObject;
    Key: Int64;
    OldRaw, NewRaw: string;
  end;
  { 段階 F9：画像。セル（Col, Row）の左上から DX, DY（点。拡大 100 %）の所に、Width × Height（点）で置く }
  TCsImage = record
    Data: RawByteString;        // ファイルの中身（png・jpeg・gif・bmp）
    Ext: string;                // 'png' 'jpeg' 'gif' 'bmp'
    Name: string;
    Col, Row, DX, DY, Width, Height: Integer;
    Layer: Integer;             // この画像より下にある浮かぶ物（TCsObj）の数。0 は、物の全部より下（前からの動き）。画像どうしは、番号の順（G4）
  end;
  TCsImages = array of TCsImage;
  { 名前の定義の、前の文字と後の文字（行列の挿入・削除で、名前の参照を直したとき。E15） }
  TCsNameEnt = record
    Name: string;
    Scope: Integer;
    OldText, NewText: string;
  end;
  { 拡張 S1（設計書 TCsheet_Extension_Design.md 3.3）：印刷の設定。シートごと。割り付けと描くのは、印刷のパッケージ }
  TCsPaperSize = (psA4, psA3, psA5, psB4, psB5, psLetter, psLegal);
  TCsPageSetup = record
    Paper: TCsPaperSize;
    Landscape: Boolean;                  // 横
    MarginLeft, MarginRight, MarginTop, MarginBottom: Double;   // 余白（cm）
    MarginHeader, MarginFooter: Double;  // ヘッダー・フッターの位置（用紙の端から。cm）
    Scale: Integer;                      // 倍率（10〜400 %）。FitWide・FitTall が 0 のときに使う
    FitWide, FitTall: Integer;           // 「横 FitWide × 縦 FitTall ページに合わせる」（0 は使わない。片方だけ 0 は、その向きは決めない）
    CenterH, CenterV: Boolean;           // ページの中央に置く（横・縦）
    HeaderLeft, HeaderCenter, HeaderRight: string;   // ヘッダー（Excel と同じ差し込み：&P ページ番号・&N ページ数・&D 日付・&T 時刻・&A シート名・&F ファイル名）
    FooterLeft, FooterCenter, FooterRight: string;
    RowBreaks, ColBreaks: TIntegerDynArray;          // 手で入れた改ページ（この行・列の前で改ページ。0 から。小さい順）
    PrintGrid, PrintHeadings: Boolean;   // 枠線・行と列の見出しを印刷する
    OverThenDown: Boolean;               // ページの順：True は右へ、それから下へ。False（既定）は下へ、それから右へ
  end;
  { 拡張 S1（3.2）：浮かぶ物の、元に戻すの記録。シートごとに、全部の物の JSON の文字の並び（前・後） }
  TCsObjEnt = record
    Sheet: TObject;                      // TCsSheetData
    B, A: TStringArray;
  end;
  TCsUndoRec = class
  public
    Foreign: array of TCsForeignEnt;
    NF: Integer;
    NameEnts: array of TCsNameEnt;
    Cells: array of TCsCellEnt;
    NC: Integer;
    Ints: array of TCsIntEnt;
    NI: Integer;
    Id: Integer;
    Weight: Integer;
    HasMerge: Boolean;                 // 結合の一覧が変わった（前・後の全部を持つ）
    MB, MA: array of TCsRange;
    HasCond: Boolean;                  // 条件付き書式の規則が変わった（段階 F5。前・後の全部を持つ）
    CB, CA: TCsCondRules;
    HasImg: Boolean;                   // 画像の一覧が変わった（段階 F9。前・後の全部を持つ）
    IB, IA: TCsImages;
    ObjEnts: array of TCsObjEnt;       // 拡張 S1：浮かぶ物が変わったシート（前・後の全部を持つ）
    HasPage: Boolean;                  // 拡張 S1：印刷の設定が変わった
    PB, PA: TCsPageSetup;
  end;
  TCsKeyIdx = specialize TDictionary<Int64, Integer>;

  { 構造の操作（段階 D7） }
  TCsBorderPreset = (bpNone, bpOutline, bpAll, bpTop, bpBottom, bpLeft, bpRight);
  TCsShift = (shRight, shDown, shEntireRow, shEntireCol);              // 挿入・削除のずらし方
  TCsFillDir = (fdDown, fdRight, fdUp, fdLeft);
  { シートの表示（段階 F9）：表示・非表示（タブに出ない）・とても非表示（Excel の veryHidden。再表示の一覧にも出ない） }
  TCsSheetVisibility = (svVisible, svHidden, svVeryHidden);
  { シートの保護（段階 F9）：保護したシートで、許すこと（Excel の sheetProtection の項目と同じ） }
  TCsProtectOption = (poSelectLocked, poSelectUnlocked, poFormatCells, poFormatColumns, poFormatRows, poInsertColumns,
    poInsertRows, poInsertHyperlinks, poDeleteColumns, poDeleteRows, poSort, poAutoFilter);
  TCsProtectOptions = set of TCsProtectOption;
  { 並べ替えのキー（段階 F9）：行の並べ替えなら列の番号、列の並べ替え（ByCols）なら行の番号。どちらもシートの番号（0 から） }
  TCsSortSpec = record
    Index: Integer;
    Ascending: Boolean;
  end;
  { リッチテキスト（段階 F9）：文字の一部（Start から Len 文字。文字はコードポイントで数える。0 から）の書式。
    HasFont が False の並びは、セルの書式のまま }
  TCsRichRun = record
    Start, Len: Integer;
    HasFont: Boolean;
    FontName: string;           // '' は、セルの書式のフォント
    FontSize: Double;           // 0 は、セルの書式の大きさ
    Bold, Italic, Strike: Boolean;
    Underline: TCsUnderline;
    Script: TCsFontScript;
    Color: TCsColor;            // CsClDefault は、セルの書式の色
  end;
  TCsRichRuns = array of TCsRichRun;
  TCsSortOptions = record
    Keys: array of TCsSortSpec;  // 先のキーが優先
    HasHeader: Boolean;          // 初めの行（列）は見出しで、動かさない
    MatchCase: Boolean;          // 大文字と小文字を区別する（同じ文字なら小文字が先）
    ByCols: Boolean;             // 列を並べ替える（左から右）
  end;
  { 段階 F6：フィルハンドルの種類（自動・コピー・連続データ・書式だけ・書式なし） }
  TCsAutoFillMode = (afAuto, afCopy, afSeries, afFormats, afNoFormats);                         // フィルの向き（下へ・右へ・上へ・左へ）
  { 段階 F6 の残し：連続データの作成（Excel の「連続データ」の画面）。種類は加算・乗算・日付・オートフィル、日付の単位は日・週日・月・年 }
  TCsSeriesType = (stLinear, stGrowth, stDate, stAutoFill);
  TCsDateUnit = (duDay, duWeekday, duMonth, duYear);
  TCsSeriesOptions = record
    ByRows: Boolean;             // True：行ごと（右へ）。False：列ごと（下へ）
    SeriesType: TCsSeriesType;
    DateUnit: TCsDateUnit;       // 日付のときの単位
    Step: Double;                // 増分値（乗算は掛ける数。日付は単位の数）
    HasStop: Boolean;            // 停止値を使う
    StopValue: Double;
    Trend: Boolean;              // 傾向の予測（加算・乗算だけ。範囲の数から直線・指数の近似で埋め、元の値も置き換える）
  end;

  { 変化の知らせ（段階 D4）：何が変わったか（まとめたときは、合わせたもの） }
  TCsDataChange = (dcCells, dcStyle, dcStructure, dcSize, dcMerge, dcNames);
  TCsDataChanges = set of TCsDataChange;
  TCsSheetData = class;
  TCsSheetList = array of TCsSheetData;    // シートの並び（段階 D8：ファイルの読み書きで、シートの順を渡す）
  TCsDataNotify = procedure(AData: TCsSheetData; AKinds: TCsDataChanges; const ARange: TCsRange) of object;
  { 数式（段階 D6） }
  TCsWorkbook = class;
  TCsCircularNotify = procedure(AData: TCsSheetData; ACol, ARow: Integer) of object;
  TCsSheetNotify = procedure(AData: TCsSheetData) of object;
  { シートが加わるブックを決める（画面の TCsheet が、TCsheetBook のブックを渡す）。なければ、自分のブック }
  TCsBookQuery = function(AData: TCsSheetData; ACreate: Boolean): TCsWorkbook of object;
  { 書く前の式の検査（False なら、書かない） }
  TCsFormulaCheck = function(const ARaw: string; ACol, ARow: Integer): Boolean of object;

  { 拡張 S1（設計書 TCsheet_Extension_Design.md 3.2）：シートの上に浮かぶ物（図形・グラフ）の土台。
    種類ごとに子のクラスを作り、CsRegisterObjKind で登録する。位置は画像と同じ：セル（Col, Row）の左上から
    DX, DY（点＝拡大 100 % の画素。xlsx の 9525 EMU）の所に、Width × Height（点）。
    中身は JSON で持てること（.cxls・元に戻す・写すに使う）。 }
  TCsPointFs = array of TCsPointF;
  TCsObj = class;
  TCsObjs = array of TCsObj;
  TCsObj = class
  public
    Kind: string;                      // 種類の名前（'shape' 'chart' など）。登録した名前
    Name: string;
    Col, Row, DX, DY, Width, Height: Integer;
    constructor Create; virtual;
    { 写し（中身ごと）。既定は JSON を通して作る }
    function Clone: TCsObj; virtual;
    { JSON に書く・JSON から読む。kind・name・位置は土台が書く。子は DoSave・DoLoad で自分の中身を }
    procedure SaveJson(AObj: TJSONObject);
    procedure LoadJson(AObj: TJSONObject);
    function ToJsonText: string;
    procedure DoSave(AObj: TJSONObject); virtual;
    procedure DoLoad(AObj: TJSONObject); virtual;
    { R（ポイント）に描く。ABook は値を集めるのに使う（なければ nil） }
    procedure Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook); virtual;
    { 行・列の挿入と削除・シート名の変更などで、範囲の参照を直す（CsfAdjustFormula を使う）。AHome は物のあるシートの名前。
      変えたら True。既定は何もしない }
    function AdjustRefs(const AEdit: TCsfEdit; const AHome: string): Boolean; virtual;
    { ボタン列の書式（文字・色・配置）が効くか。効く物は、今の書式を FormatStyle で返し、ApplyFormat で受ける。
      既定は効かない }
    { 端点を持つ線（図形の直線・矢印の線）。枠の対角線で、FlipH・FlipV で向きを決める（始点は、既定で左上）。
      端点は、別の物（Name で指す）の接続点（1 上・2 右・3 下・4 左の辺の中央）にくっつけられる }
    function IsLineObj: Boolean; virtual;
    function EndsFlip(out AFlipH, AFlipV: Boolean): Boolean; virtual;
    procedure SetEndsFlip(AFlipH, AFlipV: Boolean); virtual;
    function GetEndLink(AEnd: Integer; out AName: string; out ASite: Integer): Boolean; virtual;   // AEnd：0 始点・1 終点
    procedure SetEndLink(AEnd: Integer; const AName: string; ASite: Integer); virtual;
    { 画面の操作の口（G2。図形が使う。座標は、枠の左上を 0, 0 とする、幅 W・高さ H のポイント）。既定は、回転なし・つまみなし。
      RotDeg：回転（度）。SetRotDeg：回転を決める。CanRotate が False の物は、回転のつまみを出さない。
      FormToFrame：形の中の位置を、反転・回転した枠の位置にする。HitFrame：枠の位置が物の上か。
      RotHandleFrame・RotFromFrame：回転のつまみの位置と、点からの角度。AdjHandle*：変形のつまみ（黄色）の数・位置・動かして値を変える }
    { つなぎの口（G3）：接続点は、1 から数える番号。規格の cxnLst と同じ並び（xlsx の idx + 1）。
      SiteCount：数。SitePos：位置（枠の左上が 0, 0 のポイント。回転・反転のあと）と、線が出ていく向き（度。3 時が 0、時計回りが正）。
      既定は、4 辺の中央（1 上・2 左・3 下・4 右）。ConnPolyline：折れ線・曲線の線なら、その形の点の並び（枠の位置）を返して True }
    function SiteCount(W, H: Double): Integer; virtual;
    function SitePos(ASite: Integer; W, H: Double; out X, Y, Ang: Double): Boolean; virtual;
    function ConnPolyline(W, H: Double; out APts: TCsPointFs): Boolean; virtual;
    procedure SetConnVert(AVert: Boolean); virtual;                  // 折れ線・曲線の線：縦から出るか（くっつけ先の向きで、本体が決める）
    { グループ（G4）：IsGroup が True なら、UngroupChildren が、中身の写し（位置は、グループの左上が原点の点：DX・DY・Width・Height。
      Col・Row は使わない）を返す。グループの枠の大きさに合わせて広げ縮めてある }
    function IsGroup: Boolean; virtual;
    function XlsxIdCount: Integer; virtual;                          // xlsx に書くときに使う、図の中の番号の数（既定 1。グループは中身の分も）
    function UngroupChildren(out AChildren: TCsObjs): Boolean; virtual;
    function CanRotate: Boolean; virtual;
    function RotDeg: Double; virtual;
    procedure SetRotDeg(AValue: Double); virtual;
    procedure FormToFrame(AX, AY, W, H: Double; out OX, OY: Double); virtual;
    function HitFrame(AX, AY, W, H: Double): Boolean; virtual;
    procedure RotHandleFrame(W, H: Double; out OX, OY: Double); virtual;
    function RotFromFrame(AX, AY, W, H: Double; ASnap: Boolean): Double; virtual;
    function AdjHandleCount(W, H: Double): Integer; virtual;
    function AdjHandleFrame(I: Integer; W, H: Double; out OX, OY: Double): Boolean; virtual;
    function SetAdjHandle(I: Integer; AX, AY, W, H: Double): Boolean; virtual;
    function AcceptsFormat: Boolean; virtual;
    function FormatStyle: TCsStyle; virtual;
    { APatch の Fields にある項目だけを受ける。変えたら True }
    function ApplyFormat(const APatch: TCsStylePatch): Boolean; virtual;
  end;
  TCsObjClass = class of TCsObj;
  { 登録されていない種類の物：JSON をそのまま持ち、書き戻す。灰色の枠と知らせの文字を描く }
  TCsObjRaw = class(TCsObj)
  public
    Json: string;                      // 読んだ JSON（kind などを含む全部）
    procedure DoSave(AObj: TJSONObject); override;
    procedure DoLoad(AObj: TJSONObject); override;
    procedure Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook); override;
  end;

  { シートのデータ（段階 D2：画面の TCsheet から、置き場を移した。D3 からは、操作もここに移す）。
    いまは、中身を公開の欄として持つ（TCsheet が、FData を通して読み書きする） }
  TCsSheetData = class
  private
    FListeners: array of TCsDataNotify;
    FUpdate: Integer;                    // BeginUpdate の深さ
    FPendKinds: TCsDataChanges;          // まとめている間に変わったもの
    FPendRange: TCsRange;
    procedure CondReset;
    procedure CondPrepare(AIdx: Integer);
    function CondFormulaValue(AIdx, AWhich, ACol, ARow: Integer): TCsfValue;
    function CondScaleColor(AIdx, ACol, ARow: Integer; out AColor: TCsColor): Boolean;
    procedure CondRemoveWhere(const ARange: TCsRange; AInside: Boolean);
  public
    Cells: TCsCellMap;
    Styles: array of TCsStyle;           // 書式の表（0 は標準）
    StyleCount: Integer;
    StyleIndex: TCsStyleMap;             // 書式の内容 → 番号
    RowStyle, ColStyle: TCsIntMap;       // 行・列全体の書式
    SheetStyle: Integer;                 // シート全体の書式
    ColW, RowH: TCsIntMap;               // 変えた列幅・行高（拡大前）
    HidCols, HidRows: TCsIntMap;         // 非表示の列・行
    DefW, DefH: Integer;                 // 既定の列幅・行高（拡大前の画素）
    UsedCol, UsedRow: Integer;           // 使っている範囲の右下（-1 は、ない）
    UsedValid: Boolean;                  // UsedCol・UsedRow が正しい（False なら、数え直す）
    AutoH: TCsIntMap;                    // 内容に合わせた行高（拡大前）。手で決めた行は RowH
    FitRows: TCsIntMap;                  // 折り返し・大きな文字のセルがある（かもしれない）行
    Merges: array of TCsRange;           // 結合セル（重ならない）
    MergeCount: Integer;
    { 元に戻す（段階 D5）。記録の中身は、セル・行と列の値（種類 0〜8）・結合。他のシートの式と名前の定義は、TCsheet が足す }
    UndoList, RedoList: Classes.TList;   // TCsUndoRec の並び（最後が新しい）
    CurRec: TCsUndoRec;                  // 記録中（BeginRecord〜EndRecord の、いちばん外）
    JDepth, ImportDepth: Integer;        // 記録の入れ子の深さ・読み込み中（記録しない）の深さ
    UndoLimit: Integer;                  // 記録の数の上限（0 は記録しない）
    UndoWeight: Int64;                   // 段階 P3：UndoList の記録の重さ（Weight）の合計
    CellIdx, IntIdx: TCsKeyIdx;          // 記録中に、すでに覚えたセル・値
    Ver, CurVer, BaseVer, SavedVer: Integer;  // 記録の通し番号・今の番号・一番古い所の番号・保存したときの番号
    FrozenRows, FrozenCols: Integer;     // 枠の固定（ファイルに残し、元に戻せるので、データに持つ）
    { 数式（段階 D6）。シートは、ブック（TCsWorkbook。数式エンジンのホスト）に加わって、式を計算する }
    Name: string;                        // シートの名前（式の参照に使う）
    Owner: TObject;                      // 画面のシート（TCsheet）。画面なしなら nil
    RowCount, ColCount: Integer;         // シートの行・列の数（既定 1000・26）
    FormulasEnabled: Boolean;            // 式を計算する（既定 True）
    Book: TCsWorkbook;                   // いま加わっているブック（なければ nil）
    OwnBook: TCsWorkbook;                // ブックに入らないシートの、自分のブック（所有）
    SheetId: Integer;                    // ブックの中の、シートの通し番号（-1 は、加わっていない）
    Bad: specialize TDictionary<Int64, string>;      // エンジンに登録していない式（構文の誤り・未対応の形）：セル → 式の文字
    SpillLoad: specialize TDictionary<Int64, Int64>; // 読み込んだアンカー：セル → こぼれ出しの大きさ（行・列・固定）
    FormulaFit: TCsIntMap;               // 式の結果が変わって、高さを合わせる行（画面が測る）
    CircHit: Boolean;                    // 循環参照を見つけた
    NoSync: Boolean;                     // セルを置いても、エンジンに伝えない（結果を直接入れるとき）
    ShowGridLines, ShowHeaders: Boolean; // 目盛線・行と列の見出しを表示する（ファイルに残すので、データに持つ。段階 D8）
    OnNeedBook: TCsBookQuery;
    OnCircular: TCsCircularNotify;
    OnFormulaResults: TCsSheetNotify;    // 式の結果が変わった（あれば、これを呼ぶ。なければ、FormulaFit を捨てて dcCells を知らせる）
    function GetBook(ACreate: Boolean): TCsWorkbook;
    procedure JoinBook(ABook: TCsWorkbook; AResync: Boolean);
    procedure LeaveBook;
    procedure ReleaseBook;               // 消す前に：ブックから外れ、自分のブックを消す
    procedure FormulaSync(ACol, ARow: Integer; ARefresh: Boolean = True);   // セルの内容が変わった：エンジンの式・依存を合わせる
    procedure FormulaSyncKey(AKey: Int64; ARefresh: Boolean = True);
    procedure FormulaResync(ACalc: Boolean; out ABad, AUnres: Integer);     // シートの式を、全部、登録し直す
    procedure HiddenChanged;             // 行の非表示が変わった（SUBTOTAL・AGGREGATE）
    function SpillInfo(ACol, ARow: Integer; out ARows, ACols: Integer; out AFixed: Boolean): Boolean;
    procedure FormulaResultsChanged;
    function StyleNeedsFit(AId: Integer): Boolean;                     // 折り返し・大きな文字（行の高さを測る）
    function UsedRange: TCsRange;
    function SpillAnchor(ACol, ARow: Integer; out AAnchorCol, AAnchorRow: Integer): Boolean;   // こぼれ出しの子なら、アンカーの番地
    { ACell に、Cells の中のセル（Find の指す先）を、そのまま渡さない（置き場が広がると、指す先が無効になる。写してから渡す） }
    procedure PutCell(ACol, ARow: Integer; const ACell: TCsCell);       // セルを置く（記録・エンジンへの通知もする）
    { 打った文字を、セルに書く（TCsheet 設計書 4 章）。内容が変わったら True。AToday が 0 なら、今日 }
    function WriteCell(ACol, ARow: Integer; const AText: string; AToday: TDateTime = 0; ACheck: TCsFormulaCheck = nil): Boolean;
    { 1 つの操作（段階 D7）。BeginOp〜EndOp の間の変更が、1 つの元に戻す記録・1 回の知らせ・1 回の計算になる（入れ子にできる） }
  public
    UpdOn: Boolean;                      // いちばん外の BeginOp で、エンジンの BeginUpdate をした
    OnRecorded: TCsSheetNotify;          // 記録を積んだ（画面：変更の印・OnChanged）
    OnModify: TCsSheetNotify;            // 記録に載らない変更（他のシートの操作で、このシートの式が直った）
    { 変わったセルの範囲：いちばん外の操作（BeginOp〜EndOp。取り込みなら BeginImport〜EndImport）で変わったセル
      （式の結果が変わったセルも含む）を囲む、いちばん小さい範囲。終わりに OnChangedRange で知らせる }
    ChgOn: Boolean;                      // ChgR に範囲がある
    ChgR: TCsRange;
    OnChangedRange: TCsSheetNotify;
    procedure NoteChange(ACol1, ARow1, ACol2, ARow2: Integer);
    procedure NoteRecChange(R: TCsUndoRec);  // 元に戻す・やり直しで変わる範囲を、記録から足す
    procedure FireChange;                // 範囲があれば知らせて、空にする
    procedure BeginOp;
    procedure EndOp;
    procedure MarkModified;
    procedure CheckRange(const ARange: TCsRange);           // シートの外なら ECsRef
    { 式の参照（段階 D7） }
    function TransCell(const X: TCsCell; ADC, ADR: Integer): TCsCell;
    { 段階 P2：(ACol, ARow) にあるセル X を、(ADC, ADR) ずらして写す。式は、エンジンの木から文字を作る（読み直さない） }
    function TransCellAt(ACol, ARow: Integer; const X: TCsCell; ADC, ADR: Integer): TCsCell;
    procedure AdjustOwn(const E: TCsfEdit; AJournal: TCsSheetData);
    procedure AdjustFormulas(const E: TCsfEdit);
    { 段階 P2：構造の変更（行・列の挿入と削除・セルのずらし）で、式を、エンジンの木のまま直す（ShiftCells が使う）。
      名前の定義も直す。文字が変わった式は、データの文字も揃え、元に戻す記録に載せる }
    procedure ShiftFormulas(const E: TCsfEdit);
    procedure AdjustNameDefs(D: TCsWorkbook; const E: TCsfEdit);
    procedure RecordForeign(ASheet: TCsSheetData; AKey: Int64; const AOld, ANew: string);
    procedure ApplyForeign(const AEnt: TCsForeignEnt; AUndo: Boolean);
    function RenameOwn: Boolean;
    { 元に戻す・やり直す（データ・数式。画面なしでも使える） }
    procedure ApplyRec(ARec: TCsUndoRec; AUndo: Boolean);
    function Undo: Boolean;
    function Redo: Boolean;
    { 構造の操作（段階 D7） }
    procedure ShiftMap(AKind: Integer; AMap: TCsIntMap; AAt, ACount, ALimit: Integer; AInsert: Boolean);
    function ShiftCells(const ARange: TCsRange; AShift: TCsShift; AInsert: Boolean): Boolean;
    function InsertCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
    function DeleteCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
    function SortRange(const ARange: TCsRange; AKeyCol: Integer; AAscending, AHasHeader: Boolean): Boolean;
    function SortRangeEx(const ARange: TCsRange; const AOptions: TCsSortOptions): Boolean;   // 段階 F9：複数のキー
    { 検索・置換・移動（画面なしでも使える。uCsData_find.inc）。範囲を渡さないものは、シート全体 }
    function FindCell(const AText: string; AOptions: TCsFindOptions; const ARange: TCsRange;
      AFromCol, AFromRow: Integer; out ACol, ARow: Integer): Boolean;
    function CountMatches(const AText: string; AOptions: TCsFindOptions; const ARange: TCsRange): Int64; overload;
    function CountMatches(const AText: string; AOptions: TCsFindOptions): Int64; overload;
    function ReplaceAll(const AFind, ARepl: string; AOptions: TCsFindOptions; const ARange: TCsRange): Int64; overload;
    function ReplaceAll(const AFind, ARepl: string; AOptions: TCsFindOptions): Int64; overload;
    function MoveRange(const ASource: TCsRange; ADestCol, ADestRow: Integer): Boolean;
    function Fill(const ARange: TCsRange; ADir: TCsFillDir): Boolean;
    function AutoFill(const ASource, ATarget: TCsRange; AMode: TCsAutoFillMode = afAuto): Boolean;   // 段階 F6
    function AutoFillDownTarget(const ASource: TCsRange; out ATarget: TCsRange): Boolean;
    function AutoFillCtrlMode(const ASource: TCsRange; AVertical: Boolean): TCsAutoFillMode;
    function SeriesDefaults(const ARange: TCsRange): TCsSeriesOptions;                       // 段階 F6 の残し：画面の既定
    function FillSeries(const ARange: TCsRange; const AOpt: TCsSeriesOptions): Boolean;      // 連続データの作成（変えたら True）
    function FindMerge(ACol, ARow: Integer): Integer;
    function ExpandMerges(const ARange: TCsRange): TCsRange;
    function MergeRange(const ARange: TCsRange; out AMerged: TCsRange): Boolean;
    function UnmergeRange(const ARange: TCsRange; out AHit: TCsRange): Boolean;
    procedure PatchCell(ACol, ARow: Integer; const APatch: TCsStylePatch);
    procedure ApplyStyleCore(const ARange: TCsRange; const APatch: TCsStylePatch);
    procedure ApplyStyle(const ARange: TCsRange; const APatch: TCsStylePatch);
    procedure SideOf(ACol, ARow, ASide: Integer; AStyle: TCsLineStyle; AColor: TCsColor);
    procedure BorderCore(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TCsColor);
    procedure ApplyBorder(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TCsColor);
    procedure ClearContents(const ARange: TCsRange);
    procedure ClearFormats(const ARange: TCsRange);
    procedure ClearAll(const ARange: TCsRange);
    { コメント（段階 F3。TCsheet_TestSpec.md 29 章）。セルに持つので、挿入・削除・並べ替え・元に戻すで一緒に動く }
    { リッチテキスト（段階 F9）。並びは、文字の長さに合わせて整える（すき間は書式なしの並びで埋める）。
      書式のある並びがなければ、ふつうの文字。文字のセルだけ }
    function RichAt(ACol, ARow: Integer): TCsRichRuns;
    function HasRich(ACol, ARow: Integer): Boolean;
    procedure SetRichText(ACol, ARow: Integer; const AText: string; const ARuns: TCsRichRuns);   // 1 つの操作
    function CommentAt(ACol, ARow: Integer): string;
    procedure SetComment(ACol, ARow: Integer; const AText: string);   // '' で消す。1 つの操作
    procedure ClearComments(const ARange: TCsRange);
    function CommentCount: Integer;
    function HasComments(const ARange: TCsRange): Boolean;
    { ハイパーリンク（段階 F4。TCsheet_TestSpec.md 30 章）。セルに持つ。HyperlinkTarget は、開くときのリンク先（HYPERLINK の式も） }
    function HyperlinkAt(ACol, ARow: Integer): string;
    function HyperlinkTarget(ACol, ARow: Integer): string;
    procedure SetHyperlink(ACol, ARow: Integer; const ATarget: string);   // '' で消す。1 つの操作
    procedure ClearHyperlinks(const ARange: TCsRange);
    function HyperlinkCount: Integer;
    function HasHyperlinks(const ARange: TCsRange): Boolean;
    { 条件付き書式（段階 F5。TCsheet_TestSpec.md 31 章）。足す・消すは、それぞれ 1 つの操作 }
    procedure AddCondRule(const ARule: TCsCondRule);         // いちばん先に足す
    procedure DeleteCondRule(AIndex: Integer);
    procedure ClearCondRules(const ARange: TCsRange);        // 範囲に重なる規則を消す
    function CondRuleCount: Integer;
    function CondRule(AIndex: Integer): TCsCondRule;
    function HasCondRules(const ARange: TCsRange): Boolean;
    function CondMatch(AIndex, ACol, ARow: Integer): Boolean; // 規則が、そのセルに合う（カラースケールは、数のセル）
    function CondStyleAt(ACol, ARow: Integer): TCsStyle;      // セルの書式に、合った規則の書式を重ねたもの
    function CondVisualAt(ACol, ARow: Integer; out AVis: TCsCondVisual): Boolean;   // データバー・アイコンセット（なければ False）
    procedure SetCondRules(const ARules: TCsCondRules);       // 読み込み：全部を置き換える（記録しない）
    procedure RecordCond;                          // 規則の一覧を変える前に呼ぶ
    procedure FinishCond(R: TCsUndoRec);           // 記録の終わり：後の規則を持ち、前と同じなら、記録から外す
    procedure ApplyConds(ARec: TCsUndoRec; AUndo: Boolean);
    procedure ShiftConds(AVert, AInsert: Boolean; AL, AN, ACnt, ABA, ABB: Integer; const AEd: TCsfEdit);
    procedure SetHidden(AIsCol: Boolean; const ARange: TCsRange; AHide: Boolean);
    procedure ResizeSheet(ARows, ACols: Integer);
    procedure FreeUndoList(AList: Classes.TList);
    procedure BeginRecord;                         // 1 つの操作の始まり（入れ子にできる。いちばん外が 1 つの記録）
    function EndRecord: Boolean;                   // 終わり。記録を積んだら True
    function FinishRecord: Boolean;
    procedure RecordCell(AKey: Int64);             // 変える前に呼ぶ：セルの、変える前の状態を覚える
    procedure RecordInt(AKind, AKey: Integer);     // 行と列の値（0 行の書式・1 列の書式・2 列幅・3 行高・4 非表示の列・5 非表示の行・6 シートの書式・7 固定の行・8 固定の列）
    procedure RecordMerge;                         // 結合の一覧を変える前に呼ぶ
    function IntRead(AKind, AKey: Integer; out AValue: Integer): Boolean;
    procedure IntWrite(AKind, AKey: Integer; AHas: Boolean; AValue: Integer);
    procedure TrimUndo;
    procedure SetUndoLimit(AValue: Integer);
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    procedure ClearUndo(AModified: Boolean);
    procedure BeginImport;
    procedure EndImport;
    { 戻す：PopUndo → ApplyCells・ApplyInts・ApplyMerges（前の状態）→ PushRedo。やり直す：PopRedo → Apply（後の状態）→ PushUndo }
    function PopUndo: TCsUndoRec;
    procedure PushRedo(ARec: TCsUndoRec);
    function PopRedo: TCsUndoRec;
    procedure PushUndo(ARec: TCsUndoRec);
    procedure ApplyCells(ARec: TCsUndoRec; AUndo: Boolean);
    procedure ApplyInts(ARec: TCsUndoRec; AUndo: Boolean);
    procedure ApplyMerges(ARec: TCsUndoRec; AUndo: Boolean);
    { 書式の表（段階 D3） }
    function CellKey(ACol, ARow: Integer): Int64; inline;
    function StyleIdOf(const AStyle: TCsStyle): Integer;            // 同じ内容の書式の番号。なければ、表に足す
    function PatchId(AId: Integer; const APatch: TCsStylePatch): Integer;  // AId の書式に、APatch の項目を重ねた書式の番号
    function BaseStyleId(ACol, ARow: Integer): Integer;              // 行 → 列 → シートの順に、あるもの
    function StyleIdAt(ACol, ARow: Integer): Integer;                // セルの書式の番号（セルがなければ BaseStyleId）
    function StyleAt(ACol, ARow: Integer): TCsStyle;
    { セルの読み書き（段階 D9。TCsheet と同じ名前）。書くと 1 つの操作（1 回で元に戻せる）。シートの外に書くと ECsRef }
    function GetCell(ACol, ARow: Integer): string;                    // 打った文字（シートの外・空なら ''）
    procedure SetCell(ACol, ARow: Integer; const AText: string);
    function GetCellA1(const ARef: string): string;
    procedure SetCellA1(const ARef, AText: string);
    function CellKind(ACol, ARow: Integer): TCsKind;                  // 打った値の種類（式は ckFormula）
    function CellNum(ACol, ARow: Integer): Double;                    // 数（式は、計算の結果の数）
    function CellText(ACol, ARow: Integer): string;                   // 表示の文字（書式を当てたもの。式は結果）
    property Cell[ACol, ARow: Integer]: string read GetCell write SetCell; default;
    property CellA1[const ARef: string]: string read GetCellA1 write SetCellA1;   // 'B3' のような番地
    constructor Create;
    destructor Destroy; override;
    { 変化の知らせ（段階 D4）。データ層は、描き直さない。受け手（画面）が、知らせを受けて決める }
    procedure AddListener(AProc: TCsDataNotify);
    procedure RemoveListener(AProc: TCsDataNotify);
    { 変わったことを知らせる。BeginUpdate〜EndUpdate の間は、範囲と種類を合わせておき、EndUpdate で 1 回だけ知らせる }
    procedure Changed(AKind: TCsDataChange; const ARange: TCsRange);
    procedure BeginUpdate;
    procedure EndUpdate;
    function Updating: Boolean;
  public
    { 段階 F5：条件付き書式。欄は、終わりに置く（前からの欄の位置を変えない。計算の速さが変わったため） }
    CondRules: TCsCondRules;             // 規則（0 がいちばん先）
    CondCount: Integer;
  private
    FCondCache: array of TCsCondCache;   // 規則ごとの覚え（規則が変わったら、作り直す）
    FCondGen: Integer;                   // シートが変わるたびに増やす（統計を数え直す）
  public
    { 段階 F9：シートの表示（非表示・とても非表示。ファイルに残す）。元に戻すの記録はしない }
    Visibility: TCsSheetVisibility;
    { 段階 F9：シートの保護。ProtectHash は Excel の 16 ビットのハッシュ（16 進 4 桁。パスワードなしは空） }
    SheetProtected: Boolean;
    ProtectAllow: TCsProtectOptions;
    ProtectHash: string;
    { 段階 F9：画像（描く順。後ろほど上）。足す・動かす・消すは、それぞれ 1 つの操作 }
    Images: TCsImages;
    function ImageCount: Integer;
    function AddImage(const AImg: TCsImage): Integer;
    procedure SetImage(AIndex: Integer; const AImg: TCsImage);       // 動かす・大きさを変える
    procedure DeleteImage(AIndex: Integer);
    procedure SetImages(const AImages: TCsImages);                    // 読み込み：全部を置き換える（記録しない）
    procedure RecordImages;
    procedure FinishImages(R: TCsUndoRec);
    procedure ApplyImages(ARec: TCsUndoRec; AUndo: Boolean);
    procedure ShiftImages(AVert, AInsert: Boolean; AL, AN, ACnt: Integer);
  public
    { 拡張 S1（3.2）：浮かぶ物（描く順。後ろほど上）。シートが所有する。足す・変える・消す・順を変えるは、それぞれ 1 つの操作 }
    Objs: TCsObjs;
    function ObjCount: Integer;
    function AddObj(AObj: TCsObj): Integer;                           // AObj はシートのものになる
    procedure SetObj(AIndex: Integer; AObj: TCsObj);                  // 入れ替える（前のものは消す。AObj はシートのものになる）
    procedure DeleteObj(AIndex: Integer);
    { 物を、まとめて入れ替える（1 つの操作。元に戻せる）：ARemove の番号の物を消し、AAdd を、消したあとの並びの AAt 番に入れる。
      AAdd はシートのものになる。グループ化（何個かを 1 つに）と、グループ化を外す（1 つを何個かに）に使う }
    procedure ReplaceObjs(const ARemove: array of Integer; const AAdd: array of TCsObj; AAt: Integer);
    { 画像と物を 1 本にした重なりの順を変える（1 つの操作。元に戻せる）。AOp：0 最背面・1 1 つ背面へ・2 1 つ前面へ・3 最前面。
      画像は、番号の順に並べ直し、Layer を付け直す }
    procedure MoveZ(AIsImage: Boolean; AIndex, AOp: Integer);
    procedure MoveObj(AFrom, ATo: Integer);                           // 重なりの順を変える（ATo の位置へ）
    procedure SetObjs(const AObjs: TCsObjs);                          // 読み込み：全部を置き換える（記録しない。前のものは消す）
    procedure ClearObjs;                                              // 記録しないで、全部消す
    function ObjsToStrings: TStringArray;                             // 全部の物の JSON
    procedure ObjsFromStrings(const A: TStringArray);                 // JSON から作り直す（記録しない）
    procedure RecordObjs(ASheet: TCsSheetData);                       // 記録中なら、ASheet の物の今を覚える（1 回だけ）
    procedure FinishObjs(R: TCsUndoRec);
    procedure ApplyObjs(ARec: TCsUndoRec; AUndo: Boolean);
    procedure ShiftObjs(AVert, AInsert: Boolean; AL, AN, ACnt: Integer);
    procedure AdjustObjRefs(D: TCsWorkbook; const E: TCsfEdit);       // ブックの全シートの物の参照を直す
  public
    { 拡張 S1（3.3）：印刷の設定（印刷範囲・見出しの繰り返しは、名前 _xlnm.Print_Area・_xlnm.Print_Titles） }
    PageSetup: TCsPageSetup;
    procedure SetPageSetup(const AValue: TCsPageSetup);               // 元に戻せる
    procedure RecordPage;
    procedure FinishPage(R: TCsUndoRec);
    procedure ApplyPage(ARec: TCsUndoRec; AUndo: Boolean);
    procedure ShiftBreaks(AVert, AInsert: Boolean; AL, AN: Integer);
    function PrintArea: string;                                       // 'Sheet1!$A$1:$D$20'（なければ ''）
    procedure SetPrintArea(const ARef: string);                       // '' で消す
    function PrintTitles: string;                                     // '$1:$2' や 'Sheet1!$1:$2,Sheet1!$A:$A'（なければ ''）
    procedure SetPrintTitles(const ARef: string);
  end;

  { ブックのデータ（段階 D6）：シートのデータの並びと、数式エンジン（1 つ）。エンジンから見た「ホスト」で、
    シートのセルを読み、結果を書く。シート番号は、加わった順の通し番号（並べ替え・削除で変わらない） }
  TCsWorkbook = class(TCsfHost)
  private
    FSheets: array of TCsSheetData;
    FOwned: Classes.TList;               // NewSheet で作ったシート（所有）
    FEngine: TCsfEngine;
    FWrites: Int64;
  public
    Disposing: Boolean;
    constructor Create;
    destructor Destroy; override;
    function AddSheet(ASheet: TCsSheetData): Integer;
    function NewSheet(const AName: string): TCsSheetData;   // シートを作って加える（ブックが所有）
    function HasSheet(ASheet: TObject): Boolean;
    function SheetAt(AId: Integer): TCsSheetData;
    procedure RemoveSheet(AId: Integer);
    function SheetList: TCsSheetList;                        // 加わっているシート（番号の順）
    procedure DropSheet(ASheet: TCsSheetData);               // ブックから外す。NewSheet で作ったものは、消す
    function SheetCount: Integer; override;
    function SheetIndexOf(const AName: string): Integer; override;
    function SheetName(AIndex: Integer): string; override;
    function GetValue(ASheet, ACol, ARow: Integer): TCsfValue; override;
    procedure SheetSize(ASheet: Integer; out ACols, ARows: Integer); override;
    function SpillSupported: Boolean; override;
    function SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer): Boolean; override;
    procedure SpillSet(ASheet, ACol, ARow: Integer; const AValue: TCsfValue; AAnchorCol, AAnchorRow: Integer); override;
    procedure SpillRelease(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer); override;
    function FormatNumber(ANum: Double; const AFmt: string): string; override;
    function IsRowHidden(ASheet, ARow: Integer): Boolean; override;
    function IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean; override;
    procedure EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer; AProc: TCsfEnumProc); override;
    procedure SetResult(ASheet, ACol, ARow: Integer; const AValue: TCsfValue); override;
    procedure CircularFound(ASheet, ACol, ARow: Integer); override;
    procedure FormulaChanged; override;
    property Engine: TCsfEngine read FEngine;
    property Writes: Int64 read FWrites;
  public
    { 段階 F9：ブックの保護（シートの構成：足す・消す・名前・移動・非表示を止める）。BookHash はシートの保護と同じハッシュ }
    LockStructure: Boolean;
    BookHash: string;
  end;

const
  { 段階 F9：シートの保護で、はじめに許すこと（Excel と同じ：セルを選ぶことだけ） }
  CsDefaultProtect = [poSelectLocked, poSelectUnlocked];
  { 許すことの名前（xlsx の sheetProtection の属性名。.csheet でも使う） }
  CsProtectNames: array[TCsProtectOption] of string = ('selectLockedCells', 'selectUnlockedCells', 'formatCells',
    'formatColumns', 'formatRows', 'insertColumns', 'insertRows', 'insertHyperlinks', 'deleteColumns', 'deleteRows',
    'sort', 'autoFilter');
  { LCL の Graphics と同じ値（データ層は LCL を使わない） }
  CsClBlack = TCsColor($000000);
  CsClNone = TCsColor($1FFFFFFF);
  CsClDefault = TCsColor($20000000);

function CsRange(ACol1, ARow1, ACol2, ARow2: Integer): TCsRange;
{ シートの全体（0, 0 〜 CsMaxCols - 1, CsMaxRows - 1） }
function CsAllRange: TCsRange;
function CsDefaultStyle: TCsStyle;
function CsPatch(AFields: TCsStyleFields): TCsStylePatch;
function CsSameCell(const A, B: TCsCell): Boolean;
{ =HYPERLINK(第 1 引数, …) の式なら True と、第 1 引数の文字（段階 F4） }
function CsHyperlinkArg(const ARaw: string; out AArg: string): Boolean;
{ 書式の内容を表す文字（同じ内容の書式を、1 つにまとめるための鍵） }
function CsStyleKey(const S: TCsStyle): string;
{ 条件付き書式（段階 F5） }
const
  CsCondKindNames: array[TCsCondKind] of string = ('cellIs', 'expression', 'top10', 'aboveAverage', 'duplicateValues',
    'uniqueValues', 'text', 'containsBlanks', 'notContainsBlanks', 'containsErrors', 'notContainsErrors', 'colorScale',
    'dataBar', 'iconSet');
  CsIconSetNames: array[TCsIconSet] of string = ('3Arrows', '3ArrowsGray', '3Flags', '3TrafficLights1', '3TrafficLights2',
    '3Signs', '3Symbols', '3Symbols2', '4Arrows', '4ArrowsGray', '4RedToBlack', '4Rating', '4TrafficLights', '5Arrows',
    '5ArrowsGray', '5Rating', '5Quarters');
  CsIconCounts: array[TCsIconSet] of Integer = (3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 5, 5, 5, 5);
  CsCondOpNames: array[TCsCondOp] of string = ('between', 'notBetween', 'equal', 'notEqual', 'greaterThan', 'lessThan',
    'greaterThanOrEqual', 'lessThanOrEqual', 'containsText', 'notContains', 'beginsWith', 'endsWith');
  CsScaleKindNames: array[TCsScaleKind] of string = ('min', 'max', 'num', 'percent', 'percentile');
function CsCondRule(AKind: TCsCondKind; const ARange: TCsRange): TCsCondRule;   // 既定の値を入れた規則
procedure CsSetIcons(var R: TCsCondRule; ASet: TCsIconSet);                      // アイコンセットの種類と、等分の ％ の境
function CsCondRuleText(const R: TCsCondRule): string;                          // 比べるための文字
function CsRangeText(const R: TCsRange): string;                                // A1:B5（1 つのセルは A1）
function CsRangeFromText(const AText: string; out R: TCsRange): Boolean;

type
  { 書式コードの 1 区切り（TCsheet 設計書 18.4） }
  TCsSec = record
    Body: string;           // 整えた本体：「"…"」の文字・数字の記号・日付の記号（#1 は General）
    HasCond: Boolean;
    CondOp: Integer;        // 0 =、1 <>、2 <、3 <=、4 >、5 >=
    CondVal: Double;
    Color: TCsColor;        // CsClNone：色なし
    IsDate: Boolean;
  end;
  TCsSecs = array of TCsSec;

const
  { 型を決めて持つ（$codepage utf8 の文字の定数は、そのままだと長さが UTF-16 で数えられる） }
  CsSY: string = '年';
  CsSM: string = '月';
  CsSD: string = '日';
  CsSEn: string = '円';
  CsSYen: string = '¥';

var
  CsFS: TFormatSettings;      // 小数点は「.」・桁区切りは「,」（ロケールに依らない）

function CsRGB(R, G, B: Byte): TCsColor; inline;
{ 10 進の文字を、Double にする。Val は、きちんと丸める（StrToFloat は、まれに数ビット違う）。ロケールに依らず、小数点は「.」 }
function CsTryFloat(const S: string; out AValue: Double): Boolean;
function IsDigits(const S: string): Boolean;
function CsIsErrorText(const AUpper: string): Boolean;
{ 打った文字から、値の種類と、表示の書式（分類・コード）を決める（TCsheet 設計書 4 章） }
procedure CsParseInput(const AText: string; AToday: TDateTime; AIsText: Boolean; out ACell: TCsCell;
  out ACat: TCsNumCategory; out AFmt: string);
function CsGeneral(ANum: Double): string;
function SplitSections(const AFmt: string): TStringDynArray;
function CsSections(const AFmt: string): TCsSecs;
function CsFormatNumber(ANum: Double; const AFmt: string): string;
function CsCellText(const ACell: TCsCell; const AStyle: TCsStyle): string;
function CsCellTextC(const ACell: TCsCell; const AStyle: TCsStyle; out AColor: TCsColor): string;
function CsFormatValue(ANum: Double; const AFmt: string; out AColor: TCsColor): string;
function CsFormatText(const AText, AFmt: string; out AColor: TCsColor): string;
function CsDateTimeToSerial(ADate: TDateTime): Double;
function CsSerialToDateTime(ASerial: Double): TDateTime;
function CsColWidthToPx(AChars: Double; ADigitW: Integer = 7): Integer;
{ 並べ替えの決め（段階 F9） }
function CsSortSpec(AIndex: Integer; AAscending: Boolean = True): TCsSortSpec;
{ 保護のパスワード（段階 F9）：Excel の古い 16 ビットのハッシュ（16 進 4 桁）。空のパスワードは空。CsPasswordOk は、ハッシュが空なら何でも通す }
function CsPasswordHash(const APassword: string): string;
function CsPasswordOk(const AHash, APassword: string): Boolean;
{ 画像（段階 F9） }
function CsImageInfo(const AData: RawByteString; out AExt: string; out AWidth, AHeight: Integer): Boolean;
function CsImageMime(const AExt: string): string;
function CsMakeImage(const AData: RawByteString; ACol, ARow: Integer): TCsImage;     // 形式が分からなければ ECsFormat
function CsLoadImageFile(const AFileName: string; ACol, ARow: Integer): TCsImage;
function CsSameImage(const A, B: TCsImage): Boolean;
{ 拡張 S1：浮かぶ物の種類の登録と、JSON から作る（登録されていない種類は TCsObjRaw） }
{ グループにする作り手（図形のパッケージが登録する）。AChildren（同じ原点からの DX・DY・Width・Height を持つ物）を持つグループを返す。
  入れられない物（グラフなど）があれば nil（AChildren は消さない）。入れたら、AChildren の物はグループのものになる }
type
  TCsGroupMaker = function(const AChildren: TCsObjs): TCsObj;
procedure CsRegisterGroupMaker(AMaker: TCsGroupMaker);
function CsMakeGroup(const AChildren: TCsObjs): TCsObj;

procedure CsRegisterObjKind(const AKind: string; AClass: TCsObjClass);
function CsFindObjKind(const AKind: string): TCsObjClass;
function CsObjFromJson(AObj: TJSONObject): TCsObj;
function CsObjFromJsonText(const S: string): TCsObj;
{ 拡張 S1：印刷の設定 }
function CsDefaultPageSetup: TCsPageSetup;
function CsSamePageSetup(const A, B: TCsPageSetup): Boolean;
function CsIsDefaultPageSetup(const A: TCsPageSetup): Boolean;
function CsPageSetupToJson(const A: TCsPageSetup): TJSONObject;
function CsPageSetupFromJson(AObj: TJSONObject): TCsPageSetup;
function CsPaperName(APaper: TCsPaperSize): string;                    // 'A4' など（JSON に書く名前）
function CsPaperFromName(const S: string; out APaper: TCsPaperSize): Boolean;
procedure CsPaperSizeMM(APaper: TCsPaperSize; out AWidth, AHeight: Double);   // 縦置きの幅・高さ（mm）
{ リッチテキスト（段階 F9） }
function CsRichEncode(const ARuns: TCsRichRuns): string;
function CsRichDecode(const S: string): TCsRichRuns;
function CsRichRun(AStart, ALen: Integer): TCsRichRun;
function CsRichFontRun(AStart, ALen: Integer; ABold, AItalic: Boolean; AColor: TCsColor; ASize: Double = 0;
  const AFontName: string = ''): TCsRichRun;
function CsRichTextLen(const AText: string): Integer;
function CsRichCellText(const X: TCsCell): string;          // ckText のセルの文字（先頭の ' は除く）
function CsRichSlice(const AText: string; AStart, ALen: Integer): string;   // コードポイントで数えた一部
function CsRichRunStyle(const ACell: TCsStyle; const ARun: TCsRichRun): TCsStyle;   // 並びの文字の書式（セルの書式に重ねる）
{ 読み込んだ並びを、セルの書式に比べて短くする（セルと同じ名前・大きさ・色は省き、全部同じなら書式なし）。
  ADefName・ADefSize は、セルの書式の '' と 0 の中身。結果は、整えたもの }
function CsRichSimplify(const AText: string; const ARuns: TCsRichRuns; const ACell: TCsStyle; const ADefName: string;
  ADefSize: Double): TCsRichRuns;
function CsRichNormalize(const AText: string; const ARuns: TCsRichRuns): TCsRichRuns;
{ 段階 F9 の残し：入力で直すときの並び。長さ AOldLen の並びの APos から ADel 文字を消し、AIns 文字を入れる。
  入れた文字は、前の文字の書式（先頭なら、あとの文字の書式） }
function CsRichSplice(const ARuns: TCsRichRuns; AOldLen, APos, ADel, AIns: Integer): TCsRichRuns;
{ 長さ ALen の並びの AStart から ACount 文字の太字・斜体・下線・取り消し線（AField）を AOn にする。ACell はセルの書式 }
function CsRichSetField(const ARuns: TCsRichRuns; ALen, AStart, ACount: Integer; AField: TCsStyleField; AOn: Boolean;
  const ACell: TCsStyle): TCsRichRuns;
{ AStart から ACount 文字が、どれも AField を持つか }
function CsRichFieldAll(const ARuns: TCsRichRuns; ALen, AStart, ACount: Integer; AField: TCsStyleField;
  const ACell: TCsStyle): Boolean;
function CsSortOptions(const AKeys: array of TCsSortSpec; AHasHeader: Boolean = False; AMatchCase: Boolean = False;
  AByCols: Boolean = False): TCsSortOptions;
function CsPxToColWidth(APx: Integer; ADigitW: Integer = 7): Double;
function CsRowHeightToPx(APoints: Double): Integer;
function CsPxToRowHeight(APx: Integer): Double;
{ セル → 数式エンジンの値（段階 D6 で、画面から移した） }
procedure CsCellErrorTo(const X: TCsCell; var Result: TCsfValue);
procedure CsCellValueTo(const X: TCsCell; var Result: TCsfValue);
function CsCellValue(const X: TCsCell): TCsfValue;

implementation

uses
  uregexpr, uCsLang;

resourcestring
  rsInvalidCellReference = '番地「';
  rsMsg = '」が正しくありません';
  rsCellColumnDRowDIs = 'セル（列 %d・行 %d）は、シートの外です';
  rsUnknownPictureFormatPngJpegGif = '画像の形式が分かりません（png・jpeg・gif・bmp が使えます）';
  rsObjectJSONIsNotAnObject = '物の JSON がオブジェクトではありません';
  rsThePartToShowThisObject = 'この図を表示する部品が組み込まれていません';
  rsNoSortKey = '並べ替えのキーがありません';
  rsTheKeyRowIsOutsideThe = 'キーの行が範囲の外です';
  rsTheKeyColumnIsOutsideThe = 'キーの列が範囲の外です';
  rsARangeContainingMergedCellsCannot = '結合セルを含む範囲は、並べ替えられません';

procedure CsSetRowLimit(ARows: Integer);
begin
  CsfSetMaxRows(ARows);
end;

function CsRange(ACol1, ARow1, ACol2, ARow2: Integer): TCsRange;
begin
  Result.Col1 := Min(ACol1, ACol2);
  Result.Row1 := Min(ARow1, ARow2);
  Result.Col2 := Max(ACol1, ACol2);
  Result.Row2 := Max(ARow1, ARow2);
end;

function CsAllRange: TCsRange;
begin
  Result := CsRange(0, 0, CsMaxCols - 1, CsMaxRows - 1);
end;

function CsDefaultStyle: TCsStyle;
var
  I: Integer;
begin
  Result := Default(TCsStyle);
  Result.FontColor := CsClDefault;
  Result.FillColor := CsClNone;
  Result.FillBack := CsClNone;
  Result.VAlign := vaBottom;
  for I := 0 to 3 do Result.Borders[I].Color := CsClBlack;
  Result.Diagonal.Color := CsClBlack;
end;

function CsPatch(AFields: TCsStyleFields): TCsStylePatch;
begin
  Result.Fields := AFields;
  Result.Style := CsDefaultStyle;
end;

function CsSameCell(const A, B: TCsCell): Boolean;
begin
  Result := (A.Kind = B.Kind) and (A.Style = B.Style) and (A.Raw = B.Raw) and CompareMem(@A.Num, @B.Num, SizeOf(Double)) and
    (A.CKind = B.CKind) and (A.CText = B.CText) and (A.Note = B.Note) and (A.Link = B.Link) and (A.Rich = B.Rich);
end;

{ ---------- セルの辞書 ---------- }

{ ---------- セルの置き場（段階 P1） ---------- }

constructor TCsPairEnum.Create(AMap: TCsCellMap);
begin
  inherited Create;
  FMap := AMap;
  FRow := 0;
  FIdx := -1;
end;

function TCsPairEnum.GetEnumerator: TCsPairEnum;
begin
  Result := Self;
end;

function TCsPairEnum.MoveNext: Boolean;
var
  Rw: PCsCellRow;
begin
  while FRow < FMap.FRowEnd do
  begin
    Rw := FMap.FRows[FRow];
    if Rw <> nil then
    begin
      Inc(FIdx);
      if FIdx < Rw^.N then
      begin
        FCur := @Rw^.Items[FIdx];
        Exit(True);
      end;
    end;
    Inc(FRow);
    FIdx := -1;
  end;
  FCur := nil;
  Result := False;
end;

destructor TCsCellMap.Destroy;
begin
  Clear;
  inherited Destroy;
end;

procedure TCsCellMap.Clear;
var
  I: Integer;
begin
  for I := 0 to FRowEnd - 1 do
    if FRows[I] <> nil then Dispose(FRows[I]);
  FRows := nil;
  FRowEnd := 0;
  FCount := 0;
end;

function TCsCellMap.RowOf(ARow: Integer; ACreate: Boolean): PCsCellRow;
var
  NewLen: Integer;
begin
  if ARow < FRowEnd then
  begin
    Result := FRows[ARow];
    if (Result <> nil) or not ACreate then Exit;
  end
  else
  begin
    if not ACreate then Exit(nil);
    if ARow >= Length(FRows) then
    begin
      NewLen := Length(FRows) * 2;
      if NewLen < 64 then NewLen := 64;
      if NewLen <= ARow then NewLen := ARow + 1;
      SetLength(FRows, NewLen);               // 足した所は nil
    end;
    FRowEnd := ARow + 1;
  end;
  New(Result);
  Result^.N := 0;
  FRows[ARow] := Result;
end;

function TCsCellMap.RowAt(ARow: Integer): PCsCellRow;
begin
  if (ARow >= 0) and (ARow < FRowEnd) then Result := FRows[ARow] else Result := nil;
end;

function TCsCellMap.RowEnd: Integer;
begin
  Result := FRowEnd;
end;

procedure TCsCellMap.ShiftRowsBulk(AAt, ACount, ALimit: Integer; AInsert: Boolean);
var
  R, NewEnd, I: Integer;
  D: Int64;
  Rw: PCsCellRow;
begin
  if (ACount <= 0) or (AAt >= FRowEnd) then Exit;
  if AInsert then
  begin
    { 下へ押し出されて、ALimit を超える行は消す }
    for R := FRowEnd - 1 downto Max(AAt, ALimit - ACount) do
      if FRows[R] <> nil then
      begin
        Dec(FCount, FRows[R]^.N);
        Dispose(FRows[R]);
        FRows[R] := nil;
      end;
    NewEnd := Min(FRowEnd + ACount, ALimit);
    if Length(FRows) < NewEnd then SetLength(FRows, NewEnd);
    D := Int64(ACount) * CsMaxCols;
    for R := Min(FRowEnd, ALimit - ACount) - 1 downto AAt do
    begin
      Rw := FRows[R];
      FRows[R + ACount] := Rw;
      FRows[R] := nil;
      if Rw <> nil then
        for I := 0 to Rw^.N - 1 do Inc(Rw^.Items[I].Key, D);
    end;
    FRowEnd := NewEnd;
  end
  else
  begin
    for R := AAt to Min(AAt + ACount, FRowEnd) - 1 do
      if FRows[R] <> nil then
      begin
        Dec(FCount, FRows[R]^.N);
        Dispose(FRows[R]);
        FRows[R] := nil;
      end;
    D := Int64(ACount) * CsMaxCols;
    for R := AAt + ACount to FRowEnd - 1 do
    begin
      Rw := FRows[R];
      FRows[R - ACount] := Rw;
      FRows[R] := nil;
      if Rw <> nil then
        for I := 0 to Rw^.N - 1 do Dec(Rw^.Items[I].Key, D);
    end;
  end;
  while (FRowEnd > 0) and (FRows[FRowEnd - 1] = nil) do Dec(FRowEnd);
end;

procedure TCsCellMap.ShiftColsBulk(AAt, ACount, ALimit: Integer; AInsert: Boolean);
var
  R, I, J, C: Integer;
  Rw: PCsCellRow;
begin
  if ACount <= 0 then Exit;
  for R := 0 to FRowEnd - 1 do
  begin
    Rw := FRows[R];
    if Rw = nil then Continue;
    I := LowerCol(Rw, AAt);
    if I >= Rw^.N then Continue;
    if AInsert then
    begin
      J := I;
      while J < Rw^.N do
      begin
        C := Integer(Rw^.Items[J].Key mod CsMaxCols) + ACount;
        if C >= ALimit then Break;
        Inc(Rw^.Items[J].Key, ACount);
        Inc(J);
      end;
      { 右へ押し出されて、ALimit を超えるセルは消す（行の終わりにある） }
      for C := J to Rw^.N - 1 do Finalize(Rw^.Items[C]);
      if J < Rw^.N then
      begin
        FillChar(Rw^.Items[J], SizeOf(TCsCellPair) * (Rw^.N - J), 0);
        Dec(FCount, Rw^.N - J);
        Rw^.N := J;
      end;
    end
    else
    begin
      { 消す列 [AAt, AAt + ACount) のセルを消して、後ろを詰める }
      J := I;
      while (J < Rw^.N) and (Integer(Rw^.Items[J].Key mod CsMaxCols) < AAt + ACount) do
      begin
        Finalize(Rw^.Items[J]);
        Inc(J);
      end;
      if J > I then
      begin
        if J < Rw^.N then System.Move(Rw^.Items[J], Rw^.Items[I], SizeOf(TCsCellPair) * (Rw^.N - J));
        FillChar(Rw^.Items[Rw^.N - (J - I)], SizeOf(TCsCellPair) * (J - I), 0);
        Dec(FCount, J - I);
        Dec(Rw^.N, J - I);
      end;
      for C := I to Rw^.N - 1 do Dec(Rw^.Items[C].Key, ACount);
    end;
    if Rw^.N = 0 then
    begin
      Dispose(Rw);
      FRows[R] := nil;
    end;
  end;
  while (FRowEnd > 0) and (FRows[FRowEnd - 1] = nil) do Dec(FRowEnd);
end;

{ 行の中で、列が ACol 以上の最初の位置（なければ N） }
function TCsCellMap.LowerCol(ARowP: PCsCellRow; ACol: Integer): Integer;
var
  Lo, Hi, M: Integer;
  KC, K0, G: Int64;
begin
  Hi := ARowP^.N;
  if Hi = 0 then Exit(0);
  K0 := ARowP^.Items[0].Key;
  KC := K0 - (K0 and (CsMaxCols - 1)) + ACol;    // 同じ行の、キー（キーは 0 以上。CsMaxCols は 2 のべき）
  if K0 >= KC then Exit(0);
  { 列が詰まっていれば、位置は KC - K0。キーは増える一方なので、Items[G].Key >= KC。
    当たれば 1 回で済む（2 分探索は、行の中を飛び回り、キャッシュに乗らない） }
  G := KC - K0;
  if G < Hi then
  begin
    if ARowP^.Items[G].Key = KC then Exit(Integer(G));
    Hi := Integer(G);
  end;
  Lo := 1;
  while Lo < Hi do
  begin
    M := (Lo + Hi) shr 1;
    if ARowP^.Items[M].Key < KC then Lo := M + 1 else Hi := M;
  end;
  Result := Lo;
end;

function TCsCellMap.Find(const AKey: Int64): PCsCell;
var
  Rw: PCsCellRow;
  R, Lo, Hi, M: Integer;
begin
  Result := nil;
  if AKey < 0 then Exit;
  R := Integer(AKey div CsMaxCols);
  if R >= FRowEnd then Exit;
  Rw := FRows[R];
  if Rw = nil then Exit;
  Lo := 0;
  Hi := Rw^.N - 1;
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    if Rw^.Items[M].Key < AKey then Lo := M + 1
    else if Rw^.Items[M].Key > AKey then Hi := M - 1
    else Exit(@Rw^.Items[M].Value);
  end;
end;

function TCsCellMap.TryGetValue(const AKey: Int64; out AValue: TCsCell): Boolean;
var
  P: PCsCell;
begin
  P := Find(AKey);
  Result := P <> nil;
  if Result then AValue := P^
  else
  begin
    AValue.Raw := '';
    AValue.Kind := ckEmpty;
    AValue.Num := 0;
    AValue.Style := 0;
    AValue.CKind := ckEmpty;
    AValue.CText := '';
    AValue.SpillOf := False;
  end;
end;

function TCsCellMap.ContainsKey(const AKey: Int64): Boolean;
begin
  Result := Find(AKey) <> nil;
end;

procedure TCsCellMap.Add(const AKey: Int64; const AValue: TCsCell);
begin
  AddOrSetValue(AKey, AValue);
end;

procedure TCsCellMap.AddOrSetValue(const AKey: Int64; const AValue: TCsCell);
begin
  Put(AKey, AValue);
end;

function TCsCellMap.Put(const AKey: Int64; const AValue: TCsCell): PCsCell;
var
  Rw: PCsCellRow;
  R, Lo, Hi, M, Cap: Integer;
begin
  if AKey < 0 then raise EListError.Create('TCsCellMap: キーが正しくない');
  R := Integer(AKey div CsMaxCols);
  Rw := RowOf(R, True);
  { 行の終わりに足すことが多い（左から右へ入れる）ので、先に見る }
  if (Rw^.N = 0) or (Rw^.Items[Rw^.N - 1].Key < AKey) then Lo := Rw^.N
  else
  begin
    Lo := 0;
    Hi := Rw^.N;
    while Lo < Hi do
    begin
      M := (Lo + Hi) shr 1;
      if Rw^.Items[M].Key < AKey then Lo := M + 1 else Hi := M;
    end;
    if (Lo < Rw^.N) and (Rw^.Items[Lo].Key = AKey) then
    begin
      Rw^.Items[Lo].Value := AValue;
      Exit(@Rw^.Items[Lo].Value);
    end;
  end;
  Cap := Length(Rw^.Items);
  if Rw^.N >= Cap then
  begin
    if Cap < 4 then Cap := 4 else Cap := Cap * 2;
    SetLength(Rw^.Items, Cap);
  end;
  if Lo < Rw^.N then
  begin
    { 後ろを 1 つずらす（文字の参照の数は、動かすだけなので変えない。空いた所は、0 で埋める） }
    System.Move(Rw^.Items[Lo], Rw^.Items[Lo + 1], SizeOf(TCsCellPair) * (Rw^.N - Lo));
    FillChar(Rw^.Items[Lo], SizeOf(TCsCellPair), 0);
  end;
  Rw^.Items[Lo].Key := AKey;
  Rw^.Items[Lo].Value := AValue;
  Inc(Rw^.N);
  Inc(FCount);
  Result := @Rw^.Items[Lo].Value;
end;

procedure TCsCellMap.Remove(const AKey: Int64);
var
  Rw: PCsCellRow;
  R, Lo, Hi, M: Integer;
begin
  if AKey < 0 then Exit;
  R := Integer(AKey div CsMaxCols);
  if R >= FRowEnd then Exit;
  Rw := FRows[R];
  if Rw = nil then Exit;
  Lo := 0;
  Hi := Rw^.N - 1;
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    if Rw^.Items[M].Key < AKey then Lo := M + 1
    else if Rw^.Items[M].Key > AKey then Hi := M - 1
    else
    begin
      Finalize(Rw^.Items[M]);
      if M < Rw^.N - 1 then
        System.Move(Rw^.Items[M + 1], Rw^.Items[M], SizeOf(TCsCellPair) * (Rw^.N - 1 - M));
      FillChar(Rw^.Items[Rw^.N - 1], SizeOf(TCsCellPair), 0);
      Dec(Rw^.N);
      Dec(FCount);
      if Rw^.N = 0 then
      begin
        Dispose(Rw);
        FRows[R] := nil;
        while (FRowEnd > 0) and (FRows[FRowEnd - 1] = nil) do Dec(FRowEnd);
      end;
      Exit;
    end;
  end;
end;

function TCsCellMap.Keys: TCsInt64Array;
var
  R, I, N: Integer;
  Rw: PCsCellRow;
begin
  Result := nil;
  SetLength(Result, FCount);
  N := 0;
  for R := 0 to FRowEnd - 1 do
  begin
    Rw := FRows[R];
    if Rw = nil then Continue;
    for I := 0 to Rw^.N - 1 do
    begin
      Result[N] := Rw^.Items[I].Key;
      Inc(N);
    end;
  end;
end;

function TCsCellMap.Pairs: TCsPairEnum;
begin
  Result := TCsPairEnum.Create(Self);
end;

function TCsCellMap.GetCell(const AKey: Int64): TCsCell;
var
  P: PCsCell;
begin
  P := Find(AKey);
  if P = nil then raise EListError.Create('TCsCellMap: キーがない');
  Result := P^;
end;

procedure TCsCellMap.SetCell(const AKey: Int64; const AValue: TCsCell);
var
  P: PCsCell;
begin
  P := Find(AKey);
  if P = nil then raise EListError.Create('TCsCellMap: キーがない');
  P^ := AValue;
end;

function CsRGB(R, G, B: Byte): TCsColor;
begin
  Result := TCsColor(R or (G shl 8) or (B shl 16));
end;

function CsTryFloat(const S: string; out AValue: Double): Boolean;
var
  Code: Integer;
  T: string;
begin
  T := Trim(S);
  AValue := 0;
  if T = '' then begin Result := False; Exit; end;
  Val(T, AValue, Code);
  Result := (Code = 0) and not IsNan(AValue) and not IsInfinite(AValue);
end;

{ 全角の数字・記号を半角にし、前後の空白を除く。uCedit.CeNormalizeInput と同じ働き
  （uCedit は LCL を使うので、データ層には、同じものを持つ。直すときは、両方を直す） }
function CsNextCodePoint(const S: string; var I: Integer): Cardinal;
var
  C: Byte;
  Len, K: Integer;
begin
  C := Ord(S[I]);
  Len := 1;
  Result := C;
  if (C and $E0) = $C0 then Len := 2
  else if (C and $F0) = $E0 then Len := 3
  else if (C and $F8) = $F0 then Len := 4;
  if (Len > 1) and (I + Len - 1 <= Length(S)) then
  begin
    case Len of
      2: Result := C and $1F;
      3: Result := C and $0F;
    else
      Result := C and $07;
    end;
    for K := 1 to Len - 1 do
      Result := (Result shl 6) or (Ord(S[I + K]) and $3F);
  end
  else
    Len := 1;
  Inc(I, Len);
end;

function CsNormalizeInput(const AText: string): string;
var
  I, Start, O, K: Integer;
  C: Cardinal;
  Ascii: Boolean;

  procedure Put1(Ch: Char);
  begin
    Inc(O);
    Result[O] := Ch;
  end;

begin
  { ASCII だけなら、直す文字はない（A5：打つたびに、1 文字ずつつながない） }
  Ascii := True;
  for I := 1 to Length(AText) do
    if Ord(AText[I]) >= $80 then
    begin
      Ascii := False;
      Break;
    end;
  if Ascii then Exit(Trim(AText));
  { 直した文字は、もとのバイトの数より長くならない（全角の 3 バイト → 1・2 バイト）。はじめの長さで書く }
  SetLength(Result, Length(AText));
  O := 0;
  I := 1;
  while I <= Length(AText) do
  begin
    Start := I;
    C := CsNextCodePoint(AText, I);
    case C of
      $FF10..$FF19: Put1(Chr(Ord('0') + (Integer(C) - $FF10)));   // ０-９
      $FF0D, $2212: Put1('-');                                    // －、マイナス記号
      $FF0E: Put1('.');                                           // ．
      $FF0F: Put1('/');                                           // ／
      $FF1A: Put1(':');                                           // ：
      $FF05: Put1('%');                                           // ％
      $FF0C: Put1(',');                                           // ，
      $FFE5: begin Put1(#$C2); Put1(#$A5); end;                   // ￥ → ¥
      $3000: Put1(' ');                                           // 全角の空白
    else
      for K := Start to I - 1 do Put1(AText[K]);                 // それ以外はそのまま
    end;
  end;
  SetLength(Result, O);
  Result := Trim(Result);
end;

{$I uCsData_value.inc}

{ ---------- シートのデータ ---------- }

constructor TCsSheetData.Create;
begin
  inherited Create;
  Cells := TCsCellMap.Create;
  StyleIndex := TCsStyleMap.Create;
  RowStyle := TCsIntMap.Create;
  ColStyle := TCsIntMap.Create;
  ColW := TCsIntMap.Create;
  RowH := TCsIntMap.Create;
  HidCols := TCsIntMap.Create;
  HidRows := TCsIntMap.Create;
  AutoH := TCsIntMap.Create;
  FitRows := TCsIntMap.Create;
  UndoList := Classes.TList.Create;
  RedoList := Classes.TList.Create;
  CellIdx := TCsKeyIdx.Create;
  IntIdx := TCsKeyIdx.Create;
  UndoLimit := 100;
  DefW := 64;      // Excel の既定（8.43 文字）
  DefH := 20;      // 15 ポイント
  ShowGridLines := True;
  ShowHeaders := True;
  UsedCol := -1;
  UsedRow := -1;
  UsedValid := True;
  RowCount := 1000;
  ColCount := 26;
  FormulasEnabled := True;
  SheetId := -1;
  FormulaFit := TCsIntMap.Create;
  PageSetup := CsDefaultPageSetup;     // 拡張 S1
end;

function CsStyleKey(const S: TCsStyle): string;
var
  I: Integer;
begin
  Result := Format('%s'#1'%s'#1'%d%d%d%d'#1'%d'#1'%d'#1'%d'#1'%d'#1'%d'#1'%d'#1'%s',
    [S.FontName, FloatToStrF(S.FontSize, ffFixed, 8, 3, CsFS), Ord(S.Bold), Ord(S.Italic), Ord(S.Underline), Ord(S.Strike),
     S.FontColor, S.FillColor, Ord(S.HAlign), Ord(S.VAlign), Ord(S.Wrap), Ord(S.NumCategory), S.NumFormat]);
  if (S.FontScript <> fvNormal) or (S.Indent <> 0) or S.ShrinkToFit or (S.Rotation <> 0) or (S.ReadingOrder <> 0) or
     (S.FillPattern <> fpSolid) or S.Unlocked or S.FormulaHidden then
    Result := Result + Format(#2'%d,%d,%d,%d,%d,%d,%d,%d,%d', [Ord(S.FontScript), S.Indent, Ord(S.ShrinkToFit), S.Rotation,
      S.ReadingOrder, Ord(S.FillPattern), S.FillBack, Ord(S.Unlocked), Ord(S.FormulaHidden)]);
  if (S.Diagonal.Style <> lsNone) and (S.DiagUp or S.DiagDown) then
    Result := Result + Format(#3'%d,%d,%d,%d', [Ord(S.Diagonal.Style), S.Diagonal.Color, Ord(S.DiagUp), Ord(S.DiagDown)]);
  for I := 0 to 3 do
    if S.Borders[I].Style <> lsNone then       // 線がない辺の色は、違いにしない
      Result := Result + Format(#1'%d:%d:%d', [I, Ord(S.Borders[I].Style), S.Borders[I].Color]);
end;

function TCsSheetData.CellKey(ACol, ARow: Integer): Int64;
begin
  Result := Int64(ARow) * CsMaxCols + ACol;
end;

function TCsSheetData.StyleIdOf(const AStyle: TCsStyle): Integer;
var
  K: string;
begin
  K := CsStyleKey(AStyle);
  if StyleIndex.TryGetValue(K, Result) then Exit;
  Result := StyleCount;
  if Result >= Length(Styles) then SetLength(Styles, Max(16, Result * 2));
  Styles[Result] := AStyle;
  Inc(StyleCount);
  StyleIndex.Add(K, Result);
end;

function TCsSheetData.PatchId(AId: Integer; const APatch: TCsStylePatch): Integer;
var
  S: TCsStyle;
  I: Integer;
begin
  S := Styles[AId];
  with APatch do
  begin
    if spFontName in Fields then S.FontName := Style.FontName;
    if spFontSize in Fields then S.FontSize := Style.FontSize;
    if spBold in Fields then S.Bold := Style.Bold;
    if spItalic in Fields then S.Italic := Style.Italic;
    if spUnderline in Fields then S.Underline := Style.Underline;
    if spFontScript in Fields then S.FontScript := Style.FontScript;
    if spIndent in Fields then S.Indent := Style.Indent;
    if spShrink in Fields then S.ShrinkToFit := Style.ShrinkToFit;
    if spRotation in Fields then S.Rotation := Style.Rotation;
    if spReadingOrder in Fields then S.ReadingOrder := Style.ReadingOrder;
    if spFillPattern in Fields then begin S.FillPattern := Style.FillPattern; S.FillBack := Style.FillBack; end;
    if spDiagonal in Fields then begin S.Diagonal := Style.Diagonal; S.DiagUp := Style.DiagUp; S.DiagDown := Style.DiagDown; end;
    if spProtection in Fields then begin S.Unlocked := Style.Unlocked; S.FormulaHidden := Style.FormulaHidden; end;
    if spStrike in Fields then S.Strike := Style.Strike;
    if spFontColor in Fields then S.FontColor := Style.FontColor;
    if spFill in Fields then S.FillColor := Style.FillColor;
    if spHAlign in Fields then S.HAlign := Style.HAlign;
    if spVAlign in Fields then S.VAlign := Style.VAlign;
    if spWrap in Fields then S.Wrap := Style.Wrap;
    if spNumber in Fields then
    begin
      S.NumCategory := Style.NumCategory;
      S.NumFormat := Style.NumFormat;
    end;
    for I := 0 to 3 do
      if TCsStyleField(Ord(spBorderLeft) + I) in Fields then S.Borders[I] := Style.Borders[I];
  end;
  Result := StyleIdOf(S);
end;

function TCsSheetData.BaseStyleId(ACol, ARow: Integer): Integer;
begin
  if RowStyle.TryGetValue(ARow, Result) then Exit;
  if ColStyle.TryGetValue(ACol, Result) then Exit;
  Result := SheetStyle;
end;

function TCsSheetData.StyleIdAt(ACol, ARow: Integer): Integer;
var
  C: TCsCell;
begin
  if Cells.TryGetValue(CellKey(ACol, ARow), C) then Result := C.Style
  else Result := BaseStyleId(ACol, ARow);
end;

function TCsSheetData.GetCell(ACol, ARow: Integer): string;
var
  P: PCsCell;
begin
  Result := '';
  if (ACol < 0) or (ARow < 0) or (ACol >= ColCount) or (ARow >= RowCount) then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P <> nil then Result := P^.Raw;
end;

procedure TCsSheetData.SetCell(ACol, ARow: Integer; const AText: string);
begin
  BeginOp;
  try
    WriteCell(ACol, ARow, AText);
  finally
    EndOp;
  end;
end;

function CsA1(const ARef: string; out ACol, ARow: Integer): Boolean;
begin
  Result := CsfParseCell(StringReplace(Trim(ARef), '$', '', [rfReplaceAll]), ACol, ARow);
end;

function TCsSheetData.GetCellA1(const ARef: string): string;
var
  C, R: Integer;
begin
  if not CsA1(ARef, C, R) then raise ECsRef.Create(rsInvalidCellReference + ARef + rsMsg);
  Result := GetCell(C, R);
end;

procedure TCsSheetData.SetCellA1(const ARef, AText: string);
var
  C, R: Integer;
begin
  if not CsA1(ARef, C, R) then raise ECsRef.Create(rsInvalidCellReference + ARef + rsMsg);
  SetCell(C, R, AText);
end;

function TCsSheetData.CellKind(ACol, ARow: Integer): TCsKind;
var
  P: PCsCell;
begin
  Result := ckEmpty;
  if (ACol < 0) or (ARow < 0) then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P <> nil then Result := P^.Kind;
end;

function TCsSheetData.CellNum(ACol, ARow: Integer): Double;
var
  P: PCsCell;
begin
  Result := 0;
  if (ACol < 0) or (ARow < 0) then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P <> nil then Result := P^.Num;
end;

function TCsSheetData.CellText(ACol, ARow: Integer): string;
var
  P: PCsCell;
begin
  Result := '';
  if (ACol < 0) or (ARow < 0) then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P <> nil then Result := CsCellText(P^, Styles[P^.Style]);
end;

function TCsSheetData.StyleAt(ACol, ARow: Integer): TCsStyle;
begin
  Result := Styles[StyleIdAt(ACol, ARow)];
end;

const
  CsUndoMaxWeight = 1000000;       // 元に戻す記録の、項目の合計の上限
  CsRecLinear = 16;                // 段階 P3：記録の項目がこれより少ない間は、索引を使わず、端から探す

{$I uCsData_undo.inc}

{ ---------- 変化の知らせ（段階 D4） ---------- }

procedure TCsSheetData.AddListener(AProc: TCsDataNotify);
var
  I: Integer;
begin
  for I := 0 to High(FListeners) do
    if (TMethod(FListeners[I]).Code = TMethod(AProc).Code) and (TMethod(FListeners[I]).Data = TMethod(AProc).Data) then Exit;
  SetLength(FListeners, Length(FListeners) + 1);
  FListeners[High(FListeners)] := AProc;
end;

procedure TCsSheetData.RemoveListener(AProc: TCsDataNotify);
var
  I, J: Integer;
begin
  for I := High(FListeners) downto 0 do
    if (TMethod(FListeners[I]).Code = TMethod(AProc).Code) and (TMethod(FListeners[I]).Data = TMethod(AProc).Data) then
    begin
      for J := I to High(FListeners) - 1 do FListeners[J] := FListeners[J + 1];
      SetLength(FListeners, Length(FListeners) - 1);
    end;
end;

procedure TCsSheetData.Changed(AKind: TCsDataChange; const ARange: TCsRange);
var
  I: Integer;
begin
  if FUpdate > 0 then
  begin
    if FPendKinds = [] then FPendRange := ARange
    else
    begin
      FPendRange.Col1 := Min(FPendRange.Col1, ARange.Col1);
      FPendRange.Row1 := Min(FPendRange.Row1, ARange.Row1);
      FPendRange.Col2 := Max(FPendRange.Col2, ARange.Col2);
      FPendRange.Row2 := Max(FPendRange.Row2, ARange.Row2);
    end;
    Include(FPendKinds, AKind);
    Exit;
  end;
  for I := 0 to High(FListeners) do FListeners[I](Self, [AKind], ARange);
end;

procedure TCsSheetData.BeginUpdate;
begin
  Inc(FUpdate);
end;

procedure TCsSheetData.EndUpdate;
var
  I: Integer;
  K: TCsDataChanges;
begin
  if FUpdate <= 0 then Exit;
  Dec(FUpdate);
  if (FUpdate > 0) or (FPendKinds = []) then Exit;
  K := FPendKinds;
  FPendKinds := [];
  for I := 0 to High(FListeners) do FListeners[I](Self, K, FPendRange);
end;

function TCsSheetData.Updating: Boolean;
begin
  Result := FUpdate > 0;
end;

destructor TCsSheetData.Destroy;
begin
  ClearObjs;                           // 拡張 S1
  ReleaseBook;
  Bad.Free;
  SpillLoad.Free;
  FormulaFit.Free;
  Cells.Free;
  StyleIndex.Free;
  RowStyle.Free;
  ColStyle.Free;
  ColW.Free;
  RowH.Free;
  HidCols.Free;
  HidRows.Free;
  AutoH.Free;
  FitRows.Free;
  FreeUndoList(UndoList);
  FreeUndoList(RedoList);
  UndoList.Free;
  RedoList.Free;
  CurRec.Free;
  CellIdx.Free;
  IntIdx.Free;
  inherited Destroy;
end;

{ ---------- 数式（段階 D6。TCsFormula_Design.md 8 章） ---------- }

{ セル → 数式エンジンの値。Result（引数）に直接入れる（関数の結果の写しは、文字を持つ記録の汎用の写しで重い。段階 E21） }
{ エラーのセルの値（文字の変数を持つので、分ける：CsCellValueTo に文字の変数があると、呼ぶたびに初期化・後始末の枠ができて重い） }
procedure CsCellErrorTo(const X: TCsCell; var Result: TCsfValue);
var
  E: TCsfErrCode;
  T: string;
begin
  if X.Kind = ckFormula then T := X.CText else T := X.Raw;
  if not CsfErrorFromText(T, E) then E := ecValue;
  Result.Kind := vkError;
  Result.Err := E;
end;

procedure CsCellValueTo(const X: TCsCell; var Result: TCsfValue);
var
  K: TCsKind;
begin
  CsfClearValue(Result);
  K := X.Kind;
  if K = ckFormula then K := X.CKind;
  case K of
    ckNumber:
      begin
        Result.Kind := vkNumber;
        Result.Num := X.Num;
      end;
    ckBool:
      begin
        Result.Kind := vkBool;
        Result.Bool := X.Num <> 0;
      end;
    ckText:
      begin
        Result.Kind := vkText;
        if X.Kind = ckFormula then Result.Text := X.CText
        else if (X.Raw <> '') and (X.Raw[1] = '''') then Result.Text := System.Copy(X.Raw, 2, MaxInt)
        else Result.Text := X.Raw;
      end;
    ckError: CsCellErrorTo(X, Result);
  end;
end;

function CsCellValue(const X: TCsCell): TCsfValue;
begin
  CsCellValueTo(X, Result);
end;

{ ---------- TCsSheetData：数式 ---------- }

function TCsSheetData.GetBook(ACreate: Boolean): TCsWorkbook;
begin
  if not FormulasEnabled then Exit(nil);
  if Book <> nil then Exit(Book);
  if Assigned(OnNeedBook) then Exit(OnNeedBook(Self, ACreate));
  Result := OwnBook;
  if (Result = nil) and ACreate then
  begin
    OwnBook := TCsWorkbook.Create;
    Result := OwnBook;
  end;
  if (Result <> nil) and (Book <> Result) then JoinBook(Result, True);
end;

procedure TCsSheetData.JoinBook(ABook: TCsWorkbook; AResync: Boolean);
var
  B, U: Integer;
begin
  if Book = ABook then Exit;
  LeaveBook;
  Book := ABook;
  SheetId := ABook.AddSheet(Self);
  if AResync then FormulaResync(False, B, U);
end;

procedure TCsSheetData.LeaveBook;
begin
  if Book <> nil then
  begin
    Book.RemoveSheet(SheetId);
    Book := nil;
  end;
  SheetId := -1;
end;

procedure TCsSheetData.ReleaseBook;
begin
  if (Book <> nil) and (Book = OwnBook) then
  begin
    Book := nil;
    SheetId := -1;
  end
  else
    LeaveBook;
  FreeAndNil(OwnBook);
end;

procedure TCsSheetData.FormulaSync(ACol, ARow: Integer; ARefresh: Boolean);
var
  P: PCsCell;
  K: Int64;
  IsF: Boolean;
  D: TCsWorkbook;
  Er: TCsfParseError;
  Old: string;
  Raw: string;
begin
  if not FormulasEnabled then Exit;
  K := CellKey(ACol, ARow);
  { セルは写さない（式の文字だけを持つ。エンジンが結果を書くと、セルの置き場が動くことがある） }
  P := Cells.Find(K);
  IsF := (P <> nil) and (P^.Kind = ckFormula);
  if IsF then Raw := P^.Raw;
  D := GetBook(IsF);
  if D = nil then Exit;
  if IsF then
  begin
    if D.Engine.HasFormula(SheetId, ACol, ARow) then
    begin
      if D.Engine.FormulaSource(SheetId, ACol, ARow) = Raw then
      begin
        { 式の文字が同じ：別のセルが、動いてきた。結果と依存先を計算し直す（元に戻す・やり直すは、記録した結果を使う） }
        if ARefresh then D.Engine.RefreshFormula(SheetId, ACol, ARow);
        Exit;
      end;
    end
    else if (Bad <> nil) and Bad.TryGetValue(K, Old) and (Old = Raw) then Exit;
    if D.Engine.SetFormula(SheetId, ACol, ARow, Raw, Er) then
    begin
      if Bad <> nil then Bad.Remove(K);
    end
    else
    begin
      if D.Engine.HasFormula(SheetId, ACol, ARow) then D.Engine.ClearFormula(SheetId, ACol, ARow);
      if Bad = nil then Bad := specialize TDictionary<Int64, string>.Create;
      Bad.AddOrSetValue(K, Raw);
      D.Engine.NotifyChanged(SheetId, ACol, ARow);
    end;
  end
  else
  begin
    if Bad <> nil then Bad.Remove(K);
    if D.Engine.HasFormula(SheetId, ACol, ARow) then D.Engine.ClearFormula(SheetId, ACol, ARow)
    else D.Engine.NotifyChanged(SheetId, ACol, ARow);
  end;
end;

procedure TCsSheetData.FormulaSyncKey(AKey: Int64; ARefresh: Boolean);
begin
  FormulaSync(Integer(AKey mod CsMaxCols), Integer(AKey div CsMaxCols), ARefresh);
end;

procedure TCsSheetData.HiddenChanged;
begin
  if FormulasEnabled and (Book <> nil) then Book.Engine.NotifyHiddenChanged(SheetId);
end;

function TCsSheetData.SpillInfo(ACol, ARow: Integer; out ARows, ACols: Integer; out AFixed: Boolean): Boolean;
var
  D: TCsWorkbook;
  R: TCsfRect;
begin
  Result := False;
  ARows := 1;
  ACols := 1;
  AFixed := False;
  D := GetBook(False);
  if D = nil then Exit;
  if D.Engine.FixedSize(SheetId, ACol, ARow, ARows, ACols) then
  begin
    AFixed := True;
    Exit(True);
  end;
  if D.Engine.SpillRange(SheetId, ACol, ARow, R) then
  begin
    ARows := R.R2 - R.R1 + 1;
    ACols := R.C2 - R.C1 + 1;
    Result := True;
  end;
end;

{ このシートの式を、全部、エンジンに登録し直す（読み込み・ブックへの参加・FormulasEnabled の切り替え）。
  保存された結果があれば、それを使う。ない式は、次の計算で評価する }
procedure TCsSheetData.FormulaResync(ACalc: Boolean; out ABad, AUnres: Integer);
var
  D: TCsWorkbook;
  P: TCsCellPair;
  Pp: TCsCellMap.PDictionaryPair;
  Any: Boolean;
  Cached: TCsfValue;
  Pk: Int64;
  N, I, Ac, Ar, SpR, SpC, R, C: Integer;
  SpF, Ok: Boolean;
  Ks: array of Int64;
  Cl: TCsCell;
  FlagSet: specialize TDictionary<Int64, Boolean>;
begin
  ABad := 0;
  AUnres := 0;
  if not FormulasEnabled then Exit;
  Any := False;
  for Pp in Cells.Pairs do
    if Pp^.Value.Kind = ckFormula then
    begin
      Any := True;
      Break;
    end;
  D := GetBook(Any);
  if D = nil then Exit;
  if Bad <> nil then Bad.Clear;
  { こぼれ出し：エンジンが、いま持つ、アンカーの大きさを、控える（読み込みで渡された分は、そのまま）。
    子の印は、一度外して（ClearSheet が、子を消さないように）、エンジンが、子と認めたものだけ、戻す }
  if SpillLoad = nil then SpillLoad := specialize TDictionary<Int64, Int64>.Create;
  N := 0;
  SetLength(Ks, 16);
  for Pp in Cells.Pairs do
  begin
    if (Pp^.Value.Kind = ckFormula) and not SpillLoad.ContainsKey(Pp^.Key) and
       SpillInfo(Integer(Pp^.Key mod CsMaxCols), Integer(Pp^.Key div CsMaxCols), SpR, SpC, SpF) then
      SpillLoad.AddOrSetValue(Pp^.Key, ((Int64(SpR) shl 16) + SpC) shl 1 + Ord(SpF));
    if Pp^.Value.SpillOf then
    begin
      if N >= Length(Ks) then SetLength(Ks, N * 2);
      Ks[N] := Pp^.Key;
      Inc(N);
    end;
  end;
  FlagSet := specialize TDictionary<Int64, Boolean>.Create;
  for I := 0 to N - 1 do FlagSet.AddOrSetValue(Ks[I], True);
  for I := 0 to N - 1 do
  begin
    Cl := Cells[Ks[I]];
    Cl.SpillOf := False;
    Cells.AddOrSetValue(Ks[I], Cl);
  end;
  D.Engine.BeginUpdate;
  try
    D.Engine.ClearSheet(SheetId);
    for Pp in Cells.Pairs do
      if Pp^.Value.Kind = ckFormula then
      begin
        P := Pp^;
        if P.Value.CKind = ckEmpty then Cached := CsfEmptyValue else Cached := CsCellValue(P.Value);
        if not D.Engine.SetFormulaCached(SheetId, Integer(P.Key mod CsMaxCols), Integer(P.Key div CsMaxCols), P.Value.Raw, Cached) then
        begin
          if Bad = nil then Bad := specialize TDictionary<Int64, string>.Create;
          Bad.AddOrSetValue(P.Key, P.Value.Raw);
          Inc(ABad);
        end
        else if SpillLoad.TryGetValue(P.Key, Pk) then
        begin
          { 範囲の中に、子の印のない、空でないセルがあれば、こぼれ出しとは認めない（計算で、ぶつかる） }
          Ok := True;
          for R := 0 to Integer(Pk shr 17) - 1 do
          begin
            for C := 0 to Integer((Pk shr 1) and $FFFF) - 1 do
              if ((R <> 0) or (C <> 0)) and Cells.TryGetValue(P.Key + Int64(R) * CsMaxCols + C, Cl) and
                 (Cl.Kind <> ckEmpty) and not FlagSet.ContainsKey(P.Key + Int64(R) * CsMaxCols + C) then
              begin
                Ok := False;
                Break;
              end;
            if not Ok then Break;
          end;
          D.Engine.AdoptSpill(SheetId, Integer(P.Key mod CsMaxCols), Integer(P.Key div CsMaxCols),
            Integer(Pk shr 17), Integer((Pk shr 1) and $FFFF), (Pk and 1) <> 0, Ok);
        end;
      end;
    { 子の印は、揮発する式（INDIRECT・OFFSET・RAND）が、EndUpdate の計算で、子とぶつからないよう、先に戻す }
    for I := 0 to N - 1 do
      if Cells.TryGetValue(Ks[I], Cl) and D.Engine.SpillAnchorOf(SheetId, Integer(Ks[I] mod CsMaxCols), Integer(Ks[I] div CsMaxCols), Ac, Ar) then
      begin
        Cl.SpillOf := True;
        Cells.AddOrSetValue(Ks[I], Cl);
      end;
  finally
    D.Engine.EndUpdate;
  end;
  SpillLoad.Clear;
  FlagSet.Free;
  for Pp in Cells.Pairs do
    if (Pp^.Value.Kind = ckFormula) and D.Engine.HasFormula(SheetId, Integer(Pp^.Key mod CsMaxCols), Integer(Pp^.Key div CsMaxCols)) and
       (D.Engine.UnresolvedCount(SheetId, Integer(Pp^.Key mod CsMaxCols), Integer(Pp^.Key div CsMaxCols)) > 0) then
      Inc(AUnres);
  if ACalc then D.Engine.Calculate;
end;

{ 式の結果が変わった（ブックが、計算のあとに呼ぶ） }
procedure TCsSheetData.FormulaResultsChanged;
begin
  Inc(FCondGen);
  if Assigned(OnFormulaResults) then
    OnFormulaResults(Self)
  else
  begin
    FormulaFit.Clear;
    Changed(dcCells, CsAllRange);
  end;
end;

function TCsSheetData.StyleNeedsFit(AId: Integer): Boolean;
begin
  Result := (AId > 0) and (Styles[AId].Wrap or (Styles[AId].FontSize > 0) or (Styles[AId].Rotation <> 0));   // 段階 F9：回転
end;

function TCsSheetData.UsedRange: TCsRange;
var
  K: Int64;
  I: Integer;
begin
  if not UsedValid then
  begin
    UsedCol := -1;
    UsedRow := -1;
    for K in Cells.Keys do
    begin
      UsedCol := Max(UsedCol, Integer(K mod CsMaxCols));
      UsedRow := Max(UsedRow, Integer(K div CsMaxCols));
    end;
    for I := 0 to MergeCount - 1 do
    begin
      UsedCol := Max(UsedCol, Merges[I].Col2);
      UsedRow := Max(UsedRow, Merges[I].Row2);
    end;
    UsedValid := True;
  end;
  Result.Col1 := 0;
  Result.Row1 := 0;
  Result.Col2 := UsedCol;
  Result.Row2 := UsedRow;
end;

{ セルを置く。空で、書式が行・列・シートから決まるものと同じなら、辞書から消す（TCsheet 設計書 3.1） }
procedure TCsSheetData.PutCell(ACol, ARow: Integer; const ACell: TCsCell);
var
  Old: PCsCell;
  Same, Child: Boolean;
  K: Int64;
begin
  K := CellKey(ACol, ARow);
  RecordCell(K);
  { 式・値が変わらない書き込み（書式だけ）は、エンジンに伝えない。子の書式だけの書き込みは、子のまま。
    子は、こぼれ出しだけが作る。前のセルも、置くセルも、写さない（A4・A5） }
  Child := False;
  if FormulasEnabled then
  begin
    Old := Cells.Find(K);
    if Old <> nil then
    begin
      Same := (Old^.Kind = ACell.Kind) and (Old^.Raw = ACell.Raw) and (Old^.Num = ACell.Num) and
        ((ACell.Kind <> ckFormula) or ((Old^.CKind = ACell.CKind) and (Old^.CText = ACell.CText)));
      Child := Same and Old^.SpillOf;
    end
    else
      Same := ACell.Kind = ckEmpty;
  end
  else
    Same := True;
  if (ACell.Kind = ckEmpty) and (ACell.Note = '') and (ACell.Link = '') and (ACell.Style = BaseStyleId(ACol, ARow)) then
  begin
    Cells.Remove(K);
    if (ACol >= UsedCol) or (ARow >= UsedRow) then UsedValid := False;
  end
  else
  begin
    Cells.Put(K, ACell)^.SpillOf := Child;
    UsedCol := Max(UsedCol, ACol);
    UsedRow := Max(UsedRow, ARow);
  end;
  if not Same and not NoSync then FormulaSync(ACol, ARow);
end;

function TCsSheetData.WriteCell(ACol, ARow: Integer; const AText: string; AToday: TDateTime; ACheck: TCsFormulaCheck): Boolean;
var
  OP: PCsCell;
  C: TCsCell;
  K: Int64;
  StyleId: Integer;
  Cat: TCsNumCategory;
  Fmt: string;
  Same: Boolean;

  { 数の種類の書式を足した書式の番号（書式の差分は、ここだけで用意する。A5：打つたびに用意・後始末しない） }
  function NumPatch: Integer;
  var
    P: TCsStylePatch;
  begin
    P := CsPatch([spNumber]);
    P.Style.NumCategory := Cat;
    P.Style.NumFormat := Fmt;
    Result := PatchId(StyleId, P);
  end;

begin
  Result := False;
  if (ACol < 0) or (ARow < 0) or (ACol >= ColCount) or (ARow >= RowCount) then
    raise ECsRef.CreateFmt(rsCellColumnDRowDIs, [ACol, ARow]);
  if StyleCount = 0 then StyleIdOf(CsDefaultStyle);        // 0 番 = 標準
  if AToday = 0 then AToday := SysUtils.Date;
  { 前のセルは、写さずに指す（A5） }
  K := CellKey(ACol, ARow);
  OP := Cells.Find(K);
  if OP <> nil then
  begin
    if OP^.Raw = AText then Exit;            // 文字が変わらなければ、決め直さない
    StyleId := OP^.Style;
  end
  else
  begin
    if AText = '' then Exit;
    StyleId := BaseStyleId(ACol, ARow);
  end;
  CsParseInput(AText, AToday, Styles[StyleId].NumCategory = ncText, C, Cat, Fmt);
  C.Style := StyleId;
  if OP <> nil then
  begin
    C.Note := OP^.Note;                      // 打っても、コメント・リンクは残る
    C.Link := OP^.Link;
  end;
  if Assigned(ACheck) and FormulasEnabled and (C.Kind = ckFormula) then
    if not ACheck(C.Raw, ACol, ARow) then Exit;
  if (Cat <> ncGeneral) and (Styles[StyleId].NumCategory = ncGeneral) then C.Style := NumPatch;
  OP := Cells.Find(K);                       // 確かめの呼び出し・書式の追加のあとなので、探し直す
  if OP <> nil then Same := CsSameCell(OP^, C)
  else
    Same := (C.Kind = ckEmpty) and (C.Style = StyleId) and (C.Raw = '') and (C.Num = 0) and not (C.Num < 0) and
      (C.CKind = ckEmpty) and (C.CText = '') and (C.Note = '') and (C.Link = '') and (C.Rich = '');
  if Same then Exit;
  PutCell(ACol, ARow, C);
  Changed(dcCells, CsRange(ACol, ARow, ACol, ARow));
  Result := True;
end;

{$I uCsData_ops.inc}

{$I uCsData_rich.inc}

{ ---------- TCsWorkbook ---------- }

constructor TCsWorkbook.Create;
begin
  inherited Create;
  FOwned := Classes.TList.Create;
  FEngine := TCsfEngine.Create(Self);
end;

destructor TCsWorkbook.Destroy;
var
  I: Integer;
begin
  Disposing := True;
  for I := FOwned.Count - 1 downto 0 do TCsSheetData(FOwned[I]).Free;
  FOwned.Free;
  { 残っているシート（所有していない）が、消えたブックを指さないように }
  for I := 0 to High(FSheets) do
    if (FSheets[I] <> nil) and (FSheets[I].Book = Self) then
    begin
      FSheets[I].Book := nil;
      FSheets[I].SheetId := -1;
    end;
  FEngine.Free;
  inherited Destroy;
end;

function TCsWorkbook.AddSheet(ASheet: TCsSheetData): Integer;
begin
  SetLength(FSheets, Length(FSheets) + 1);
  FSheets[High(FSheets)] := ASheet;
  Result := High(FSheets);
end;

function TCsWorkbook.NewSheet(const AName: string): TCsSheetData;
begin
  Result := TCsSheetData.Create;
  Result.Name := AName;
  FOwned.Add(Result);
  Result.JoinBook(Self, False);
end;

function TCsWorkbook.HasSheet(ASheet: TObject): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(FSheets) do
    if FSheets[I] = ASheet then Exit(True);
  Result := False;
end;

function TCsWorkbook.SheetAt(AId: Integer): TCsSheetData;
begin
  if (AId >= 0) and (AId <= High(FSheets)) then Result := FSheets[AId] else Result := nil;
end;

procedure TCsWorkbook.RemoveSheet(AId: Integer);
begin
  if (AId < 0) or (AId > High(FSheets)) then Exit;
  FSheets[AId] := nil;
  if not Disposing then FEngine.ClearSheet(AId);
end;

function TCsWorkbook.SheetList: TCsSheetList;
var
  I, N: Integer;
begin
  Result := nil;
  SetLength(Result, Length(FSheets));
  N := 0;
  for I := 0 to High(FSheets) do
    if FSheets[I] <> nil then
    begin
      Result[N] := FSheets[I];
      Inc(N);
    end;
  SetLength(Result, N);
end;

procedure TCsWorkbook.DropSheet(ASheet: TCsSheetData);
var
  I: Integer;
begin
  if ASheet = nil then Exit;
  if ASheet.Book = Self then ASheet.LeaveBook;
  I := FOwned.IndexOf(ASheet);
  if I >= 0 then
  begin
    FOwned.Delete(I);
    ASheet.Free;
  end;
end;

function TCsSheetData.SpillAnchor(ACol, ARow: Integer; out AAnchorCol, AAnchorRow: Integer): Boolean;
begin
  AAnchorCol := -1;
  AAnchorRow := -1;
  Result := (Book <> nil) and (SheetId >= 0) and Book.Engine.SpillAnchorOf(SheetId, ACol, ARow, AAnchorCol, AAnchorRow);
end;

function TCsWorkbook.SheetCount: Integer;
begin
  Result := Length(FSheets);
end;

function TCsWorkbook.SheetIndexOf(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FSheets) do
    if (FSheets[I] <> nil) and SameText(FSheets[I].Name, AName) then Exit(I);
  Result := -1;
end;

function TCsWorkbook.SheetName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex <= High(FSheets)) and (FSheets[AIndex] <> nil) then
    Result := FSheets[AIndex].Name
  else
    Result := '';
end;

function TCsWorkbook.GetValue(ASheet, ACol, ARow: Integer): TCsfValue;
var
  S: TCsSheetData;
  X: PCsCell;
begin
  CsfClearValue(Result);
  if (ASheet < 0) or (ASheet > High(FSheets)) then Exit;
  S := FSheets[ASheet];
  if S = nil then Exit;
  X := S.Cells.Find(S.CellKey(ACol, ARow));
  if X <> nil then CsCellValueTo(X^, Result);
end;

procedure TCsWorkbook.SheetSize(ASheet: Integer; out ACols, ARows: Integer);
var
  U: TCsRange;
begin
  ACols := 0;
  ARows := 0;
  if (ASheet < 0) or (ASheet > High(FSheets)) or (FSheets[ASheet] = nil) then Exit;
  U := FSheets[ASheet].UsedRange;
  ACols := U.Col2 + 1;
  ARows := U.Row2 + 1;
end;

function TCsWorkbook.SpillSupported: Boolean;
begin
  Result := True;
end;

function TCsWorkbook.SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer): Boolean;
var
  S: TCsSheetData;
  X: TCsCell;
  OC, OR_: Integer;
begin
  Result := True;
  if (ASheet < 0) or (ASheet > High(FSheets)) then Exit;
  S := FSheets[ASheet];
  if S = nil then Exit;
  if (ACol < 0) or (ARow < 0) or (ACol >= S.ColCount) or (ARow >= S.RowCount) then Exit;
  if not S.Cells.TryGetValue(S.CellKey(ACol, ARow), X) then Exit(False);
  if X.Kind = ckEmpty then Exit(False);
  Result := not (X.SpillOf and FEngine.SpillAnchorOf(ASheet, ACol, ARow, OC, OR_) and (OC = AAnchorCol) and
    (OR_ = AAnchorRow));
end;

procedure TCsWorkbook.SpillSet(ASheet, ACol, ARow: Integer; const AValue: TCsfValue; AAnchorCol, AAnchorRow: Integer);
var
  S: TCsSheetData;
  X: TCsCell;
  K: Int64;
begin
  if SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow) then Exit;
  S := FSheets[ASheet];
  K := S.CellKey(ACol, ARow);
  if not S.Cells.TryGetValue(K, X) then
  begin
    X := Default(TCsCell);
    X.Style := S.BaseStyleId(ACol, ARow);
  end;
  X.Raw := '';
  X.Num := 0;
  X.CKind := ckEmpty;
  X.CText := '';
  case AValue.Kind of
    vkNumber: begin X.Kind := ckNumber; X.Num := AValue.Num; X.Raw := CsfNumToStr(AValue.Num); end;
    vkBool: begin X.Kind := ckBool; if AValue.Bool then X.Num := 1; if AValue.Bool then X.Raw := 'TRUE' else X.Raw := 'FALSE'; end;
    vkText:
      begin
        X.Kind := ckText;
        X.Raw := AValue.Text;
        if (X.Raw <> '') and (X.Raw[1] = '''') then X.Raw := '''' + X.Raw;
      end;
    vkError: begin X.Kind := ckError; X.Raw := CsfErrorText(AValue.Err); end;
  else
    X.Kind := ckEmpty;
  end;
  X.SpillOf := X.Kind <> ckEmpty;
  S.Cells.AddOrSetValue(K, X);
  S.UsedCol := Max(S.UsedCol, ACol);
  S.UsedRow := Max(S.UsedRow, ARow);
  if S.StyleNeedsFit(X.Style) or S.AutoH.ContainsKey(ARow) then S.FormulaFit.AddOrSetValue(ARow, 1);
end;

procedure TCsWorkbook.SpillRelease(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer);
var
  S: TCsSheetData;
  X: TCsCell;
  K: Int64;
begin
  if (ASheet < 0) or (ASheet > High(FSheets)) then Exit;
  S := FSheets[ASheet];
  if S = nil then Exit;
  K := S.CellKey(ACol, ARow);
  if not S.Cells.TryGetValue(K, X) or not X.SpillOf then Exit;
  if (X.Style = S.BaseStyleId(ACol, ARow)) and (X.Note = '') and (X.Link = '') then
  begin
    S.Cells.Remove(K);
    S.UsedValid := False;
  end
  else
  begin
    X.Kind := ckEmpty;
    X.Raw := '';
    X.Num := 0;
    X.SpillOf := False;
    S.Cells.AddOrSetValue(K, X);
  end;
end;

function TCsWorkbook.IsRowHidden(ASheet, ARow: Integer): Boolean;
begin
  Result := False;
  if (ASheet < 0) or (ASheet > High(FSheets)) or (FSheets[ASheet] = nil) then Exit;
  Result := FSheets[ASheet].HidRows.ContainsKey(ARow);
end;

function TCsWorkbook.IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean;
var
  T: string;
begin
  Result := False;
  if not FEngine.HasFormula(ASheet, ACol, ARow) then Exit;
  T := CsfAsciiUpper(FEngine.FormulaSource(ASheet, ACol, ARow));
  Result := (Pos('SUBTOTAL(', T) > 0) or (Pos('AGGREGATE(', T) > 0);
end;

function TCsWorkbook.FormatNumber(ANum: Double; const AFmt: string): string;
var
  Clr: TCsColor;
begin
  Result := CsFormatValue(ANum, AFmt, Clr);
end;

procedure TCsWorkbook.EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer; AProc: TCsfEnumProc);
var
  S: TCsSheetData;
  Rw: PCsCellRow;
  V: TCsfValue;
  R, C, I, REnd: Integer;
  KEnd: Int64;
  Stop: Boolean;
  X: PCsCell;
  K: TCsKind;
begin
  if (ASheet < 0) or (ASheet > High(FSheets)) then Exit;
  S := FSheets[ASheet];
  if S = nil then Exit;
  Stop := False;
  V := Default(TCsfValue);
  { 段階 P1：行ごとに、範囲の左の列を 2 分探索で見つけ、右の列を越えるまで、行の中を順に読む。
    セルのない行は、飛ばす（列全体の参照でも、使っている行の終わりまで） }
  REnd := Min(ARow2, S.Cells.RowEnd - 1);
  for R := Max(ARow1, 0) to REnd do
  begin
    Rw := S.Cells.RowAt(R);
    if (Rw = nil) or (Rw^.N = 0) then Continue;
    KEnd := Int64(R) * CsMaxCols + ACol2;
    I := S.Cells.LowerCol(Rw, ACol1);
    while (I < Rw^.N) and (Rw^.Items[I].Key <= KEnd) do
    begin
      { 数は、ここで直に渡す（いちばん多い。CsCellValueTo の、文字の用意と後始末を通らない） }
      X := @Rw^.Items[I].Value;
      K := X^.Kind;
      if K = ckFormula then K := X^.CKind;
      if K = ckNumber then
      begin
        if V.Kind <> vkNumber then CsfClearValue(V);    // 前が数なら、ほかの欄は空のまま
        V.Kind := vkNumber;
        V.Num := X^.Num;
      end
      else
        CsCellValueTo(X^, V);
      if V.Kind <> vkEmpty then
      begin
        C := Integer(Rw^.Items[I].Key mod CsMaxCols);
        AProc(C, R, V, Stop);
        if Stop then Exit;
      end;
      Inc(I);
    end;
  end;
end;

procedure TCsWorkbook.SetResult(ASheet, ACol, ARow: Integer; const AValue: TCsfValue);
var
  S: TCsSheetData;
  X: PCsCell;
begin
  if (ASheet < 0) or (ASheet > High(FSheets)) then Exit;
  S := FSheets[ASheet];
  if S = nil then Exit;
  { その場で書き換える（セルの記録を写して戻すと、文字の欄ごとに、写しと後始末が走る） }
  X := S.Cells.Find(S.CellKey(ACol, ARow));
  if (X = nil) or (X^.Kind <> ckFormula) then Exit;
  X^.Num := 0;
  if Pointer(X^.CText) <> nil then X^.CText := '';
  case AValue.Kind of
    vkNumber: begin X^.CKind := ckNumber; X^.Num := AValue.Num; end;
    vkBool: begin X^.CKind := ckBool; if AValue.Bool then X^.Num := 1; end;
    vkText: begin X^.CKind := ckText; X^.CText := AValue.Text; end;
    vkError: begin X^.CKind := ckError; X^.CText := CsfErrorText(AValue.Err); end;
  else
    X^.CKind := ckEmpty;
  end;
  Inc(FWrites);
  if S.StyleNeedsFit(X^.Style) or S.AutoH.ContainsKey(ARow) then S.FormulaFit.AddOrSetValue(ARow, 1);
end;

procedure TCsWorkbook.CircularFound(ASheet, ACol, ARow: Integer);
var
  S: TCsSheetData;
begin
  if (ASheet < 0) or (ASheet > High(FSheets)) then Exit;
  S := FSheets[ASheet];
  if S = nil then Exit;
  S.CircHit := True;
  if Assigned(S.OnCircular) then S.OnCircular(S, ACol, ARow);
end;

procedure TCsWorkbook.FormulaChanged;
var
  I: Integer;
begin
  for I := 0 to High(FSheets) do
    if FSheets[I] <> nil then FSheets[I].FormulaResultsChanged;
end;

{$I uCsData_cond.inc}
{$I uCsData_image.inc}
{$I uCsData_obj.inc}
{$I uCsData_fill.inc}
{$I uCsData_sort.inc}
{$I uCsData_find.inc}

{ ---------- 段階 F9：保護のパスワード（Excel の古いハッシュ。MS-XLS 2.2.9） ---------- }

function CsPasswordHash(const APassword: string): string;
var
  U: UnicodeString;
  I: Integer;
  V, B: Word;
begin
  Result := '';
  if APassword = '' then Exit;
  U := UTF8Decode(APassword);
  V := 0;
  for I := Length(U) downto 0 do
  begin
    if I = 0 then B := Length(U) and $FF
    else
    begin
      B := Ord(U[I]) and $FF;
      if B = 0 then B := Ord(U[I]) shr 8;
    end;
    V := (((V shr 14) and 1) or ((V shl 1) and $7FFF)) xor B;
  end;
  Result := IntToHex(V xor $CE4B, 4);
end;

function CsPasswordOk(const AHash, APassword: string): Boolean;
begin
  Result := (AHash = '') or SameText(AHash, CsPasswordHash(APassword));
end;

initialization
  CsSecCache := TCsSecCache.Create;
  CsFS := DefaultFormatSettings;
  CsFS.DecimalSeparator := '.';
  CsFS.ThousandSeparator := ',';

finalization
  FreeAndNil(CsSecCache);
  FreeAndNil(GObjKinds);               // 拡張 S1

end.

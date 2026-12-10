{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet
  Excel のシートのように、セルを直接打って直し、セルごとに書式を指定できる表（TCsheet）。
  パッケージ cxgrid に入れる（数式とデータ層は cxsheetcore）。設計書：TCsheet_Design.md
  内容：セル・書式・表示・入力（IME）・クリップボード・元に戻す・行と列・並べ替え・検索・
  TCsheetBook と部品・保存（JSON・CSV）・xlsx の読み書き（設計書 16 章の段階 1〜10 まで実装済み）・
  数式（数式エンジン uCsf*.pas に結ぶ。計算・参照の更新・こぼれ出し・名前の定義。設計書 16 章の 11・17 章） }
unit uCsheet;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  {$IFDEF MSWINDOWS}Windows, Imm,{$ENDIF}
  Classes, SysUtils, Types, Math, Generics.Collections, Graphics, Controls, Forms, Grids, ExtCtrls, StdCtrls,
  ComCtrls, Spin, ColorBox, ButtonPanel, Buttons, Clipbrd, Menus, Dialogs, uCPageControl, fpjson, jsonparser, LCLType, LCLIntf, LMessages, LazUTF8, uCedit, uCXLang,
  uCsfTypes, uCsfParse, uCsfHost, uCsfEval, uCsfEngine, uCsfFuncs1, uCsfFuncs2, uCsfFuncs3, uCsfFuncs4, uCsfFuncs5, uCsfFuncs6, uCsfFuncs7, uCsfFuncs8, uCsfFuncs9, uCsfFuncs10, uCsfFuncs11, uCsfFuncs12, uCsfRefs, uCsData, uCsDataFile, uCsCxls, uCsPaint;

const
  CsMaxRows = uCsData.CsExcelMaxRows;   // 画面の TCsheet の行の上限（Excel と同じ 1,048,576 行。CsSetRowLimit にかかわらず）
  CsMaxCols = uCsData.CsMaxCols;
  cfMatchCase = uCsData.cfMatchCase; cfWholeCell = uCsData.cfWholeCell; cfRegExp = uCsData.cfRegExp;
  cfInDisplay = uCsData.cfInDisplay; cfSelectionOnly = uCsData.cfSelectionOnly;
  CsClDefault = uCsData.CsClDefault;      // 「セルの書式の色」の印（リッチテキストの並びなど）
  dcCells = uCsData.dcCells; dcStyle = uCsData.dcStyle; dcStructure = uCsData.dcStructure; dcSize = uCsData.dcSize; dcMerge = uCsData.dcMerge; dcNames = uCsData.dcNames;
  { 種類の値（uCsData のものを、同じ名前で受け直す。uses uCsheet だけで使えるように） }
  ckEmpty = uCsData.ckEmpty; ckText = uCsData.ckText; ckNumber = uCsData.ckNumber; ckBool = uCsData.ckBool; ckFormula = uCsData.ckFormula; ckError = uCsData.ckError;
  lsNone = uCsData.lsNone; lsThin = uCsData.lsThin; lsMedium = uCsData.lsMedium; lsThick = uCsData.lsThick; lsDashed = uCsData.lsDashed; lsDotted = uCsData.lsDotted; lsDouble = uCsData.lsDouble; lsHair = uCsData.lsHair; lsMediumDashed = uCsData.lsMediumDashed; lsDashDot = uCsData.lsDashDot; lsMediumDashDot = uCsData.lsMediumDashDot; lsDashDotDot = uCsData.lsDashDotDot; lsMediumDashDotDot = uCsData.lsMediumDashDotDot; lsSlantDashDot = uCsData.lsSlantDashDot;
  bpNone = uCsData.bpNone; bpOutline = uCsData.bpOutline; bpAll = uCsData.bpAll; bpTop = uCsData.bpTop; bpBottom = uCsData.bpBottom; bpLeft = uCsData.bpLeft; bpRight = uCsData.bpRight;
  shRight = uCsData.shRight; shDown = uCsData.shDown; shEntireRow = uCsData.shEntireRow; shEntireCol = uCsData.shEntireCol;
  svVisible = uCsData.svVisible; svHidden = uCsData.svHidden; svVeryHidden = uCsData.svVeryHidden;
  poSelectLocked = uCsData.poSelectLocked; poSelectUnlocked = uCsData.poSelectUnlocked; poFormatCells = uCsData.poFormatCells;
  poFormatColumns = uCsData.poFormatColumns; poFormatRows = uCsData.poFormatRows; poInsertColumns = uCsData.poInsertColumns;
  poInsertRows = uCsData.poInsertRows; poInsertHyperlinks = uCsData.poInsertHyperlinks; poDeleteColumns = uCsData.poDeleteColumns;
  poDeleteRows = uCsData.poDeleteRows; poSort = uCsData.poSort; poAutoFilter = uCsData.poAutoFilter;
  CsDefaultProtect = uCsData.CsDefaultProtect;
  fdDown = uCsData.fdDown; fdRight = uCsData.fdRight; fdUp = uCsData.fdUp; fdLeft = uCsData.fdLeft;
  afAuto = uCsData.afAuto; afCopy = uCsData.afCopy; afSeries = uCsData.afSeries; afFormats = uCsData.afFormats; afNoFormats = uCsData.afNoFormats;
  stLinear = uCsData.stLinear; stGrowth = uCsData.stGrowth; stDate = uCsData.stDate; stAutoFill = uCsData.stAutoFill;
  duDay = uCsData.duDay; duWeekday = uCsData.duWeekday; duMonth = uCsData.duMonth; duYear = uCsData.duYear;
  ceAuto = uCsDataFile.ceAuto; ceUtf8 = uCsDataFile.ceUtf8; ceUtf8Bom = uCsDataFile.ceUtf8Bom; ceCp932 = uCsDataFile.ceCp932;
  haGeneral = uCsData.haGeneral; haLeft = uCsData.haLeft; haCenter = uCsData.haCenter; haRight = uCsData.haRight; haFill = uCsData.haFill; haJustify = uCsData.haJustify; haCenterContinuous = uCsData.haCenterContinuous; haDistributed = uCsData.haDistributed;
  vaTop = uCsData.vaTop; vaMiddle = uCsData.vaMiddle; vaBottom = uCsData.vaBottom; vaJustify = uCsData.vaJustify; vaDistributed = uCsData.vaDistributed;
  ulNone = uCsData.ulNone; ulSingle = uCsData.ulSingle; ulDouble = uCsData.ulDouble; ulSingleAccounting = uCsData.ulSingleAccounting; ulDoubleAccounting = uCsData.ulDoubleAccounting;
  fvNormal = uCsData.fvNormal; fvSuperscript = uCsData.fvSuperscript; fvSubscript = uCsData.fvSubscript;
  fpSolid = uCsData.fpSolid; fpMediumGray = uCsData.fpMediumGray; fpDarkGray = uCsData.fpDarkGray; fpLightGray = uCsData.fpLightGray; fpDarkHorizontal = uCsData.fpDarkHorizontal; fpDarkVertical = uCsData.fpDarkVertical; fpDarkDown = uCsData.fpDarkDown; fpDarkUp = uCsData.fpDarkUp; fpDarkGrid = uCsData.fpDarkGrid; fpDarkTrellis = uCsData.fpDarkTrellis; fpLightHorizontal = uCsData.fpLightHorizontal; fpLightVertical = uCsData.fpLightVertical; fpLightDown = uCsData.fpLightDown; fpLightUp = uCsData.fpLightUp; fpLightGrid = uCsData.fpLightGrid; fpLightTrellis = uCsData.fpLightTrellis; fpGray125 = uCsData.fpGray125; fpGray0625 = uCsData.fpGray0625;
  ncGeneral = uCsData.ncGeneral; ncNumber = uCsData.ncNumber; ncCurrency = uCsData.ncCurrency; ncAccounting = uCsData.ncAccounting; ncDate = uCsData.ncDate; ncTime = uCsData.ncTime; ncPercent = uCsData.ncPercent; ncText = uCsData.ncText; ncCustom = uCsData.ncCustom;
  { 条件付き書式（段階 F5） }
  cfCellIs = uCsData.cfCellIs; cfExpression = uCsData.cfExpression; cfTop10 = uCsData.cfTop10; cfAverage = uCsData.cfAverage; cfDuplicate = uCsData.cfDuplicate; cfUnique = uCsData.cfUnique; cfText = uCsData.cfText; cfBlanks = uCsData.cfBlanks; cfNoBlanks = uCsData.cfNoBlanks; cfErrors = uCsData.cfErrors; cfNoErrors = uCsData.cfNoErrors; cfColorScale = uCsData.cfColorScale; cfDataBar = uCsData.cfDataBar; cfIconSet = uCsData.cfIconSet;
  coBetween = uCsData.coBetween; coNotBetween = uCsData.coNotBetween; coEqual = uCsData.coEqual; coNotEqual = uCsData.coNotEqual; coGreater = uCsData.coGreater; coLess = uCsData.coLess; coGreaterEqual = uCsData.coGreaterEqual; coLessEqual = uCsData.coLessEqual; coContains = uCsData.coContains; coNotContains = uCsData.coNotContains; coBeginsWith = uCsData.coBeginsWith; coEndsWith = uCsData.coEndsWith;
  { 段階 F5 の残り：アイコンセット }
  is3Arrows = uCsData.is3Arrows; is3ArrowsGray = uCsData.is3ArrowsGray; is3Flags = uCsData.is3Flags; is3TrafficLights1 = uCsData.is3TrafficLights1; is3TrafficLights2 = uCsData.is3TrafficLights2; is3Signs = uCsData.is3Signs; is3Symbols = uCsData.is3Symbols; is3Symbols2 = uCsData.is3Symbols2; is4Arrows = uCsData.is4Arrows; is4ArrowsGray = uCsData.is4ArrowsGray; is4RedToBlack = uCsData.is4RedToBlack; is4Rating = uCsData.is4Rating; is4TrafficLights = uCsData.is4TrafficLights; is5Arrows = uCsData.is5Arrows; is5ArrowsGray = uCsData.is5ArrowsGray; is5Rating = uCsData.is5Rating; is5Quarters = uCsData.is5Quarters;
  skMin = uCsData.skMin; skMax = uCsData.skMax; skNum = uCsData.skNum; skPercent = uCsData.skPercent; skPercentile = uCsData.skPercentile;
  CsClNone = uCsData.CsClNone;
  spFontName = uCsData.spFontName; spFontSize = uCsData.spFontSize; spBold = uCsData.spBold; spItalic = uCsData.spItalic; spUnderline = uCsData.spUnderline; spStrike = uCsData.spStrike; spFontColor = uCsData.spFontColor; spFill = uCsData.spFill; spHAlign = uCsData.spHAlign; spVAlign = uCsData.spVAlign; spWrap = uCsData.spWrap; spNumber = uCsData.spNumber; spBorderLeft = uCsData.spBorderLeft; spBorderTop = uCsData.spBorderTop; spBorderRight = uCsData.spBorderRight; spBorderBottom = uCsData.spBorderBottom; spFontScript = uCsData.spFontScript; spIndent = uCsData.spIndent; spShrink = uCsData.spShrink; spRotation = uCsData.spRotation; spReadingOrder = uCsData.spReadingOrder; spFillPattern = uCsData.spFillPattern; spDiagonal = uCsData.spDiagonal; spProtection = uCsData.spProtection;

type
  { 型は uCsData（データ層。段階 D1）にある。同じ名前で受け直す }
  ECsRef = uCsData.ECsRef;
  ECsSort = uCsData.ECsSort;
  ECsFormat = uCsData.ECsFormat;
  TCsKind = uCsData.TCsKind;
  TCsCell = uCsData.TCsCell;
  TCsLineStyle = uCsData.TCsLineStyle;
  TCsBorder = uCsData.TCsBorder;
  TCsHAlign = uCsData.TCsHAlign;
  TCsVAlign = uCsData.TCsVAlign;
  TCsUnderline = uCsData.TCsUnderline;
  TCsFontScript = uCsData.TCsFontScript;
  TCsFillPattern = uCsData.TCsFillPattern;
  TCsNumCategory = uCsData.TCsNumCategory;
  TCsStyle = uCsData.TCsStyle;
  TCsStyleField = uCsData.TCsStyleField;
  TCsStyleFields = uCsData.TCsStyleFields;
  TCsStylePatch = uCsData.TCsStylePatch;
  TCsRange = uCsData.TCsRange;
  TCsCondKind = uCsData.TCsCondKind;
  TCsCondOp = uCsData.TCsCondOp;
  TCsScaleKind = uCsData.TCsScaleKind;
  TCsIconSet = uCsData.TCsIconSet;
  TCsCondVisual = uCsData.TCsCondVisual;
  TCsScalePoint = uCsData.TCsScalePoint;
  TCsCondRule = uCsData.TCsCondRule;
  TCsCondRules = uCsData.TCsCondRules;
  TCsSortSpec = uCsData.TCsSortSpec;
  TCsRichRun = uCsData.TCsRichRun;                // 段階 F9：リッチテキスト
  TCsRichRuns = uCsData.TCsRichRuns;
  TCsImage = uCsData.TCsImage;                    // 段階 F9：画像
  TCsImages = uCsData.TCsImages;
  TCsSortOptions = uCsData.TCsSortOptions;
  TCsSheetVisibility = uCsData.TCsSheetVisibility;
  TCsProtectOption = uCsData.TCsProtectOption;
  TCsProtectOptions = uCsData.TCsProtectOptions;
  TCsCellMapBase = uCsData.TCsCellMapBase;
  PCsCell = uCsData.PCsCell;
  TCsCellPair = uCsData.TCsCellPair;
  PCsCellPair = uCsData.PCsCellPair;
  TCsCellRow = uCsData.TCsCellRow;
  PCsCellRow = uCsData.PCsCellRow;
  TCsIntArray = uCsData.TCsIntArray;
  TCsInt64Array = uCsData.TCsInt64Array;
  TCsCellMap = uCsData.TCsCellMap;
  TCsIntMap = uCsData.TCsIntMap;
  TCsStyleMap = uCsData.TCsStyleMap;
  TCsSheetData = uCsData.TCsSheetData;
  TCsDataChange = uCsData.TCsDataChange;
  TCsDataChanges = uCsData.TCsDataChanges;
  TCsCellEnt = uCsData.TCsCellEnt;
  TCsIntEnt = uCsData.TCsIntEnt;
  TCsForeignEnt = uCsData.TCsForeignEnt;
  TCsNameEnt = uCsData.TCsNameEnt;
  TCsUndoRec = uCsData.TCsUndoRec;
  TCsKeyIdx = uCsData.TCsKeyIdx;

  TCsEnterMoves = (emDown, emRight, emNone);
  { 入力受けが入力を受けるとき（フォーカスを得たとき）の、IME の状態（設計書 6.2）。imDontCare は、アプリの設定のまま }
  TCsImeMode = (imDontCare, imOpen, imClose);
  TCsBorderPreset = uCsData.TCsBorderPreset;
  TCsPasteMode = (pmAll, pmValues, pmFormats);
  TCsEncoding = uCsDataFile.TCsEncoding;  // CSV の文字コード（ceAuto は、読み込みの自動判定／書き出しは UTF-8 BOM つき。データ層 uCsDataFile）
  TCsShift = uCsData.TCsShift;              // 挿入・削除のずらし方
  TCsFillDir = uCsData.TCsFillDir;
  TCsAutoFillMode = uCsData.TCsAutoFillMode;   // 段階 F6：フィルハンドルの種類
  TCsSeriesType = uCsData.TCsSeriesType;       // 段階 F6 の残し：連続データの作成
  TCsDateUnit = uCsData.TCsDateUnit;
  TCsSeriesOptions = uCsData.TCsSeriesOptions;
  TCsFindOption = uCsData.TCsFindOption;      // 検索の選び方（データ層と同じ型）
  TCsFindOptions = uCsData.TCsFindOptions;
  TCsPasteGateEvent = procedure(Sender: TObject; var Allow: Boolean) of object;
  TCsPastedEvent = procedure(Sender: TObject; ACells, ASkipped: Int64) of object;
  { 入力した式が構文の誤り（APos は、式の何文字目か） }
  TCsFormulaErrorEvent = procedure(Sender: TObject; ACol, ARow: Integer; const AText: string; APos: Integer; const AMsg: string) of object;
  TCsCircularEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;


  TCsheet = class;
  TCsheetBook = class;
  TCsMiniBar = class;
  TCsFormulaDomain = uCsData.TCsWorkbook;     // 数式のホスト（段階 D6 で、データ層の TCsWorkbook に移した）

  { 共通の命令（設計書 7.5） }
  TCsCommand = (
    cmUndo, cmRedo, cmCut, cmCopy, cmPaste, cmPasteValues, cmPasteFormats, cmFormatPainter,
    cmBold, cmItalic, cmUnderline, cmStrike, cmFontGrow, cmFontShrink,
    cmAlignLeft, cmAlignCenter, cmAlignRight, cmAlignTop, cmAlignMiddle, cmAlignBottom, cmWrap,
    cmCurrency, cmPercent, cmThousands, cmDecimalInc, cmDecimalDec, cmFormatDialog,
    cmInsertCells, cmInsertRows, cmInsertCols, cmDeleteCells, cmDeleteRows, cmDeleteCols,
    cmRowHeight, cmAutoFitRow, cmColWidth, cmAutoFitCol, cmHideRows, cmShowRows, cmHideCols, cmShowCols,
    cmFreezeHere, cmFreezeRowsTo, cmFreezeColsTo, cmFreezeTopRow, cmFreezeFirstCol, cmUnfreeze,
    cmClearAll, cmClearFormats, cmClearContents, cmFillDown, cmFillRight, cmSortAsc, cmSortDesc, cmFind,
    { 段階 3（設計書 7.4.4）：結合・字下げ・オート SUM・上と左へのフィル }
    cmMergeCenter, cmMergeAcross, cmMerge, cmUnmerge, cmIndentInc, cmIndentDec,
    cmAutoSum, cmAutoAverage, cmAutoCount, cmAutoMax, cmAutoMin, cmFillUp, cmFillLeft,
    { 段階 4（設計書 7.4.5）：関数の挿入の画面 }
    cmInsertFunction,
    { 段階 5（設計書 7.4.6）：テーブルのスタイル }
    cmTableStyle,
    { ミニツールバーの見直し（設計書 7.2）：通貨の ▼（ドル・ユーロ・ポンド） }
    cmCurrencyUSD, cmCurrencyEUR, cmCurrencyGBP,
    { 段階 F3：コメント（メモ）の挿入・編集・削除 }
    cmEditComment, cmDeleteComment,
    { 段階 F4：ハイパーリンクの挿入・編集・削除 }
    cmEditHyperlink, cmDeleteHyperlink,
    { 段階 F5：条件付き書式（選んだ範囲に規則を足す・選んだ範囲に重なる規則を消す） }
    cmCondFormat, cmClearCondFormats,
    { 段階 F9：並べ替えの画面（複数のキー） }
    cmSortCustom,
    { 段階 F9：シートの保護（保護する・解除する）・セルのロック（保護したときに変えられないセル） }
    cmProtectSheet, cmLockCells,
    { 段階 F6 の残し：連続データの作成の画面 }
    cmFillSeries);
  TCsPainter = (pnOff, pnOnce, pnSticky);
  { 段階 F9 の残し：リッチテキストを行に並べたもの（折り返し・改行）。Run は並びの番号 }
  TCsRichPiece = record
    Run: Integer;
    Text: string;
    W: Integer;
  end;
  TCsRichLine = record
    Pieces: array of TCsRichPiece;
    W, Asc, Des: Integer;
  end;
  TCsRichLines = array of TCsRichLine;

  { テーブルのスタイルの選択肢（設計書 7.4.6）：見出し行・縞模様（行）・最初の列・集計行 }
  TCsTableOption = (toHeader, toBanded, toFirstCol, toTotal);
  TCsTableOptions = set of TCsTableOption;

  { TCsheet から、つないだ部品（数式バー・状態バー・ボタン列など）への通知（設計書 10.5）。アプリ用のイベント（OnXxx）とは別 }
  TCsNotifyKind = (nkSelection, nkChanged, nkBeginEdit, nkEndEdit, nkInput, nkZoom, nkFind, nkRange);
  TCsNotifyProc = procedure(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean) of object;
  { 右クリックのメニューが出る直前（アプリが、項目を足す・消す） }
  TCsMenuPopupEvent = procedure(Sender: TObject; AMenu: TPopupMenu) of object;
  TCsHeaderMenuPopupEvent = procedure(Sender: TObject; AMenu: TPopupMenu; AIsCol: Boolean) of object;

  TCsBeginEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; var Allow: Boolean) of object;
  TCsEndEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; AAccepted: Boolean) of object;
  TCsBeforeChangeEvent = procedure(Sender: TObject; ACol, ARow: Integer; const ANewText: string;
    var Allow: Boolean) of object;
  TCsCellNotifyEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;
  TCsRangeEvent = procedure(Sender: TObject; const ARange: TCsRange) of object;
  TCsInputChangeEvent = procedure(Sender: TObject; const AText: string) of object;
  TCsFindRequestEvent = procedure(Sender: TObject; AReplace: Boolean) of object;
  { ハイパーリンクを開く直前（段階 F4）。AHandled を True にすると、TCsheet は開かない }
  TCsHyperlinkEvent = procedure(Sender: TObject; const ATarget: string; var AHandled: Boolean) of object;

  { 入力受け：いつもフォーカスを持つ、見えない入力欄（設計書 6.2）。IME のメッセージをここで受ける }
  { 浮かぶ物の、図の上での編集（外のパッケージが作る。例：図形の書式付きの文字）。シートが、キー・文字・日本語の入力・
    マウスを渡し、描くときに、本物の代わりの写しと、カーソルなどの上描きを頼む。確定は Commit が、新しい物（変わらなければ nil）を返す }
  TCsObjEditor = class
  public
    Sheet: TCsheet;
    Index: Integer;                                  // シートの Obj の番号
    function PaintObj: TCsObj; virtual; abstract;    // 編集中の見た目の物（シートは、この物を描く）
    procedure PaintOverlay(ACanvas: TCanvas; const ARect: TRect; AScale: Double); virtual; abstract;   // カーソル・選び。ARect は物の画面の位置、AScale は 1 ポイントの画素
    function KeyDown(var AKey: Word; AShift: TShiftState): Boolean; virtual; abstract;
    procedure InputText(const S: string); virtual; abstract;
    procedure ImeStart; virtual;
    procedure ImeComposition(const S: string; ACursor: Integer); virtual;
    procedure ImeResult(const S: string); virtual;
    procedure ImeEnd; virtual;
    procedure MouseDown(X, Y: Integer; AShift: TShiftState; ADouble, ATriple: Boolean); virtual;   // X・Y は、シートの画面の位置
    procedure MouseMove(X, Y: Integer); virtual;
    procedure ApplyPatch(const APatch: TCsStylePatch); virtual;
    function CurrentStyle: TCsStyle; virtual; abstract;
    function Commit: TCsObj; virtual; abstract;
    function CaretPoint(out APt: TPoint; out AHeight: Integer): Boolean; virtual;   // カーソルの位置（シートの画面）。日本語の候補の窓を置くため
  end;

  TCsInput = class(TMemo)
  public
    Sheet: TCsheet;
    Composing: Boolean;       // IME で組み中
    EchoText: string;         // 図の上での編集：IME の確定文字が、あとから WM_CHAR で重ねて届くときの、捨てる文字
    ByIme: Boolean;           // 組み始めで入力に入った
    Pending: Integer;         // IME が確定したが、まだ WM_CHAR で届いていない文字の数（UTF-16）
    ImeMode: TCsImeMode;      // フォーカスを得たときの IME の状態
    procedure FlushPending;
    procedure ApplyImeMode;
  protected
    procedure DoEnter; override;
    procedure WndProc(var M: TLMessage); override;
  end;

  { ---------- TCsheet ---------- }
  { 点を打って描いた結果を受ける。ACol・ARow・ADX・ADY：1 つ目の点の置き場所（セルと、そのセルの左上からのずれ。点）。
    APts：全部の点の、1 つ目の点からの位置（点）。AClosed・ASmooth は、StartPointDraw に渡したもの }
  TCsPointDrawProc = procedure(ASheet: TCsheet; ACol, ARow, ADX, ADY: Integer; const APts: array of TCsPointF; AClosed, ASmooth: Boolean);

  TCsheet = class(TCustomGrid)
  private
    FData: TCsSheetData;                 // シートのデータ（データ層。段階 D2）
    FInvalPending: Boolean;              // 描き直しを頼んで、まだ描いていない（段階 D4）
    FZoom: Integer;
    FGridLineColor: TColor;
    FSizing: Boolean;
    // 選び（シートの番号。LCL の Col・Row・Selection は使わない）
    FActCol, FActRow: Integer;           // アクティブなセル
    FEndCol, FEndRow: Integer;           // 範囲の、アクティブなセルの反対の端
    FSelCols, FSelRows: Boolean;         // 列全体・行全体を選んでいる
    FDrag: (cdNone, cdCells, cdCols, cdRows, cdFill, cdImage, cdObj);   // cdFill：フィルハンドルを引いている（段階 F6）。cdImage：画像を引いている（段階 F9 の残し）。cdObj：浮かぶ物を引いている（S1）
    FSelImage: Integer;                  // 選んでいる画像（-1 は、なし）
    FSelObj: Integer;                    // 選んでいる浮かぶ物（-1 は、なし。S1）
    FImgHandle: Integer;                 // 引いている取っ手（-1 は、動かす。0..7 は、左上から時計回り）
    FPDraw: Boolean;                     // 点を打って描くモード（自由曲線。G5）
    FPDPts: array of TPoint;             // 打った点（画面の座標）
    FPDCur: TPoint;                      // 今のマウスの位置
    FPDClosed, FPDSmooth: Boolean;
    FPDProc: TCsPointDrawProc;
    FSelExtra: array of Integer;         // 選んでいる物のうち、FSelObj 以外（Ctrl・Shift を押しながら足した物。G4）
    FObjPrev: TCsObj;                    // 回転・変形のつまみを引いている間の、見せるだけの写し（離すと、本物に入れ替える。G2）
    FImgR0, FImgR: TRect;                // 引き始めの位置・いまの位置（画面）
    FLineP: TPoint;                      // 線の端を引いている間の、指の位置（画面）
    FLineSnapObj, FLineSnapSite: Integer;   // 線の端が吸い付く物・接続点（-1・0 は、なし）
    FLineSnapPt: TPoint;                 // その接続点の画面の位置
    FImgPt0: TPoint;
    FDragPt: TPoint;
    FDragTimer: TTimer;
    FSelFrom, FSelTo: TPoint;            // 列・行全体の選びの、始めと終わり（X 列・Y 行）
    FPainted: Integer;
    FOnSelectionChange: TNotifyEvent;
    FSel: TCsRange;                      // 選んでいる範囲（列・行全体のときは使わない）
    // 入力（設計書 6.2）
    FInp: TCsInput;
    { 数式のブック・シートの番号・式を使うか・登録していない式などは、データ（FData。段階 D6） }
    FStrict: Boolean;
    FOnFormulaError: TCsFormulaErrorEvent;
    FOnCircular: TCsCircularEvent;
    FGroup: TCsheetBook;                 // このシートが入っている、シートのグループ（シートのタブの [＋] で、シートを足したとき。SheetGroup）
    FMode: (smReady, smType, smEdit);    // 準備・打ち始めた入力・F2 で入った入力
    FEC, FER: Integer;                   // 入力しているセル
    FCompText: string;                   // IME の組み中の文字
    FEditRich: Boolean;                  // 入力で、リッチテキストの並びを持っている（段階 F9 の残し）
    FEditTxt: string;                    // その並びが合っている文字（改行は #10）
    FEditRuns: TCsRichRuns;
    FSetting: Boolean;
    FPressing: Boolean;
    FObjEd: TCsObjEditor;                // 図の上で編集している物の編集者（なければ nil）
    FObjEdIdx: Integer;
    FObjEdMouse: Boolean;
    FReadOnly: Boolean;
    FEnterMoves: TCsEnterMoves;
    FModified: Boolean;
    FOnBeginEdit: TCsBeginEditEvent;
    FOnEndEdit: TCsEndEditEvent;
    FOnBeforeCellChange: TCsBeforeChangeEvent;
    FOnCellChange: TCsCellNotifyEvent;
    FOnRangeChange: TCsRangeEvent;
    FOnModified: TNotifyEvent;
    FOnStyleChange: TCsRangeEvent;
    // 元に戻す（設計書 13章）
    FOnBeforePaste: TCsPasteGateEvent;
    FOnPasted: TCsPastedEvent;
    FMeasure: TBitmap;
    FImgPics: array of record Data: RawByteString; Pic: TPicture; end;   // 段階 F9：画像の絵の覚え
    FAutoFitMax: Integer;
    FPainter: TCsPainter;
    FPainterStyle: TCsStyle;
    FCtxMenu: TPopupMenu;
    FCmtShown: string;                   // 段階 F3：マウスを乗せて出しているコメント（なければ ''）
    FCmtWin: THintWindow;
    FLinkDown: TPoint;                   // 段階 F4：リンクのセルで、左のボタンを押した（シートの番号。なければ -1）
    FFillHandle: Boolean;                // 段階 F6：フィルハンドルを出す
    FFillSrc, FFillDst: TCsRange;        // 段階 F6：引いているときの、元の範囲と先の範囲
    FOnHyperlinkClick: TCsHyperlinkEvent;
    FMiniForm: TCsMiniBar;
    FMiniOn, FCellMenu, FHeaderMenu: Boolean;
    FListeners: array of TCsNotifyProc;
    FOnCellMenuPopup: TCsMenuPopupEvent;
    FOnHeaderMenuPopup: TCsHeaderMenuPopupEvent;
    FOnInputChange: TCsInputChangeEvent;
    FOnZoomChange: TNotifyEvent;
    FOnChanged: TNotifyEvent;
    FOnFindRequest: TCsFindRequestEvent;
    FImeMode: TCsImeMode;                  // 入力受けの IME の状態（設計書 6.2。既定は、アプリの設定のまま）
    FResize: (rzNone, rzCol, rzRow);     // 見出しの境目のドラッグ
    FResIdx, FResStart, FResStartSize: Integer;
    FLastDown: TPoint;
    function GetEditing: Boolean;
    function GetStyleCount: Integer;
    procedure DataChanged(AData: TCsSheetData; AKinds: TCsDataChanges; const ARange: TCsRange);
    procedure InvalidateOnce;
    function GetDefW: Integer;
    function GetDefH: Integer;
    procedure SetImeModeProp(AValue: TCsImeMode);
    function HitBorder(X, Y: Integer; out AIsCol: Boolean; out AIndex: Integer): Boolean;
    function GetPainterActive: Boolean;
    procedure ApplyPainter;
    procedure RightClick(X, Y: Integer);
    procedure Notify(AKind: TCsNotifyKind; const AText: string = ''; AFlag: Boolean = False);
    procedure RequestFind(AReplace: Boolean);
    procedure DoHideMini(Data: PtrInt);
    function AddCmdItem(AMenu: TMenu; AParent: TMenuItem; const ACaption: string; ACommand: TCsCommand): TMenuItem;
    procedure MenuClick(Sender: TObject);
    procedure AfterStructure;
    function ShiftImpl(const ARange: TCsRange; AShift: TCsShift; AInsert: Boolean): Boolean;
    function FindFrom(const AText: string; AOptions: TCsFindOptions; AStartKey: Int64; AForward: Boolean; out AKey: Int64): Boolean;
    function ResizeTargets(AIsCol: Boolean; AIndex: Integer): TCsRange;
    procedure SetModified(AValue: Boolean);
    function WriteCell(ACol, ARow: Integer; const AText: string): Boolean;
    function UserSetCell(ACol, ARow: Integer; const AText: string): Boolean;
    procedure InputPlace;
    function BookOf: TCsheetBook;
    function GetDomain(ACreate: Boolean): TCsFormulaDomain;
    procedure JoinDomain(ADomain: TCsFormulaDomain);
    procedure LeaveDomain;
    procedure FormulaSync(ACol, ARow: Integer; ARefresh: Boolean = True);
    function NeedBook(AData: TCsSheetData; ACreate: Boolean): TCsWorkbook;
    procedure CircularHit(AData: TCsSheetData; ACol, ARow: Integer);
    procedure FormulaResults(AData: TCsSheetData);
    function StrictCheck(const ARaw: string; ACol, ARow: Integer): Boolean;
    function GetSheetNm: string;
    function GetFormulasEnabled: Boolean;
    procedure DataRecorded(AData: TCsSheetData);
    procedure DataChangedRange(AData: TCsSheetData);
    function GetLastChanged: TCsRange;
    procedure FillCore(const ARange: TCsRange; ADir: TCsFillDir);
    procedure DataModify(AData: TCsSheetData);
    procedure SetSheetNm(const AValue: string);
    procedure FormulaSyncKey(AKey: Int64; ARefresh: Boolean = True);
    procedure HiddenChanged;
    procedure FormulaResync(ACalc: Boolean; out ABad, AUnres: Integer);
    function FormulaCheck(const ARaw: string; ACol, ARow: Integer; out AMsg: string): Boolean;
    function GetEngine: TCsfEngine;
    function GetCalcMode: TCsfCalcMode;
    procedure SetCalcMode(AValue: TCsfCalcMode);
    function GetDynamicArrays: Boolean;
    procedure SetDynamicArrays(AValue: Boolean);
    procedure SetFormulasEnabled(AValue: Boolean);
    procedure AdjustOwn(const E: TCsfEdit; AJournal: TCsheet);
    procedure AdjustFormulas(const E: TCsfEdit);
    procedure RenameOwn;
    procedure JForeign(ASheet: TCsheet; AKey: Int64; const AOld, ANew: string);
    procedure ApplyForeign(const AEnt: TCsForeignEnt; AUndo: Boolean);
    function TransCell(const X: TCsCell; ADC, ADR: Integer): TCsCell;
    procedure CopyCore(ACutId: Integer; out ARange: TCsRange);
    procedure JBegin;
    procedure JEnd;
    procedure JFinish;
    procedure JCell(AKey: Int64);
    procedure JMerge;
    function FindMerge(ACol, ARow: Integer): Integer;
    function ExpandMerges(const ARange: TCsRange): TCsRange;
    function MergedRectOf(ACol, ARow: Integer): TRect;
    procedure JInt(AKind, AKey: Integer);
    function IntRead(AKind, AKey: Integer; out AValue: Integer): Boolean;
    procedure IntWrite(AKind, AKey: Integer; AHas: Boolean; AValue: Integer);
    procedure JApply(ARec: TCsUndoRec; AUndo: Boolean);
    procedure TrimUndo;
    procedure FreeUndoList(AList: Classes.TList);
    procedure SetModifiedProp(AValue: Boolean);
    procedure ImportBefore(AData: TCsSheetData);
    procedure SetUndoLimit(AValue: Integer);
    function GetUndoLimit: Integer;
    function GetFrozenRows: Integer;
    function GetFrozenCols: Integer;
    function StyleNeedsFit(AId: Integer): Boolean;
    function MeasureCell(ACol, ARow: Integer; const ACell: TCsCell): Integer;
    procedure FitRow(ARow: Integer);
    procedure FitColRows(ACol: Integer);
    procedure FitRowsOf(const ARange: TCsRange);
    procedure ApplyStyleCore(const ARange: TCsRange; const APatch: TCsStylePatch);
    function ProtectOk(ACommand: TCsCommand; const S: TCsRange): Boolean;   // 段階 F9
    procedure BorderCore(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TColor);
    procedure SideOf(ACol, ARow, ASide: Integer; AStyle: TCsLineStyle; AColor: TColor);
    procedure ToggleFont(AField: TCsStyleField);
    procedure NumberShortcut(ACat: TCsNumCategory; const AFmt: string);
    procedure InputReset;
    function CellVisible(ACol, ARow: Integer): Boolean;
    procedure EnsureEditVisible;
    procedure ApplyInputStyle;
    procedure InpKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure InpUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
    procedure InpChange(Sender: TObject);
    procedure InpExit(Sender: TObject);
    procedure MoveActive(DX, DY: Integer);
    procedure SetActiveInSel(ACol, ARow: Integer);
    procedure DeleteSelection;
    function GetCell(ACol, ARow: Integer): string;
    procedure SetCellRaw(ACol, ARow: Integer; const AText: string);
    function GetCellA1(const ARef: string): string;
    procedure SetCellA1(const ARef, AText: string);
    function GetSheetRows: Integer;
    function GetSheetCols: Integer;
    procedure SetSheetRows(AValue: Integer);
    procedure SetSheetCols(AValue: Integer);
    procedure SetFrozenRows(AValue: Integer);
    procedure SetFrozenCols(AValue: Integer);
    function GetShowHeaders: Boolean;
    function GetShowGridLines: Boolean;
    procedure SetShowHeaders(AValue: Boolean);
    procedure SetShowGridLines(AValue: Boolean);
    procedure SetGridLineColor(AValue: TColor);
    procedure SetZoom(AValue: Integer);
    procedure SetDefW(AValue: Integer);
    procedure SetDefH(AValue: Integer);
    function GetColW(ACol: Integer): Integer;
    procedure SetColW(ACol, AValue: Integer);
    function GetRowH(ARow: Integer): Integer;
    procedure SetRowH(ARow, AValue: Integer);
    function GetSel: TCsRange;
    procedure SetSel(const AValue: TCsRange);
    function GetUsed: TCsRange;
    function Key(ACol, ARow: Integer): Int64; inline;
    procedure PutCell(ACol, ARow: Integer; const ACell: TCsCell);
    function StyleIdOf(const AStyle: TCsStyle): Integer;
    function PatchId(AId: Integer; const APatch: TCsStylePatch): Integer;
    function BaseStyleId(ACol, ARow: Integer): Integer;
    procedure PatchCell(ACol, ARow: Integer; const APatch: TCsStylePatch);
    procedure ApplySizes;
    procedure FixFrozen;
    function Px(AValue: Integer): Integer;
    procedure CheckCell(ACol, ARow: Integer);
    procedure CheckRange(const ARange: TCsRange);
    function ParseRef(const S: string; out ACol, ARow: Integer): Boolean;
    procedure Select_(AActCol, AActRow, AEndCol, AEndRow: Integer; ACols, ARows: Boolean);
    function NextVisible(AIndex, AStep: Integer; AIsCol: Boolean): Integer;
    function JumpTo(ACol, ARow, DX, DY: Integer): TPoint;
    procedure DragTick(Sender: TObject);
    procedure DragUpdate;
    function HitFill(X, Y: Integer): Boolean;
    procedure FillTrack(ACol, ARow: Integer);
    procedure FillDrop(ACtrl: Boolean);
    procedure SetFillHandle(AValue: Boolean);
    procedure SetupFont(ACanvas: TCanvas; const AStyle: TCsStyle);
    function DrawColorOf(ACol, ARow: Integer; const S: TCsStyle): TColor;
    procedure RichFontOn(ACanvas: TCanvas; const S: TCsStyle; const R: TCsRichRun; ABase: TColor);
    function RichLayout(ACanvas: TCanvas; const S: TCsStyle; const T: string; const Rr: TCsRichRuns; AWidth: Integer;
      AWrap: Boolean; ABase: TColor): TCsRichLines;
    procedure PaintRichLines(ACanvas: TCanvas; const S: TCsStyle; const Rr: TCsRichRuns; const Lines: TCsRichLines;
      const Tr: TRect; HA: TCsHAlign; ABase: TColor);
    function FontHeightOf(const AStyle: TCsStyle): Integer;
    function IsNum(const ACell: TCsCell): Boolean;
    function ResultKind(const ACell: TCsCell): TCsKind;
  protected
    { 命令が、ユーザーに聞くところ（継承して、差し替えられる。試験で使う） }
    function AskShift(AInsert: Boolean; out AShift: TCsShift): Boolean; virtual;
    function AskNumber(const ATitle: string; var AValue: Integer): Boolean; virtual;
    procedure Notice(const AMsg: string); virtual;
    { はい・いいえを聞く（結合で値が消えるときなど。テストで差し替える） }
    function AskConfirm(const AMsg: string): Boolean; virtual;
    { 関数の挿入の画面（設計書 7.4.5）で、関数を選ぶ。テストで差し替える }
    function AskFunction(out AName: string): Boolean; virtual;
    { 文字を聞く（シート名の変更など。テストで差し替える） }
    function AskText(const ATitle: string; var AText: string): Boolean; virtual;
    { 再表示するシートを選ぶ画面（段階 F9）。ANames は非表示のシートの名前、AIndex は選んだ番号（ANames の） }
    function AskUnhideSheet(ANames: TStrings; var AIndex: Integer): Boolean; virtual;
    { 保護の画面（段階 F9）：AskProtect はパスワードと許すこと、AskPassword は解除のパスワード }
    function AskProtect(var APassword: string; var AAllow: TCsProtectOptions): Boolean; virtual;
    function AskPassword(const ATitle: string; var APassword: string): Boolean; virtual;
    { テーブルのスタイルの画面（設計書 7.4.6）で、範囲・スタイル・選択肢を選ぶ。テストで差し替える }
    function AskTableStyle(var ARange: TCsRange; var AStyle: Integer; var AOptions: TCsTableOptions): Boolean; virtual;
    { コメントの挿入・編集（段階 F3）。AText に今のコメント（なければ ''）。OK なら True }
    function AskComment(var AText: string): Boolean; virtual;
    procedure MouseLeave; override;
    procedure ShowComment(ACol, ARow: Integer);
    function IsLinkCell(ACol, ARow: Integer): Boolean;
    procedure GoToLocation(const ALoc: string);
    { ハイパーリンク（段階 F4）：画面（リンク先と、表示の文字）。外へのリンクを開く（既定は OpenURL） }
    function AskHyperlink(var ATarget, AText: string): Boolean; virtual;
    procedure OpenExternalLink(const AUrl: string); virtual;
    { 条件付き書式（段階 F5）：規則を決める画面（ARule.Range は、選んだ範囲） }
    function AskCondFormat(var ARule: TCsCondRule): Boolean; virtual;
    { 並べ替え（段階 F9）：キー・見出し・大文字と小文字・列の並べ替えを決める画面 }
    function AskSort(var ARange: TCsRange; var AOptions: TCsSortOptions): Boolean; virtual;
    { 連続データの作成（段階 F6 の残し）：範囲・種類・日付の単位・傾向・増分値・停止値を決める画面 }
    function AskFillSeries(const ARange: TCsRange; var AOptions: TCsSeriesOptions): Boolean; virtual;
    { 今日の日付（年のない日付に使う。テストで差し替える） }
    function Today: TDateTime; virtual;
    { 表示の文字を作る }
    function CellTextOf(ACol, ARow: Integer): string; virtual;
    procedure DrawAllRows; override;
    procedure KeyDown(var AKey: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
    procedure DoEnter; override;
    procedure TopLeftChanged; override;
    procedure VisualChange; override;
    { 編集してよいセルか（継承する側が、制限を足せる） }
    function CanEdit(ACol, ARow: Integer): Boolean; virtual;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure FontChanged(Sender: TObject); override;
    procedure DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy; const AXProportion, AYProportion: Double); override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { セルの読み書き（設計書 9.3） }
    property Cell[ACol, ARow: Integer]: string read GetCell write SetCellRaw; default;
    property CellA1[const ARef: string]: string read GetCellA1 write SetCellA1;
    function CellKind(ACol, ARow: Integer): TCsKind;
    { 数式の計算結果を、直接入れる（設計書 18.7）。読み込んだ結果（キャッシュ）や、FormulasEnabled = False のときの外部の計算のため。
      次に再計算されると、エンジンの計算結果に戻る。AKind は ckNumber・ckText・ckBool・ckError }
    procedure SetFormulaResult(ACol, ARow: Integer; AKind: TCsKind; ANum: Double; const AText: string);
    function CellResultKind(ACol, ARow: Integer): TCsKind;
    { 数式（TCsFormula_Design.md）。ブックに属するシートは、ブックで 1 つのエンジンを共有する }
    { シートのデータ（データ層。画面を通さずに速く扱うとき。段階 D4） }
    property Data: TCsSheetData read FData;
    property Engine: TCsfEngine read GetEngine;
    { こぼれ出し：アンカー（式のセル）の、いまの範囲（アンカー込み）。こぼれていなければ False }
    function SpillRange(ACol, ARow: Integer; out ARange: TCsRange): Boolean;
    { こぼれ出しの子のセルの、アンカー。子でなければ False }
    function SpillAnchor(ACol, ARow: Integer; out AAnchorCol, AAnchorRow: Integer): Boolean;
    { 保存用：アンカーの、こぼれ出しの大きさ。固定の大きさ（古い配列数式）も含む }
    function SpillInfo(ACol, ARow: Integer; out ARows, ACols: Integer; out AFixed: Boolean): Boolean;
    property CalcMode: TCsfCalcMode read GetCalcMode write SetCalcMode;
    { 動的配列か（既定は True：配列・範囲を、そのまま計算する。False：範囲は、暗黙の積集合で 1 つの値にする（古い式の動き））。ブック全体に効く }
    property DynamicArrays: Boolean read GetDynamicArrays write SetDynamicArrays;
    procedure Calculate;
    procedure CalculateFull;
    { すべての式を計算し直し、結果が変わったセルの数を返す（0 なら整合。結果は、正しい値に直る） }
    function VerifyFormulas: Integer;
    { 名前の定義（E15。TCsFormula_TestSpec.md 168 章）。AScope は -1 = ブック全体（単体のシートなら、そのシート全体）、
      0 から = その番号のシートだけ（SheetIdOf）。ADef は式の文字（`=Sheet1!$A$1:$A$3`・`=0.1`。先頭の = は省いてもよい）。
      名前の変更は、使う式の文字も直す。元に戻すの対象にはしない }
    function DefineName(const AName, ADef: string; AScope: Integer = -1): Boolean;
    function DeleteName(const AName: string; AScope: Integer = -1): Boolean;
    function RenameName(const AOld, ANew: string; AScope: Integer = -1): Boolean;
    function NameText(const AName: string; AScope: Integer = -1): string;
    { 名前の範囲（このシートから見た名前）。範囲の名前でなければ False。ASheet は、範囲のあるシート }
    function NameRange(const AName: string; out ARange: TCsRange; out ASheet: TCsheet): Boolean;
    { 名前の範囲で使う、このシートの番号 }
    function SheetIdOf: Integer;
    { 式のセルが、エンジンに登録されているか（構文の誤り・未対応の形は False） }
    function CellFormulaOk(ACol, ARow: Integer): Boolean;
    function CellNum(ACol, ARow: Integer): Double;
    function CellText(ACol, ARow: Integer): string;
    procedure SetCell(ACol, ARow: Integer; const AText: string);
    { 入力（設計書 6.2）。キーボードの操作を、プログラムから送るためにも使う }
    function BeginEdit(AKeepContent: Boolean = True): Boolean;
    function CommitEdit: Boolean;
    procedure CancelEdit;
    procedure InputKey(var AKey: Word; AShift: TShiftState);
    procedure EditRichSync;
    procedure EditRichToggle(AField: TCsStyleField);
    procedure InputText(const AText: string);
    function InputHandle: THandle;
    function InputControl: TCsInput;
    property Editing: Boolean read GetEditing;
    property Modified: Boolean read FModified write SetModifiedProp;
    { 元に戻す・やり直し（設計書 13章） }
    procedure Undo;
    procedure Redo;
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    procedure BeginGroup;
    procedure EndGroup;
    procedure BeginImport;
    procedure EndImport;
    procedure ClearUndo;
    { 状態を、文字列にする（試験・診断用。全セルの内容と書式、列幅・行高・非表示・固定） }
    function StateText: string;
    { クリップボード（設計書 8章） }
    procedure Copy;
    procedure Cut;
    procedure Paste(AMode: TCsPasteMode = pmAll);
    function ClipboardIsSheet: Boolean;
    function RangeOf(const ARef: string): TCsRange;
    function ColName(ACol: Integer): string;
    function ColIndex(const AName: string): Integer;
    { 書式（設計書 9.4） }
    procedure ApplyStyle(const ARange: TCsRange; const APatch: TCsStylePatch);
    procedure SetBorderPreset(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TColor);
    function StyleAt(ACol, ARow: Integer): TCsStyle;
    function StyleIdAt(ACol, ARow: Integer): Integer;
    procedure SetNumberFormat(const ARange: TCsRange; ACategory: TCsNumCategory; const AFormat: string);
    procedure SetFont(const ARange: TCsRange; const AName: string; ASize: Double; AStyles: TFontStyles; AColor: TColor);
    procedure SetFill(const ARange: TCsRange; AColor: TColor);
    property ColWidths[ACol: Integer]: Integer read GetColW write SetColW;
    property RowHeights[ARow: Integer]: Integer read GetRowH write SetRowH;
    function IsRowHidden(ARow: Integer): Boolean;
    function IsColHidden(ACol: Integer): Boolean;
    procedure HideCols(const ARange: TCsRange);
    procedure ShowCols(const ARange: TCsRange);
    procedure HideRows(const ARange: TCsRange);
    procedure ShowRows(const ARange: TCsRange);
    { 結合セル（設計書 18.6）。左上のセルが、値と書式を持つ }
    procedure MergeCells(const ARange: TCsRange);
    procedure UnmergeCells(const ARange: TCsRange);
    function MergeAt(ACol, ARow: Integer): TCsRange;      // そのセルが入る結合の範囲（なければ、そのセルだけ）
    function IsMerged(ACol, ARow: Integer): Boolean;
    function MergedCount: Integer;
    function MergedArea(AIndex: Integer): TCsRange;
    { 行・列・セルの挿入と削除（設計書 6.4）。挿入で、端から押し出されるセルに内容があるときや、結合を分けてしまうときは、False を返して何も変えない }
    function InsertCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
    function DeleteCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
    { 並べ替え・フィル（設計書 9.5）。範囲に結合があると、並べ替えは ECsSort }
    procedure Sort(const ARange: TCsRange; AKeyCol: Integer; AAscending, AHasHeader: Boolean);
    procedure SortEx(const ARange: TCsRange; const AOptions: TCsSortOptions);   // 段階 F9：複数のキー・列の並べ替え
    function GuessSortHeader(const ARange: TCsRange; AByCols: Boolean): Boolean; // 初めの行（列）が見出しらしいか
    { シートの保護（段階 F9）。保護すると、ロックしたセル（書式の Unlocked でないセル）は、画面から変えられない。
      AAllow で許したこと（書式・行の挿入など）だけできる。ProtectSheet は、もう保護してあれば False。
      UnprotectSheet は、パスワードが違えば False。どちらも元に戻すの記録を消す（Excel と同じ） }
    function ProtectSheet(const APassword: string = ''; AAllow: TCsProtectOptions = CsDefaultProtect): Boolean;
    function UnprotectSheet(const APassword: string = ''): Boolean;
    function SheetProtected: Boolean;
    function ProtectAllow: TCsProtectOptions;
    function CellLocked(ACol, ARow: Integer): Boolean;            // 保護していて、ロックしたセル
    function RangeLocked(const ARange: TCsRange): Boolean;        // 範囲に、保護していてロックしたセルがある
    procedure SetCellsLocked(const ARange: TCsRange; ALocked: Boolean);   // セルのロック（書式の Unlocked の反対）
    procedure FillDown(const ARange: TCsRange);
    procedure FillRight(const ARange: TCsRange);
    { 関数を入れる（設計書 7.4.5）。入力中でなければ「=名前()」で入力を始め、入力中なら、カーソルの位置に「名前()」。カーソルは、かっこの中 }
    procedure InsertFunction(const AName: string);
    procedure FillUp(const ARange: TCsRange);        // 下の端の行を、上へ
    procedure FillLeft(const ARange: TCsRange);      // 右の端の列を、左へ
    { 段階 F6：元の範囲を、先の範囲へ伸ばす（フィルハンドル・連続データ。TCsSheetData.AutoFill）。1 回で元に戻る }
    function AutoFill(const ASource, ATarget: TCsRange; AMode: TCsAutoFillMode = afAuto): Boolean;
    { 段階 F6 の残し：連続データの作成（Excel の「連続データ」。TCsSheetData.FillSeries）。1 回で元に戻る }
    function FillSeries(const ARange: TCsRange; const AOptions: TCsSeriesOptions): Boolean;
    function SeriesDefaults(const ARange: TCsRange): TCsSeriesOptions;
    { 段階 F6：フィルハンドルの四角（画面の点。出さないときは空） }
    function FillHandleRect: TRect;
    { 検索・置換（設計書 11.3）。行ごとに左から右。終わり（FindPrev では始まり）で False。選びは動かさない }
    function Find(const AText: string; AOptions: TCsFindOptions; AFrom: TPoint): Boolean;
    function FindNext(const AText: string; AOptions: TCsFindOptions): Boolean;
    function FindPrev(const AText: string; AOptions: TCsFindOptions): Boolean;
    function CountMatches(const AText: string; AOptions: TCsFindOptions): Int64;
    function ReplaceAll(const AFind, ARepl: string; AOptions: TCsFindOptions): Int64;
    { 内容に合わせた列幅（上限 AutoFitMaxWidth）・行高 }
    procedure AutoFitCol(ACol: Integer);
    procedure AutoFitRow(ARow: Integer);
    { 保存・読み込み（設計書 11章）。この 1 枚を、独自の形式（.cxls。2 進数）で。誤りは ECsFormat。読み込む前の内容は、誤りのときは変わらない。
      ファイルは、拡張子で決める：.cxls（シート 1 枚の本として）・.csv（使っている範囲。読み込みは A1 から）。ほかの拡張子は ECsFormat
      （xlsx などは、本 TCsheetBook で）。読み込んだあとは、元に戻す記録が空・Modified が False }
    procedure SaveToStream(AStream: TStream);
    procedure LoadFromStream(AStream: TStream);
    procedure SaveToFile(const AFileName: string);
    procedure LoadFromFile(const AFileName: string);
    procedure ExportJson(AStream: TStream);          // この 1 枚の JSON（オブジェクト 1 つ。TCsheetBook が使う）
    procedure ImportJson(AData: TJSONObject);
    { CSV（設計書 11.2）。書き出しは Raw。読み込みは、4 章の規則で値を決め、全体が 1 回の操作。シートに収まらない分は、捨てて、その数を返す }
    procedure SaveToCsv(const AFileName: string; const ARange: TCsRange; AEncoding: TCsEncoding = ceUtf8Bom);
    procedure SaveToCsv(const AFileName: string; AEncoding: TCsEncoding = ceUtf8Bom);
    function LoadFromCsv(const AFileName: string; AStartCol: Integer = 0; AStartRow: Integer = 0; AEncoding: TCsEncoding = ceAuto): Integer;
    { 選んでいる範囲の、数のセルの個数と合計（状態バー用。設計書 10.3） }
    function SelectionStats(out ACount: Int64; out ASum: Double): Boolean;
    { シートの名前（TCsheetBook が決める。単独で使うときは、使わない） }
    property SheetName: string read GetSheetNm write SetSheetNm;
    { 書式の大きさが決まっていないセルの、実際の文字の大きさ（ポイント） }
    function DefaultFontPoints: Integer;
    property OnInputChange: TCsInputChangeEvent read FOnInputChange write FOnInputChange;
    property OnZoomChange: TNotifyEvent read FOnZoomChange write FOnZoomChange;
    { 部品（数式バー・状態バー・ボタン列など）が、変化を知るために登録する（複数可） }
    procedure AddListener(AProc: TCsNotifyProc);
    procedure RemoveListener(AProc: TCsNotifyProc);
    { 元に戻せる操作が 1 つ終わった・元に戻した・やり直した（内容・書式が変わったとき） }
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    { いちばん新しい操作で、値・書式が変わったセルを囲む範囲（Book.OnRangeChanged の中で読む）。
      打つ・貼り付け・フィル・消す・書式・並べ替え・挿入と削除・元に戻す・コードからの書き込み・取り込み（BeginImport〜EndImport で 1 回）のどれも }
    property LastChangedRange: TCsRange read GetLastChanged;
    { 共通の命令（設計書 7.5）。ミニツールバー・ボタン列・右クリックのメニュー・キーは、どれも、ここを呼ぶ }
    procedure Execute(ACommand: TCsCommand);
    function CommandEnabled(ACommand: TCsCommand): Boolean;
    function CommandChecked(ACommand: TCsCommand): Boolean;
    procedure BeginFormatPainter(ASticky: Boolean);
    property FormatPainterActive: Boolean read GetPainterActive;
    procedure HideMiniBar(ADeferred: Boolean = False);
    function BuildCellMenu: TPopupMenu;
    function BuildHeaderMenu(AIsCol: Boolean): TPopupMenu;
    function ContextMenuFor(AHeader: Boolean; AIsCol: Boolean = False): TPopupMenu;
    { 範囲（設計書 9.5） }
    procedure SelectRange(const ARange: TCsRange);
    procedure SelectA1(const ARef: string);
    { テーブルのスタイル（設計書 7.4.6）：範囲に、見本の色・太字・罫線を付ける（元に戻すは 1 回） }
    procedure ApplyTableStyle(const ARange: TCsRange; AStyle: Integer; AOptions: TCsTableOptions);
    { セルのまわりの表（値のあるセルが、となり・斜めで続く範囲）。空のセルなら、そのセルだけ }
    function TableRangeAt(ACol, ARow: Integer): TCsRange;
    procedure ClearContents(const ARange: TCsRange);
    procedure ClearFormats(const ARange: TCsRange);
    procedure ClearAll(const ARange: TCsRange);
    { コメント（段階 F3。Excel のメモ）。セルに持ち、挿入・削除・並べ替え・元に戻すで一緒に動く }
    function CommentAt(ACol, ARow: Integer): string;
    procedure SetComment(ACol, ARow: Integer; const AText: string);   // '' で消す
    { リッチテキスト（段階 F9）：文字の一部だけの書式。文字のセルだけ。打ち直すと消える。1 行の折り返さない文字は、並びの書式で描く }
    { 画像（段階 F9）：セル（Col, Row）の左上から DX, DY（点）に、Width × Height（点）で描く（拡大に合わせる）。
      セルの上・選択の枠の下に描く。足す・動かす・消すは、それぞれ 1 回で元に戻せる。
      マウスで押すと選び（取っ手を描く）、引いて動かす。取っ手で大きさ（Shift で角は縦横の比を保つ）。Delete で消す・Esc でやめる
      （段階 F9 の残し。読み取り専用・保護のシートでは、選ばない） }
    function ImageCount: Integer;
    function Image(AIndex: Integer): TCsImage;
    function AddImage(const AImg: TCsImage): Integer;
    function AddImageFile(const AFileName: string; ACol, ARow: Integer): Integer;   // png・jpeg・gif・bmp。大きさは、絵のまま
    procedure SetImage(AIndex: Integer; const AImg: TCsImage);
    procedure DeleteImage(AIndex: Integer);
    function ImageRect(AIndex: Integer): TRect;            // 画面の上の位置（見えなければ空）
    function ImageAt(X, Y: Integer): Integer;              // 点の下の画像（なければ -1）
    function ImgRectFrom(AIndex, ARefC, ARefR: Integer; const ARef: TPoint; out ARect: TRect): Boolean;
    function ImgPic(const AImg: TCsImage): TPicture;
    procedure ImgCacheClear;
    function ImageHandleAt(X, Y: Integer): Integer;       // 選んでいる画像の取っ手（0..7。なければ -1）
    function ImgEditable: Boolean;
    { クリップボードの画像：選んでいる画像を写す（ACut なら、消す）・画像を貼る（貼れたら True）・画像があるか }
    procedure CopyImage(ACut: Boolean);
    function PasteImage: Boolean;
    function ClipboardHasImage: Boolean;
    function ImgDragRect(X, Y: Integer; AShift: TShiftState): TRect;
    procedure ImgDrop(X, Y: Integer; AShift: TShiftState);
    function ImgKey(var AKey: Word; AShift: TShiftState): Boolean;
    function GetSelImage: Integer;
    procedure SetSelImage(AValue: Integer);
    property SelectedImage: Integer read GetSelImage write SetSelImage;   // 選んでいる画像（-1 は、なし）
    { S1（設計書 TCsheet_Extension_Design.md 3.5）：浮かぶ物（図形・グラフなど。TCsObj）。中身は FData.Objs。
      画像のあと、重なりの順（後ろほど上）に描く。押して選ぶ・引いて動かす・取っ手で大きさ（Shift で角は縦横の比）・
      Delete で消す・矢印で 1 点動かす（Shift で大きさ）・Enter とダブルクリックで、登録した編集（CsRegisterObjUI）・Esc でやめる。
      読み取り専用・保護のシートでは、選ばない }
    function ObjCount: Integer;
    { 複数の選択（G4）：Ctrl（または Shift）を押しながら物を押すと、選びを足す・外す。SelectedObjs は、選んでいる物の番号（小さい順）。
      GroupSelectedObjs：2 つ以上の図形・線・グループを 1 つのグループにする（1 回で元に戻せる）。UngroupSelectedObj：選んでいるグループを 1 段外す }
    { 点を打って描く（G5。自由曲線）。画面を 1 回ずつ押して点を打ち、ダブルクリック・Enter・右クリックで終える（Esc でやめる）。
      終えるとき AProc を呼ぶ：1 つ目の点があるセルとそこからのずれ（点）と、全部の点の、1 つ目の点からの位置（点）。
      点は、2 つ以上なければ呼ばない。AClosed・ASmooth は、AProc にそのまま渡す }
    procedure StartPointDraw(AClosed, ASmooth: Boolean; AProc: TCsPointDrawProc);
    procedure FinishPointDraw(ACancel: Boolean);
    function PointDrawing: Boolean;
    { セルとずれ（点）を、ずれがセルの中に収まるよう直す。ずれが負・セルより大きくてもよい }
    procedure AnchorFromOffset(var ACol, ARow, ADX, ADY: Integer);
    function SelectedObjs: TIntegerDynArray;
    procedure ToggleSelObj(AIndex: Integer);
    function GroupSelectedObjs: Boolean;
    function UngroupSelectedObj: Boolean;
    procedure DeleteSelectedObjs;
    { 画像と物を 1 本にした重なりの順を変える（G4）。AOp：0 最背面・1 1 つ背面へ・2 1 つ前面へ・3 最前面。1 回で元に戻せる }
    procedure ZOrderObj(AIndex, AOp: Integer);
    procedure ZOrderImage(AIndex, AOp: Integer);
    function Obj(AIndex: Integer): TCsObj;
    function AddObj(AObj: TCsObj): Integer;                 // AObj はシートのものになる（失敗したときは消す）
    procedure SetObj(AIndex: Integer; AObj: TCsObj);        // 入れ替える（AObj はシートのものになる）
    procedure DeleteObj(AIndex: Integer);
    procedure MoveObj(AFrom, ATo: Integer);                 // 重なりの順を変える
    function ObjRect(AIndex: Integer): TRect;               // 画面の上の位置（見えなければ空）
    procedure PointDrawAdd(X, Y: Integer);
    procedure PointDrawPaint(ACanvas: TCanvas);
    function IsObjSelected(AIndex: Integer): Boolean;       // 選んでいる物のどれかか（G4）
    function ObjHitPx(I, X, Y: Integer): Boolean;
    function ObjAt(X, Y: Integer): Integer;                 // 点の下の物（上のものから。なければ -1）
    function ObjHandleAt(X, Y: Integer): Integer;           // 選んでいる物の取っ手（0..7 は大きさ、8 は回転、9 から変形のつまみ。なければ -1）
    function ObjRotPt(const R: TRect; const P: TPoint; ADeg: Double): TPoint;     // 枠 R の中心を軸に、点を回す（画面）
    function ObjDragRect(X, Y: Integer; AShift: TShiftState): TRect;               // 引いている間の枠（回した物は、回した向きで大きさを変える）
    procedure ObjHandleDrag(X, Y: Integer; AShift: TShiftState);                   // 回転・変形のつまみを引いている間（見せる写しを更新）
    function ObjEditable: Boolean;
    { 浮かぶ物を選んでいて、ボタン列の書式（文字・色・配置）が、その物に効くか }
    function ObjFormatActive: Boolean;
    { 今の書式：浮かぶ物（書式が効く物）を選んでいれば、その物の書式。なければ、アクティブなセルの書式 }
    function CurrentStyle: TCsStyle;
    { 選んでいる浮かぶ物を、クリップボードに写す（ACut なら、消す）・貼る。貼れたら True }
    procedure CopyObj(ACut: Boolean);
    function PasteObj: Boolean;
    function ClipboardHasObj: Boolean;
    function EditObj(AIndex: Integer): Boolean;             // 登録した編集を呼ぶ（なければ False）
    function ObjDblClick(AIndex: Integer): Boolean;
    function ObjKey(var AKey: Word; AShift: TShiftState): Boolean;
    { 図の上での編集（種類ごとに CsRegisterObjEditor で登録した物）。始められなければ False }
    function BeginObjEdit(AIndex: Integer): Boolean;
    { 編集を終える。ACommit が True なら、直した物をシートに入れる（元に戻すは 1 回） }
    procedure EndObjEdit(ACommit: Boolean = True);
    function ObjEditing: Boolean;
    property ObjEditor: TCsObjEditor read FObjEd;
    { 編集者が、カーソルの位置が変わったと知らせる（日本語の窓の位置を合わせる） }
    procedure ObjEditCaretMoved;
    function ObjRightClick(X, Y: Integer): Boolean;
    function BuildObjMenu: TPopupMenu;
    procedure AddSheetCmdItems(AMenu: TPopupMenu);
    function AnchorRectFrom(ACol, ARow, ADX, ADY, AW, AH, ARefC, ARefR: Integer; const ARef: TPoint; out ARect: TRect): Boolean;
    function ObjRectFrom(AIndex, ARefC, ARefR: Integer; const ARef: TPoint; out ARect: TRect): Boolean;
    procedure NormalizeAnchor(var ACol, ARow, ADX, ADY: Integer);
    procedure OffsetObj(AIndex, ADX, ADY, ADW, ADH: Integer);   // 点の数だけ動かす・大きさを変える（1 回で元に戻せる）
    { 線の端（図形の直線・矢印の線）：端の位置・他の物の接続点へのくっつけ。点は、線の左上のセルが原点 }
    function SpanCols(AFrom, ATo: Integer): Integer;
    function SpanRows(AFrom, ATo: Integer): Integer;
    procedure ObjBoxRel(AIdx, ARefC, ARefR: Integer; out L, T, R, B: Integer);
    function SitePtRel(AIdx, ASite, ARefC, ARefR: Integer): TPoint;
    function ResolveSite(AIdx, ASite: Integer): Integer;
    function SitePx(AIdx, ASite: Integer; out APt: TPoint; out AAng: Double): Boolean;
    function SiteAng(AIdx, ASite: Integer; out AAng: Double): Boolean;
    function LineHitPx(I, X, Y: Integer): Boolean;
    function FindObjByName(const AName: string; AExclude: Integer): Integer;
    procedure EnsureObjName(AIdx: Integer);
    procedure LineEndsRel(AObj: TCsObj; out X0, Y0, X1, Y1: Integer);
    procedure LineSetEnds(AObj: TCsObj; X0, Y0, X1, Y1: Integer);
    function SnapSite(X, Y, AExclude: Integer; out AObj, ASite: Integer; out APt: TPoint): Boolean;
    function LinePxEnds(AIdx: Integer; out S0, E0: TPoint): Boolean;
    function SegDist2(const P, A, B: TPoint): Double;
    procedure LineDrop(X, Y: Integer);
    procedure LineMoveUpdate(X, Y: Integer);
    procedure SyncConnectors;
    procedure ObjDrop(X, Y: Integer; AShift: TShiftState);
    function ObjPaintScale: Double;
    procedure PaintObjAt(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect);
    procedure PaintObjSel(ACanvas: TCanvas; K: Integer; const Rc: TRect);
    procedure ObjMenuClick(Sender: TObject);
    procedure SheetCmdClick(Sender: TObject);
    function GetSelObj: Integer;
    procedure SetSelObj(AValue: Integer);
    property SelectedObj: Integer read GetSelObj write SetSelObj;          // 選んでいる浮かぶ物（-1 は、なし）
    { S1（3.3）：印刷の設定（変えると元に戻せる）・印刷範囲・見出しの繰り返し（名前 _xlnm.Print_Area・_xlnm.Print_Titles） }
    function GetPageSetup: TCsPageSetup;
    procedure SetPageSetup(const AValue: TCsPageSetup);
    property PageSetup: TCsPageSetup read GetPageSetup write SetPageSetup;
    function PrintArea: string;
    procedure SetPrintArea(const ARef: string);
    function PrintTitles: string;
    procedure SetPrintTitles(const ARef: string);
    function RichAt(ACol, ARow: Integer): TCsRichRuns;
    procedure SetRichText(ACol, ARow: Integer; const AText: string; const ARuns: TCsRichRuns);
    procedure ClearComments(const ARange: TCsRange);
    function CommentCount: Integer;
    property CommentShown: string read FCmtShown;                     // マウスを乗せて出しているコメント
    { ハイパーリンク（段階 F4）。ブックの中へは # で始める（#Sheet2!B3）。HyperlinkTarget は、開くときのリンク先（HYPERLINK の式も） }
    function HyperlinkAt(ACol, ARow: Integer): string;
    function HyperlinkTarget(ACol, ARow: Integer): string;
    procedure SetHyperlink(ACol, ARow: Integer; const ATarget: string);   // '' で消す
    procedure ClearHyperlinks(const ARange: TCsRange);
    function HyperlinkCount: Integer;
    { 条件付き書式（段階 F5。TCsheet_TestSpec.md 31 章）。0 がいちばん先。足す・消すは、元に戻せる }
    procedure AddCondRule(const ARule: TCsCondRule);
    procedure DeleteCondRule(AIndex: Integer);
    procedure ClearCondRules(const ARange: TCsRange);
    function CondRuleCount: Integer;
    function CondRule(AIndex: Integer): TCsCondRule;
    function CondStyleAt(ACol, ARow: Integer): TCsStyle;     // 規則の書式を重ねた、描くときの書式
    function CondVisualAt(ACol, ARow: Integer; out AVis: TCsCondVisual): Boolean;   // データバー・アイコン（段階 F5 の残し）
    { セルのリンクを開く（クリックと同じ）。リンクがなければ False }
    function FollowHyperlink(ACol, ARow: Integer): Boolean; virtual;
    property OnHyperlinkClick: TCsHyperlinkEvent read FOnHyperlinkClick write FOnHyperlinkClick;
    procedure EnsureVisible(ACol, ARow: Integer);
    { 描く }
    procedure PaintSheet(ACanvas: TCanvas);
    function DrawText(ACol, ARow: Integer): string;      // 描く文字（幅が足りない数は ####）
    function DrawColor(ACol, ARow: Integer): TColor;     // 描く文字の色
    { 状態 }
    property ActiveCol: Integer read FActCol;
    property ActiveRow: Integer read FActRow;
    property Selection: TCsRange read GetSel write SetSel;
    property UsedRange: TCsRange read GetUsed;
    function CellCount: Integer;
    { このシートに、シートのタブ（TCsSheetTabs）をつなぐと、このシートを 1 枚目にした、シートのグループ（TCsheetBook。目に見えない）ができる。
      デザイナで置いた TCsheet に、タブ・数式バー・ボタン列・状態バーを、Sheet でつないで、複数のシートを使うための仕組み }
    function SheetGroup(ACreate: Boolean = False): TCsheetBook;
    property StyleCount: Integer read GetStyleCount;
    property PaintedCells: Integer read FPainted;
    property LeftCol;
    property TopRow;
  published
    property SheetRowCount: Integer read GetSheetRows write SetSheetRows default 1000;
    property SheetColCount: Integer read GetSheetCols write SetSheetCols default 26;
    property ShowHeaders: Boolean read GetShowHeaders write SetShowHeaders default True;
    property ShowGridLines: Boolean read GetShowGridLines write SetShowGridLines default True;
    property GridLineColor: TColor read FGridLineColor write SetGridLineColor default $E0E0E0;
    property FrozenRows: Integer read GetFrozenRows write SetFrozenRows default 0;
    property FrozenCols: Integer read GetFrozenCols write SetFrozenCols default 0;
    property ZoomPercent: Integer read FZoom write SetZoom default 100;
    property AutoFitMaxWidth: Integer read FAutoFitMax write FAutoFitMax default 400;
    property MiniBar: Boolean read FMiniOn write FMiniOn default True;
    property CellMenu: Boolean read FCellMenu write FCellMenu default True;
    property HeaderMenu: Boolean read FHeaderMenu write FHeaderMenu default True;
    property DefaultColWidth: Integer read GetDefW write SetDefW default 64;
    property DefaultRowHeight: Integer read GetDefH write SetDefH default 20;
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    property FillHandle: Boolean read FFillHandle write SetFillHandle default True;   // 段階 F6
    property EnterMoves: TCsEnterMoves read FEnterMoves write FEnterMoves default emDown;
    { 入力受けの IME の状態。imDontCare は、アプリの設定のまま }
    property ImeMode: TCsImeMode read FImeMode write SetImeModeProp default imDontCare;
    property OnBeginEdit: TCsBeginEditEvent read FOnBeginEdit write FOnBeginEdit;
    property OnEndEdit: TCsEndEditEvent read FOnEndEdit write FOnEndEdit;
    property OnBeforeCellChange: TCsBeforeChangeEvent read FOnBeforeCellChange write FOnBeforeCellChange;
    property OnFormulaError: TCsFormulaErrorEvent read FOnFormulaError write FOnFormulaError;
    property OnCircularReference: TCsCircularEvent read FOnCircular write FOnCircular;
    { False にすると、式を計算しない（Raw に式の文字、結果は SetFormulaResult か読み込みだけ） }
    property FormulasEnabled: Boolean read GetFormulasEnabled write SetFormulasEnabled default True;
    property OnCellChange: TCsCellNotifyEvent read FOnCellChange write FOnCellChange;
    property OnRangeChange: TCsRangeEvent read FOnRangeChange write FOnRangeChange;
    property OnModified: TNotifyEvent read FOnModified write FOnModified;
    property OnStyleChange: TCsRangeEvent read FOnStyleChange write FOnStyleChange;
    property UndoLimit: Integer read GetUndoLimit write SetUndoLimit default 100;
    property OnBeforePaste: TCsPasteGateEvent read FOnBeforePaste write FOnBeforePaste;
    property OnPasted: TCsPastedEvent read FOnPasted write FOnPasted;
    { Ctrl+F・Ctrl+H（AReplace）。TCsheetBook が、検索の画面を出す }
    property OnFindRequest: TCsFindRequestEvent read FOnFindRequest write FOnFindRequest;
    { 右クリックのメニューが出る直前。AMenu に、アプリの項目を足せる }
    property OnCellMenuPopup: TCsMenuPopupEvent read FOnCellMenuPopup write FOnCellMenuPopup;
    property OnHeaderMenuPopup: TCsHeaderMenuPopupEvent read FOnHeaderMenuPopup write FOnHeaderMenuPopup;
    property Align;
    property Anchors;
    property BorderSpacing;
    property BorderStyle;
    property Color;
    property Constraints;
    property Enabled;
    property Font;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ScrollBars;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property Visible;
    property OnClick;
    property OnEnter;
    property OnExit;
  end;

type
  TCsheetToolbar = class;

  { ---------- 検索・置換の画面（設計書 11.3）。TCsheetBook が持つ ---------- }
  TCsFindDialog = class(TForm)
  private
    FBook: TCsheetBook;
    FEdFind, FEdRepl: TEdit;
    FChkCase, FChkWhole, FChkRegex, FChkSel: TCheckBox;
    FLblMsg: TLabel;
    FBtnNext, FBtnAll, FBtnClose: TButton;
    procedure DoNext(Sender: TObject);
    procedure DoAll(Sender: TObject);
    procedure DoClose(Sender: TObject);
    function Opts: TCsFindOptions;
  public
    constructor CreateFor(ABook: TCsheetBook);
    procedure Open(const AFind: string; AReplace: Boolean);
    property Message: TLabel read FLblMsg;
  end;

  TCsSheetEvent = procedure(Sender: TObject; AIndex: Integer) of object;
  TCsSheetNotifyEvent = procedure(Sender: TObject; ASheet: TCsheet) of object;
  TCsSheetRangeEvent = procedure(Sender: TObject; ASheet: TCsheet; const ARange: TCsRange) of object;
  TCsConfirmDeleteEvent = procedure(Sender: TObject; AIndex: Integer; var Allow: Boolean) of object;
  { TCsheetBook から、つないだ部品への通知 }
  { 読み込み・書き込みの進み具合。psBegin：始まり、psStep：途中（ACurrent / ATotal。ATotal = 0 は、全体が分からない）、psEnd：終わり }
  TCsProgressStage = (psBegin, psStep, psEnd);
  TCsProgressEvent = procedure(Sender: TObject; ASave: Boolean; AStage: TCsProgressStage; ACurrent, ATotal: Integer) of object;
  TCsBookNotify = (bnActive, bnAdded, bnDeleted, bnRenamed, bnMoved, bnZoom, bnVisibility, bnBusyBegin, bnBusyStep, bnBusyEnd);   // bnBusy…：読み込み・書き込み（Begin の AIndex = 1 は書き込み。Step の AIndex・AIndex2 = 今・全体）   // bnVisibility：AIndex = -1 は全部

  { ---------- 部品の共通の土台（設計書 10.5）：数式バー・状態バー・ボタン列・タブ ----------
    TCsheetBook（Book）につなぐと、Book の今のシートに付いてくる。1 枚の TCsheet だけを使うときは、Sheet につなぐ }
  TCsPartBase = class(TCustomPanel)
  private
    FBook: TCsheetBook;
    FSheet: TCsheet;
    FBound: TCsheet;                 // 今、通知を受けているシート
    FAutoBook: Boolean;              // FBook は、Sheet から自動でつないだ（シートのグループ。TCsheet.SheetGroup）
    procedure SetBook(AValue: TCsheetBook);
    procedure BindBook(AValue: TCsheetBook);
    procedure SetSheet(AValue: TCsheet);
    procedure AttachGroup;
  protected
    procedure Loaded; override;
    { Sheet が決まったとき（タブは、ここで、シートのグループを作る） }
    procedure SheetAssigned; virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    function CurrentSheet: TCsheet;
    procedure SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean); virtual;
    procedure BoundChanged; virtual;
    procedure BookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Rebind;
    procedure ForgetSheet(ASheet: TCsheet);
    procedure HandleBookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer);
  published
    property Book: TCsheetBook read FBook write SetBook;
    property Sheet: TCsheet read FSheet write SetSheet;
  end;

  { 数式バー（設計書 10.2）：名前ボックス・✓・✕・内容の入力欄 }
  TCsFormulaBar = class(TCsPartBase)
  private
    FNameBox, FFormula: TEdit;
    FBtnNo, FBtnYes, FBtnFx: TButton;
    FSyncing: Boolean;
    procedure NameKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormulaKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure NameExit(Sender: TObject);
    procedure YesClick(Sender: TObject);
    procedure NoClick(Sender: TObject);
    procedure FxClick(Sender: TObject);
  protected
    procedure SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean); override;
    procedure BoundChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Refresh;
    function NameBoxText: string;
    function FormulaText: string;
    function GoToRef(const ARef: string): Boolean;        // 名前ボックスに打った番地へ移る
    procedure CommitFormulaBar;                            // ✓
    procedure CancelFormulaBar;                            // ✕
    procedure SetFormulaBarText(const AText: string);
  published
    property Align default alTop;
    property Anchors;
    property Visible;
  end;

  { 状態バー（設計書 10.3）：状態・統計・拡大率。アプリの項目は AddPanel で足す }
  TCsStatusBar = class(TCsPartBase)
  private
    FLblState, FLblStats, FLblZoom: TLabel;
    FZoomBar: TTrackBar;
    FProgress: TProgressBar;
    FShowProgress: Boolean;
    FReadyText, FEditText: string;
    FSyncing: Boolean;
    procedure ZoomBarChange(Sender: TObject);
    procedure SetReadyText(const AValue: string);
    procedure SetEditText(const AValue: string);
  protected
    procedure SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean); override;
    procedure BoundChanged; override;
    procedure BookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Refresh;
    function StatsText: string;
    function StateText: string;
    function ProgressVisible: Boolean;
    function ProgressPosition: Integer;
    { アプリの項目（ラベル）を、右の端（拡大率の左）に足す。文字や色は、返したラベルで直す }
    function AddPanel(AWidth: Integer): TLabel;
    { 「準備完了」「入力」の文字。空なら、既定 }
    property ReadyText: string read FReadyText write SetReadyText;
    property EditText: string read FEditText write SetEditText;
  published
    { 読み込み・書き込みの間、プログレスバーを出す（既定 True） }
    property ShowProgress: Boolean read FShowProgress write FShowProgress default True;
    property Align default alBottom;
    property Anchors;
    property Visible;
  end;

  { シートのタブ（設計書 10.4）。Book が要る }
  TCsSheetTabs = class(TCsPartBase)
  private
    FTabs: TCTabBar;
    FMenu: TPopupMenu;
    FSyncing: Boolean;
    FClickTick: QWord;
    FClickIdx: Integer;
    FClickPt: TPoint;
    FDblPending: Boolean;
    procedure Rebuild;
    procedure TabPlusClick(Sender: TObject);
    procedure TabClick(Sender: TObject; AIndex: Integer);
    procedure TabMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure PageRename(Sender: TObject; APage: TCTabSheet; var ACaption: string; var CanRename: Boolean);
    procedure PageMoved(Sender: TObject; APage: TCTabSheet; AOldIndex, ANewIndex: Integer);
    procedure MenuPopup(Sender: TObject);
    procedure MenuInsert(Sender: TObject);
    procedure MenuDelete(Sender: TObject);
    procedure MenuLeft(Sender: TObject);
    procedure MenuRight(Sender: TObject);
    procedure MenuHide(Sender: TObject);
    procedure MenuUnhide(Sender: TObject);
    function PopupIdx: Integer;
    procedure SyncTabVisible(AIndex: Integer);
  protected
    procedure BoundChanged; override;
    procedure SheetAssigned; override;
    procedure BookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    property TabBar: TCTabBar read FTabs;
  published
    property Align default alBottom;
    property Anchors;
    property Visible;
  end;

  { xlsx を読み込んだときに、捨てた・近似した項目の一覧（設計書 18.9） }
  TCsXlsxReport = uCsDataFile.TCsXlsxReport;   // 段階 D8：データ層へ移した

  { ---------- TCsheetBook：シートの入れ物（設計書 10章） ----------
    シートの管理（追加・削除・名前・移動・今のシート・拡大率）をする。
    UseBuiltIn が True（既定）のときは、ボタン列・数式バー・タブ・状態バーを内側に持つ（全部入り）。
    False にすると、それらを持たない。アプリが、TCsheetToolbar・TCsFormulaBar・TCsSheetTabs・TCsStatusBar を
    好きな場所に置いて、Book プロパティでつなぐ }
  TCsheetBook = class(TCustomPanel)
  private
    FSheets: Classes.TList;                // TCsheet（所有は、この部品）
    FParts: Classes.TList;                 // つないだ部品（TCsPartBase）
    FActive: Integer;
    FUseBuiltIn: Boolean;
    FToolbar: TCsheetToolbar;
    FFormulaBar: TCsFormulaBar;
    FSheetTabs: TCsSheetTabs;
    FStatusBar: TCsStatusBar;
    FZoom: Integer;
    FShowToolbar, FShowFormulaBar, FShowTabs, FShowStatusBar: Boolean;
    FSyncing: Boolean;
    FFind: TCsFindDialog;
    FDom: TCsFormulaDomain;                // 数式エンジンの入れ物（最初に式が要るとき作る）
    FNoRewrite: Integer;                   // 読み込みの間は、式の参照を直さない
    FHost: TCsheet;                        // シートのグループ：1 枚目の、外から置かれたシート（Book は、所有しない）
    FOnActiveSheetChange: TNotifyEvent;
    FOnSheetAdded, FOnSheetDeleted, FOnSheetRenamed: TCsSheetEvent;
    FOnProgress: TCsProgressEvent;
    FBusy: Boolean;                        // 読み込み・書き込みの途中
    FBusySave: Boolean;
    FBusyCur, FBusyTotal: Integer;
    FOnConfirmDelete: TCsConfirmDeleteEvent;
    FOnSelectionChange, FOnCellsChanged, FOnEditBegin, FOnEditEnd: TCsSheetNotifyEvent;
    FOnRangeChanged: TCsSheetRangeEvent;
    procedure BusyBegin(ASave: Boolean);
    procedure BusyStep(ACurrent, ATotal: Integer);
    procedure BusyEnd;
    function GetCount: Integer;
    function GetSheet(AIndex: Integer): TCsheet;
    function GetActiveSheet: TCsheet;
    function GetTabBar: TCTabBar;
    procedure SetActiveIndex(AValue: Integer);
    procedure SetZoom(AValue: Integer);
    procedure SetUseBuiltIn(AValue: Boolean);
    procedure SetShowFormulaBar(AValue: Boolean);
    procedure SetShowToolbar(AValue: Boolean);
    procedure SetShowTabs(AValue: Boolean);
    procedure SetShowStatusBar(AValue: Boolean);
    function NewSheetObject: TCsheet;
    procedure AttachHost(AHost: TCsheet);
    procedure CopyLook(ASource, ADest: TCsheet);
    procedure BuildBuiltIn;
    procedure FreeBuiltIn;
    procedure NotifyParts(AKind: TCsBookNotify; AIndex: Integer = -1; AIndex2: Integer = -1);
    procedure SheetListener(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { シート（設計書 10.1）。1 つは、必ず残る }
    property SheetCount: Integer read GetCount;
    property Sheets[AIndex: Integer]: TCsheet read GetSheet;
    function ByName(const AName: string): TCsheet;
    function IndexOfName(const AName: string): Integer;
    function AddSheet(const AName: string = ''): TCsheet;
    function DeleteSheet(AIndex: Integer): Boolean;       // 最後の 1 つは、False
    procedure MoveSheet(AFrom, ATo: Integer);
    function RenameSheet(AIndex: Integer; const AName: string): Boolean;   // 決まりに合わなければ、False（元の名前のまま）
    { 非表示のシート（段階 F9）。表示のシートは、必ず 1 枚は残る（隠せない・消せない） }
    function SheetVisibility(AIndex: Integer): TCsSheetVisibility;
    function VisibleSheetCount: Integer;
    function NearestVisible(AIndex: Integer): Integer;
    function HideSheet(AIndex: Integer; AVeryHidden: Boolean = False): Boolean;
    function UnhideSheet(AIndex: Integer): Boolean;
    function UnhideSheetAsk(AAsk: TCsheet = nil): Boolean;
    procedure SyncVisibility;
    function IsValidSheetName(const AName: string): Boolean;
    function UniqueName(const ABase: string; AExceptIndex: Integer): string;
    { タブの操作から（タブの側は、すでに動いている）。部品どうしの内部の連絡 }
    procedure SheetRenamedByTab(AIndex: Integer; const AName: string);
    procedure SheetMovedByTab(AFrom, ATo: Integer);
    function ConfirmDelete(AIndex: Integer): Boolean;
    { ブックの保護（段階 F9）：シートの構成（挿入・削除・名前・移動・非表示・再表示）を、画面から変えられなくする }
    function ProtectBook(const APassword: string = ''): Boolean;
    function UnprotectBook(const APassword: string = ''): Boolean;
    function BookProtected: Boolean;
    function BookPasswordHash: string;                          // ブックの保護のパスワードのハッシュ（なければ空）
    function ProtectBookAsk(AAsk: TCsheet = nil): Boolean;    // 保護していなければ保護の画面、していれば解除の画面
    procedure ResyncFormulas(AReport: TCsXlsxReport);
    procedure ApplyEdit(const E: TCsfEdit);
    procedure RenameRewrite(AIndex: Integer; const ANewName: string);
    procedure LoadFromFileCore(const AFileName: string; out AReport: TCsXlsxReport);
    procedure AdjustObjsNoDomain(const E: TCsfEdit);
    function DataList: TCsSheetList;
    function NamesXml: string;
    function NamesJson: string;
    procedure LoadJsonNames(AData: TObject);
    { 数式エンジン（ブックで 1 つ）。なければ作る }
    function EnsureDomain: TCsFormulaDomain;
    function GetEngine: TCsfEngine;
    function GetCalcMode: TCsfCalcMode;
    procedure SetCalcMode(AValue: TCsfCalcMode);
    function GetDynamicArrays: Boolean;
    procedure SetDynamicArrays(AValue: Boolean);
    procedure Calculate;
    procedure CalculateFull;
    { 名前の定義（E15）。AScopeIndex は -1 = ブック全体、0 から = その番号（Sheets[]）のシートだけ }
    function DefineName(const AName, ADef: string; AScopeIndex: Integer = -1): Boolean;
    function DeleteName(const AName: string; AScopeIndex: Integer = -1): Boolean;
    function RenameName(const AOld, ANew: string; AScopeIndex: Integer = -1): Boolean;
    function NameText(const AName: string; AScopeIndex: Integer = -1): string;
    function NameCount: Integer;
    { AScopeIndex は -1 = ブック全体・0 から = シートの番号（Sheets[]） }
    procedure NameAt(AIndex: Integer; out AName: string; out AScopeIndex: Integer; out ADef: string);
    { 非表示の名前か（xlsx の hidden。読み書きで、残すだけ） }
    function NameHiddenAt(AIndex: Integer): Boolean;
    property Engine: TCsfEngine read GetEngine;
    property CalcMode: TCsfCalcMode read GetCalcMode write SetCalcMode;
    { 動的配列か（既定は True：配列・範囲を、そのまま計算する。False：範囲は、暗黙の積集合で 1 つの値にする（古い式の動き））。ブック全体に効く }
    property DynamicArrays: Boolean read GetDynamicArrays write SetDynamicArrays;
    property ActiveSheet: TCsheet read GetActiveSheet;
    { 隣の表示のシートへ移る（ADir：1 で次、-1 で前。非表示は飛ばす。端では動かない）。動けたら True }
    function StepSheet(ADir: Integer): Boolean;
    property ActiveIndex: Integer read FActive write SetActiveIndex;
    { 部品を登録する（TCsPartBase が自分で呼ぶ） }
    procedure RegisterPart(APart: TCsPartBase);
    procedure UnregisterPart(APart: TCsPartBase);
    { 数式バー・状態バーの今の表示（全部入りのとき。試験・診断用） }
    function NameBoxText: string;
    function FormulaText: string;
    function StatsText: string;
    function StateText: string;
    function GoToRef(const ARef: string): Boolean;
    procedure CommitFormulaBar;
    procedure CancelFormulaBar;
    procedure SetFormulaBarText(const AText: string);
    { 検索：最後まで行ったら、先頭から、もう一度だけ探す }
    function FindNextWrap(const AText: string; AOptions: TCsFindOptions): Boolean;
    procedure ShowFindDialog(AReplace: Boolean);
    { 保存・読み込み（設計書 11.1）：全シート。独自の形式（.cxls。2 進数）。誤りは ECsFormat（そのとき、今の内容は変わらない）。
      ストリームは、いつも .cxls の形。
      ファイルは、拡張子で形式を決める（大小は問わない）：.cxls・.xlsx・.xls・.ods は全部のシート、.csv・.html・.md・.wiki は
      今のシート 1 枚を書く。読み込みは、.csv は今のシートの A1 から、.html・.md・.wiki は表ごとにシート 1 枚。
      知らない拡張子・読めない中身は、ECsFormat。AReport：捨てた・書けなかったもの（なければ nil。呼んだ側が解放する）。
      形式を自分で選ぶ・細かく指定するときは、SaveToXlsx・LoadFromHtml などの、形式ごとのメソッドを使う }
    procedure SaveToStream(AStream: TStream);
    procedure LoadFromStream(AStream: TStream);
    procedure SaveToFile(const AFileName: string); overload;
    procedure SaveToFile(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure LoadFromFile(const AFileName: string); overload;
    procedure LoadFromFile(const AFileName: string; out AReport: TCsXlsxReport); overload;
    { xlsx（設計書 18章）：全シート。書き出しは、Excel と LibreOffice で開ける。読み込みで捨てた項目は、AReport に（呼び出した側が、解放する） }
    procedure SaveToXlsx(const AFileName: string);
    procedure LoadFromXlsx(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure LoadFromXlsx(const AFileName: string); overload;
    { 段階 F8：ods（OpenDocument の表計算）。試験仕様 33 章 }
    procedure SaveToOds(const AFileName: string);
    procedure LoadFromOds(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure LoadFromOds(const AFileName: string); overload;
    { 段階 F10：xls（Excel 97〜2003）。AReport：書けなかったもの・読めなかったもの（呼んだ側が解放する） }
    procedure SaveToXls(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure SaveToXls(const AFileName: string); overload;
    procedure LoadFromXls(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure LoadFromXls(const AFileName: string); overload;
    { 段階 F11：HTML。書き出すのは、今のシートだけ（<table> 1 つ）。読み込みは <table> ごとにシート 1 枚 }
    procedure SaveToHtml(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure SaveToHtml(const AFileName: string); overload;
    procedure LoadFromHtml(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure LoadFromHtml(const AFileName: string); overload;
    { 段階 F12：Markdown の表・Wiki（MediaWiki）の表。書き出すのは今のシートだけ（式は値）。読み込みは表ごとにシート 1 枚 }
    procedure SaveToMarkdown(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure SaveToMarkdown(const AFileName: string); overload;
    procedure LoadFromMarkdown(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure LoadFromMarkdown(const AFileName: string); overload;
    procedure SaveToWiki(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure SaveToWiki(const AFileName: string); overload;
    procedure LoadFromWiki(const AFileName: string; out AReport: TCsXlsxReport); overload;
    procedure LoadFromWiki(const AFileName: string); overload;
    procedure LoadTextTable(const AFileName: string; AFormat: TCsTextTable; out AReport: TCsXlsxReport);
    { 全部入りの部品（UseBuiltIn が False のときは nil） }
    property Toolbar: TCsheetToolbar read FToolbar;
    property FormulaBar: TCsFormulaBar read FFormulaBar;
    property SheetTabs: TCsSheetTabs read FSheetTabs;
    property StatusBar: TCsStatusBar read FStatusBar;
    property TabBar: TCTabBar read GetTabBar;
    property FindDialog: TCsFindDialog read FFind;
  published
    property UseBuiltIn: Boolean read FUseBuiltIn write SetUseBuiltIn default True;
    property ZoomPercent: Integer read FZoom write SetZoom default 100;
    property ShowToolbar: Boolean read FShowToolbar write SetShowToolbar default True;
    property ShowFormulaBar: Boolean read FShowFormulaBar write SetShowFormulaBar default True;
    property ShowTabs: Boolean read FShowTabs write SetShowTabs default True;
    property ShowStatusBar: Boolean read FShowStatusBar write SetShowStatusBar default True;
    property OnActiveSheetChange: TNotifyEvent read FOnActiveSheetChange write FOnActiveSheetChange;
    property OnSheetAdded: TCsSheetEvent read FOnSheetAdded write FOnSheetAdded;
    { ファイルの読み込み・書き込みの進み具合（LoadFromFile・SaveToFile の間）。状態バー（TCsStatusBar）は、これで進み具合を出す }
    property OnProgress: TCsProgressEvent read FOnProgress write FOnProgress;
    property OnSheetDeleted: TCsSheetEvent read FOnSheetDeleted write FOnSheetDeleted;
    property OnSheetRenamed: TCsSheetEvent read FOnSheetRenamed write FOnSheetRenamed;
    property OnConfirmDelete: TCsConfirmDeleteEvent read FOnConfirmDelete write FOnConfirmDelete;
    { どのシートの変化も、ここで受け取れる（シート自身の OnXxx は、アプリが自由に使える） }
    property OnSelectionChange: TCsSheetNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    property OnCellsChanged: TCsSheetNotifyEvent read FOnCellsChanged write FOnCellsChanged;
    { どのシートでも、値・書式が変わったとき、変わったセルを囲む範囲を渡す（1 回の操作に 1 回。コードからの書き込みでも起きる） }
    property OnRangeChanged: TCsSheetRangeEvent read FOnRangeChanged write FOnRangeChanged;
    property OnEditBegin: TCsSheetNotifyEvent read FOnEditBegin write FOnEditBegin;
    property OnEditEnd: TCsSheetNotifyEvent read FOnEditEnd write FOnEditEnd;
    property Align;
    property Anchors;
    property BorderSpacing;
    property Constraints;
    property Enabled;
    property Font;
    property ParentFont;
    property TabOrder;
    property TabStop;
    property Visible;
  end;

type
  { ---------- 色の一覧・ボタンの束ね・ミニツールバー・ボタン列（設計書 7.2〜7.4） ---------- }

  { ボタン列・メニューのアイコン（設計書 7.4.1）。絵は、コードで描く（uCsheet_icons.inc）。ciNone は、絵なし }
  TCsIcon = (ciNone, ciUndo, ciRedo, ciPaste, ciPasteValues, ciPasteFormats, ciCut, ciCopy, ciFormatPainter,
    ciFontGrow, ciFontShrink, ciBold, ciItalic, ciUnderline, ciStrike,
    ciBorderAll, ciBorderNone, ciBorderOutline, ciBorderTop, ciBorderBottom, ciBorderLeft, ciBorderRight,
    ciBorderThickBox, ciBorderDoubleBottom, ciBorderThickBottom, ciBorderTopBottom, ciBorderTopThickBottom,
    ciBorderTopDoubleBottom, ciBorderMore,
    ciFillColor, ciFontColor, ciMoreColors,
    ciAlignTop, ciAlignMiddle, ciAlignBottom, ciAlignLeft, ciAlignCenter, ciAlignRight, ciWrap,
    ciCurrency, ciPercent, ciComma, ciDecimalInc, ciDecimalDec,
    ciInsert, ciInsertCells, ciInsertRows, ciInsertCols, ciDelete, ciDeleteCells, ciDeleteRows, ciDeleteCols,
    ciFormat, ciRowHeight, ciAutoFitRow, ciColWidth, ciAutoFitCol, ciHideRows, ciShowRows, ciHideCols, ciShowCols, ciFormatDialog,
    ciFreeze, ciFreezeHere, ciFreezeTopRow, ciFreezeFirstCol, ciUnfreeze,
    ciClear, ciClearFormats, ciClearContents, ciFill, ciFillDown, ciFillRight, ciSort, ciSortAsc, ciSortDesc, ciFind,
    ciFillUp, ciFillLeft, ciMergeCenter, ciMergeAcross, ciMerge, ciUnmerge, ciIndentInc, ciIndentDec,
    ciAutoSum, ciAverage, ciCount, ciMax, ciMin,
    ciInsertFunction, ciInsertSheet, ciDeleteSheet, ciRenameSheet, ciMoveSheetLeft, ciMoveSheetRight,
    ciTableStyle, ciCurrencyUSD, ciCurrencyEUR, ciCurrencyGBP,
    ciLock, ciProtectSheet, ciProtectBook,                  // 段階 F9：セルのロック・シートの保護・ブックの保護
    ciShape, ciChart, ciPrintPreview);                      // 登録した命令（図形・グラフ・印刷プレビュー）のボタン

  { シートの操作（ブックの命令。ボタン列のメニューから。設計書 7.4.5） }
  TCsBookCmd = (bkInsertSheet, bkDeleteSheet, bkRenameSheet, bkMoveSheetLeft, bkMoveSheetRight, bkHideSheet, bkUnhideSheet, bkProtectBook);

  { ボタン列のボタン：アイコン・▼（Drop）・色の帯（Bar。塗りつぶし・文字の色）を、自分で描く。枠と押し込みは TSpeedButton のまま }
  TCsToolButton = class(TSpeedButton)
  private
    FIcon: TCsIcon;
    FDrop: Boolean;
    FBar: TColor;
    procedure SetIcon(AValue: TCsIcon);
    procedure SetDrop(AValue: Boolean);
    procedure SetBar(AValue: TColor);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Icon: TCsIcon read FIcon write SetIcon;
    property Drop: Boolean read FDrop write SetDrop;
    property Bar: TColor read FBar write SetBar;     // clNone：帯なし
  end;

  { ボタン・一覧を、TCsheet の命令につなぐ。ミニツールバーとボタン列で、同じ仕組みを使う }
  TCsBinder = class(TComponent)
  private
    FSheet: TCsheet;
    FBtns: array of record
      Btn: TSpeedButton;
      Cmd: TCsCommand;
      Toggle: Boolean;
    end;
    FCbFont, FCbSize, FCbFmt: TComboBox;
    FFillColor, FFontColor: TColor;
    FBorderItem: Integer;             // 罫線のボタンで行う、メニューの項目（CsBorderItems の番号）
    FBorderMenu, FLastMenu: TPopupMenu;
    FFillBtn, FFontBtn, FBorderBtn: TCsToolButton;
    FUpdating: Boolean;
    FNeedFocus: TControl;
    procedure SetSheet(AValue: TCsheet);
    procedure CmdClick(Sender: TObject);
    procedure DropClick(Sender: TObject);
    procedure MenuCmdClick(Sender: TObject);
    procedure FillClick(Sender: TObject);
    procedure FillDrop(Sender: TObject);
    procedure FontColorClick(Sender: TObject);
    procedure FontColorDrop(Sender: TObject);
    procedure BorderClick(Sender: TObject);
    procedure BorderMenuClick(Sender: TObject);
    procedure BorderDrop(Sender: TObject);
    procedure HeadMeasure(Sender: TObject; ACanvas: TCanvas; var AWidth, AHeight: Integer);
    procedure HeadDraw(Sender: TObject; ACanvas: TCanvas; ARect: TRect; AState: TOwnerDrawState);
    procedure FontSelect(Sender: TObject);
    procedure SizeSelect(Sender: TObject);
    procedure FmtSelect(Sender: TObject);
    procedure ObjMenuDrop(Sender: TObject);
    procedure ObjMenuClick(Sender: TObject);
    procedure ComboKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure BackToSheet;
    function Btn(AParent: TWinControl; X, Y, W: Integer; AIcon: TCsIcon; const AHint: string): TCsToolButton;
    function NewMenu(AOwner: TComponent): TPopupMenu;
    procedure ApplyColor(AFill: Boolean; AColor: TColor);
    { 最後に作ったメニューの AIndex の位置に、見出し（灰色の帯・太字。押せない）を入れる。ACaption が '-' なら区切り線 }
    procedure MenuHead(AIndex: Integer; const ACaption: string);
    { 最後に作ったメニューの AIndex の位置に、シートの操作の項目を入れる（Tag は 1000 + 番号） }
    procedure MenuBook(AIndex: Integer; ACmd: TCsBookCmd; const ACaption: string; AIcon: TCsIcon);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    { 命令のボタン（アイコン）。返すのは、次のボタンの左端 }
    function AddCmd(AParent: TWinControl; X, Y: Integer; ACmd: TCsCommand; AIcon: TCsIcon; const AHint: string; AToggle: Boolean = False): Integer;
    { ▼付きのボタン：メニュー（命令の並び。項目にもアイコン）。AMainCmd >= 0 なら、アイコンの部分は、その命令をそのまま行い、▼は別のボタン }
    function AddMenu(AParent: TWinControl; X, Y: Integer; AIcon: TCsIcon; const AHint: string; const ACmds: array of TCsCommand;
      const ANames: array of string; const AIcons: array of TCsIcon; AMainCmd: Integer = -1; AMainToggle: Boolean = False): Integer;
    function AddFontCombos(AParent: TWinControl; X, Y: Integer): Integer;
    function AddFmtCombo(AParent: TWinControl; X, Y: Integer): Integer;
    { 登録した命令のうち「AHead：…」の物を、▼のメニューにまとめた 1 つのボタン（図形・グラフ）。登録がなければ何も足さない。返すのは、次のボタンの左端 }
    function AddObjMenu(AParent: TWinControl; X, Y: Integer; const AHead: string; AIcon: TCsIcon): Integer;
    function AddColors(AParent: TWinControl; X, Y: Integer): Integer;
    function AddBorder(AParent: TWinControl; X, Y: Integer): Integer;
    procedure UpdateState;
    function ButtonOf(ACmd: TCsCommand): TSpeedButton;
    { 罫線のメニューの項目（CsBorderItems の番号）を、選んでいる範囲に行う。罫線のボタンも、その項目にする }
    procedure ApplyBorderItem(AItem: Integer);
    { シートの操作（いまのシートの、ブックの中で） }
    function BookCmdEnabled(ACmd: TCsBookCmd): Boolean;
    procedure ExecBookCmd(ACmd: TCsBookCmd);
    property BorderItem: Integer read FBorderItem;
    property BorderMenu: TPopupMenu read FBorderMenu;
    property BorderButton: TCsToolButton read FBorderBtn;
    property Sheet: TCsheet read FSheet write SetSheet;
    property FontCombo: TComboBox read FCbFont;
    property SizeCombo: TComboBox read FCbSize;
    property FormatCombo: TComboBox read FCbFmt;
  end;

  { ミニツールバー（設計書 7.2）：右クリックのメニューの上に出る、フォーカスを奪わない小さな画面 }
  TCsMiniBar = class(TPanel)
  private
    FBinder: TCsBinder;
  public
    constructor CreateFor(ASheet: TCsheet);
    { 選んでいるセル（シートの座標）の、少し上に出す。セルに重ならない。別ウィンドウにしないので、フォーカスもメニューも乱さない }
    procedure ShowAbove(const ACellRect: TRect);
    property Binder: TCsBinder read FBinder;
  end;

  { ボタン列（設計書 7.4）：幅が足りないときは、組の単位で折り返す }
  TCsheetToolbar = class(TCsPartBase)
  private
    FBinder: TCsBinder;
    FGroups: array of TPanel;
    FTimer: TTimer;
    FLaying: Boolean;
    function GetGroupCount: Integer;
    procedure Tick(Sender: TObject);
    procedure Relayout;
    function NewGroup: TPanel;
    procedure SheetCmdClick(Sender: TObject);       // S1：登録した命令のボタン
    procedure SheetCmdDrop(Sender: TObject);        // 「図形：…」のように「：」でまとめた命令の、▼のメニューを開く
    procedure AddSheetCmdGroups;
  protected
    procedure Resize; override;
    procedure SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean); override;
    procedure BoundChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    { アプリのボタン：組を足し、その組にボタンを足す。組の単位で折り返す。ボタンの使える・使えないは、アプリが決める }
    function AddGroup: Integer;
    function AddButton(AGroup: Integer; const ACaption, AHint: string; AOnClick: TNotifyEvent; AWidth: Integer = 0): TSpeedButton; overload;
    { アイコンのボタン（標準のボタンと同じ大きさ） }
    function AddButton(AGroup: Integer; AIcon: TCsIcon; const AHint: string; AOnClick: TNotifyEvent): TSpeedButton; overload;
    procedure UpdateState;
    function ButtonOf(ACmd: TCsCommand): TSpeedButton;
    property Binder: TCsBinder read FBinder;
    property GroupCount: Integer read GetGroupCount;
  published
    property Align;
    property Anchors;
    property Visible;
  end;

  { 関数の挿入の画面のデータ（設計書 7.4.5。uCsheet_funchelp.inc） }
  TCsFuncHelp = record
    Name, Args, Desc, Ex: string;     // 名前・引数（[ ] は省ける）・説明・例（試験で確かめた式と結果）
    Cat: Integer;                     // 分類の番号（CsFuncCategoryName）
  end;

  { 関数の挿入の画面（設計書 7.4.5）：関数の検索・関数の分類・関数名・書式と説明 }
  TCsFunctionDialog = class(TForm)
  private
    FEdSearch: TEdit;
    FBtnSearch: TButton;
    FCbCat: TComboBox;
    FList: TListBox;
    FLblSyntax, FLblDesc, FLblEx: TLabel;
    FButtons: TButtonPanel;
    procedure SearchClick(Sender: TObject);
    procedure SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure CatChange(Sender: TObject);
    procedure ListClick(Sender: TObject);
    procedure ListDblClick(Sender: TObject);
    procedure ShowInfo;
  public
    constructor CreateFor(ASheet: TCsheet);
    { 探す（空なら、いまの分類の一覧に戻す）。見つかったものを、名前の一覧に出す }
    procedure Search(const AText: string);
    { 分類：0 最近使用した関数・1 すべて表示・2 から CsFuncCategoryName(番号 - 2) }
    procedure SetCategory(AIndex: Integer);
    procedure SelectName(const AName: string);
    function SelectedName: string;
    property List: TListBox read FList;
    property CategoryCombo: TComboBox read FCbCat;
    property SearchEdit: TEdit read FEdSearch;
    property SyntaxLabel: TLabel read FLblSyntax;
    property DescLabel: TLabel read FLblDesc;
    property ExampleLabel: TLabel read FLblEx;
  end;

  { テーブルのスタイルの画面（設計書 7.4.6）：範囲・選択肢（見出し行・縞模様・最初の列・集計行）・見本の一覧 }
  TCsTableStyleDialog = class(TForm)
  private
    FSheet: TCsheet;
    FStyle: Integer;
    FEdRange: TEdit;
    FChkHead, FChkBand, FChkFirst, FChkTotal: TCheckBox;
    FBox: TPaintBox;
    FLblName: TLabel;
    FButtons: TButtonPanel;
    function GetOptions: TCsTableOptions;
    procedure OptChange(Sender: TObject);
    procedure BoxPaint(Sender: TObject);
    procedure BoxMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure BoxDblClick(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  public
    constructor CreateFor(ASheet: TCsheet; const ARange: TCsRange; AStyle: Integer; AOptions: TCsTableOptions);
    procedure SelectStyle(AIndex: Integer);
    { 範囲の文字を読む（読めなければ False） }
    function RangeValue(out ARange: TCsRange): Boolean;
    { 見本の一覧の中の位置（見本の中心）と、位置からスタイルの番号（なければ -1） }
    function CellPoint(AIndex: Integer): TPoint;
    function StyleAt(const APt: TPoint): Integer;
    property StyleIndex: Integer read FStyle;
    property Options: TCsTableOptions read GetOptions;
    property RangeEdit: TEdit read FEdRange;
    property HeaderCheck: TCheckBox read FChkHead;
    property BandedCheck: TCheckBox read FChkBand;
    property FirstColCheck: TCheckBox read FChkFirst;
    property TotalCheck: TCheckBox read FChkTotal;
    property NameLabel: TLabel read FLblName;
  end;

{ 関数の説明（設計書 7.4.5） }
function CsFuncHelpCount: Integer;
function CsFuncHelp(AIndex: Integer): TCsFuncHelp;
function CsFuncHelpIndex(const AName: string): Integer;       // ない名前は -1
function CsFuncSyntax(AIndex: Integer): string;                // 例：SUM(数値1, [数値2], ...)
function CsFuncCategoryCount: Integer;
function CsFuncCategoryName(AIndex: Integer): string;
{ 関数を探す。ACat：-2 最近使用した関数・-1 すべて・0 から分類。AQuery は、空白で区切った語（全部を、名前・引数・説明のどこかに含むもの）。
  並びは、名前が同じ・名前の先頭が同じ・名前に含む・説明だけに含む、の順（同じ順のなかは、名前の順） }
procedure CsFindFunctions(const AQuery: string; ACat: Integer; AList: TStrings);
{ 最近使用した関数の先頭へ（10 個まで） }
procedure CsUseFunction(const AName: string);

{ アイコンを描く（設計書 7.4.1）。ASize は、絵の一辺（px）。AGray は、使えないときの灰色 }
procedure CsPaintIcon(ACanvas: TCanvas; AIcon: TCsIcon; AX, AY, ASize: Integer; AGray: Boolean = False);
{ アイコンの一覧（メニュー用。大きさごとに 1 つ持つ。番号は Ord(TCsIcon)） }
function CsIconImages(ASize: Integer): TImageList;
{ 96 dpi の大きさを、画面に合わせる }
function CsScaleUI(AValue: Integer): Integer;
{ 色の一覧の「テーマの色」（設計書 7.3）。ACol 0〜9、ARow 0 は元の色・1〜5 は濃淡 }
function CsThemeColor(ACol, ARow: Integer): TColor;
{ 色の一覧の絵（見た目の確認用）。AFill は、塗りつぶしの色の一覧（False は、文字の色） }
function CsColorPopupImage(AFill: Boolean): TBitmap;
{ 罫線のメニューの項目の数（「その他の罫線...」を含む） }
function CsBorderItemCount: Integer;
{ テーブルのスタイル（設計書 7.4.6）。番号 0〜19：淡い 1〜7・中間 1〜7・濃い 1〜6 }
function CsTableStyleCount: Integer;
function CsTableStyleName(AIndex: Integer): string;
function CsTableStyleTier(AIndex: Integer): Integer;          // 0 淡い・1 中間・2 濃い
function CsTableStyleDefault: Integer;                        // 中間 2（青）
{ スタイルの見本を描く（画面の一覧・見た目の確認用） }
procedure CsPaintTableStyle(ACanvas: TCanvas; const ARect: TRect; AIndex: Integer; AOptions: TCsTableOptions);

type
  { ---------- セルの書式設定の画面（設計書 7.1）---------- }
  TCsBorderOp = record
    Preset: TCsBorderPreset;
    Style: TCsLineStyle;
    Color: TColor;
  end;

  TCsFormatDialog = class(TForm)
  private
    FSheet: TCsheet;
    FRange: TCsRange;
    FBase: TCsStyle;                 // アクティブなセルの書式（範囲の中で、ばらばらでないものはこの値）
    FMixed: TCsStyleFields;          // 範囲の中で、ばらばらな項目
    FTouched: TCsStyleFields;        // 触った項目
    FP: TCsStyle;                    // 触った項目の値
    FOps: array of TCsBorderOp;      // 罫線の操作（押した順）
    FCurSym: string;
    FDec, FNeg: Integer;
    FThou, FRed: Boolean;
    FLoading: Boolean;
    FPages: TPageControl;
    FCatList, FFmtList: TListBox;
    FSpDec: TSpinEdit;
    FSpSize: TFloatSpinEdit;
    FChkThou, FChkRed, FChkWrap, FChkBold, FChkItalic, FChkUnder, FChkStrike: TCheckBox;
    FCbNeg, FCbSym, FCbHA, FCbVA, FCbFont, FCbLine: TComboBox;
    FEdCustom: TEdit;
    FLblSample, FLblPreview, FLblHint, FLblDec, FLblNeg, FLblSym: TLabel;
    FBoxFont, FBoxFill, FBoxLine: TColorBox;
    FPaint: TPaintBox;
    FButtons: TButtonPanel;
    function Sc(AValue: Integer): Integer;
    function ReadStyle(const AId: Integer): TCsStyle;
    procedure ComputeMixed;
    procedure BuildUi;
    procedure LoadControls;
    procedure UpdateSample;
    procedure UpdatePaint;
    procedure ShowNumberPanel;
    function BuildFormat(ACat: TCsNumCategory; const AFmt: string): string;
    function CurStyle: TCsStyle;
    function GetBoldState: TCheckBoxState;
    function GetSample: string;
    procedure CtlChange(Sender: TObject);
    procedure PresetClick(Sender: TObject);
    procedure PaintBorder(Sender: TObject);
    function PageFmtList: string;
  public
    constructor CreateFor(ASheet: TCsheet; const ARange: TCsRange);
    { 触った項目だけの変更 }
    function Patch: TCsStylePatch;
    { 範囲に適用する }
    function ApplyTo(ASheet: TCsheet): Boolean;
    { 画面の操作（試験からも使う） }
    procedure UserFontColor(AColor: TColor);
    procedure UserFill(AColor: TColor);
    procedure UserHAlign(AValue: TCsHAlign);
    procedure UserVAlign(AValue: TCsVAlign);
    procedure UserWrap(AValue: Boolean);
    procedure UserFont(const AName: string; ASize: Double; ABold, AItalic, AUnder, AStrike: Boolean);
    function FontSizeValue: Double;
    procedure UserBorder(APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TColor);
    procedure UserNumber(ACat: TCsNumCategory; ADecimals: Integer; AThousands: Boolean; ANegStyle: Integer;
      ARed: Boolean; const AFormat: string = '');
    property Mixed: TCsStyleFields read FMixed;
    property BoldState: TCheckBoxState read GetBoldState;
    property Sample: string read GetSample;
  end;

{ セルの書式設定の画面（設計書 7.1）。OK で、変えた項目だけを、範囲に適用する }
{ セルの書式設定の画面。APage は、最初に出すページ（0 表示形式・1 配置・2 フォント・3 罫線・4 塗りつぶし） }
function CsShowFormatDialog(ASheet: TCsheet; const ARange: TCsRange; APage: Integer = 0): Boolean;
function CsRange(ACol1, ARow1, ACol2, ARow2: Integer): TCsRange;
function CsPatch(AFields: TCsStyleFields): TCsStylePatch;
function CsCondRule(AKind: TCsCondKind; const ARange: TCsRange): TCsCondRule;
function CsCondRuleText(const R: TCsCondRule): string;
procedure CsSetIcons(var R: TCsCondRule; ASet: TCsIconSet);
function CsIconSetName(ASet: TCsIconSet): string;      // xlsx の名前（例：3Arrows）
{ 並べ替えの決め（段階 F9） }
function CsSortSpec(AIndex: Integer; AAscending: Boolean = True): TCsSortSpec;
function CsPasswordHash(const APassword: string): string;                 // 段階 F9：保護のパスワードのハッシュ
function CsPasswordOk(const AHash, APassword: string): Boolean;
function CsProtectedMsg: string;                                         // 保護したセルを変えようとしたときの知らせ
function CsMakeImage(const AData: RawByteString; ACol, ARow: Integer): TCsImage;   // 段階 F9：画像（形式が分からなければ ECsFormat）
function CsLoadImageFile(const AFileName: string; ACol, ARow: Integer): TCsImage;
function CsRichRun(AStart, ALen: Integer): TCsRichRun;                   // 段階 F9：リッチテキストの並び
function CsRichFontRun(AStart, ALen: Integer; ABold, AItalic: Boolean; AColor: TCsColor; ASize: Double = 0;
  const AFontName: string = ''): TCsRichRun;
function CsSortOptions(const AKeys: array of TCsSortSpec; AHasHeader: Boolean = False; AMatchCase: Boolean = False;
  AByCols: Boolean = False): TCsSortOptions;
function CsRangeText(const R: TCsRange): string;
function CsDefaultStyle: TCsStyle;
{ 打った文字から、値を決める（設計書 4章）。ACat・AFmt は、書式が標準のときに付ける自動の書式（なければ ncGeneral） }
procedure CsParseInput(const AText: string; AToday: TDateTime; AIsText: Boolean; out ACell: TCsCell;
  out ACat: TCsNumCategory; out AFmt: string);
{ 数の表示の文字（設計書 5.1）。AFmt が空なら、標準の表示 }
function CsFormatNumber(ANum: Double; const AFmt: string): string;
function CsCellText(const ACell: TCsCell; const AStyle: TCsStyle): string;
function CsCellTextC(const ACell: TCsCell; const AStyle: TCsStyle; out AColor: TColor): string;
function CsFormatValue(ANum: Double; const AFmt: string; out AColor: TColor): string;
function CsFormatText(const AText, AFmt: string; out AColor: TColor): string;
{ Excel のシリアル値（1900 年方式）と TDateTime（設計書 18.2） }
function CsDateTimeToSerial(ADate: TDateTime): Double;
function CsSerialToDateTime(ASerial: Double): TDateTime;
{ xlsx の列幅（文字数）・行高（ポイント）と、画面の px（拡大前。96dpi）の変換（設計書 18.5）。ADigitW は数字 1 文字の幅（既定 7） }
function CsColWidthToPx(AChars: Double; ADigitW: Integer = 7): Integer;
function CsPxToColWidth(APx: Integer; ADigitW: Integer = 7): Double;
function CsRowHeightToPx(APoints: Double): Integer;
function CsPxToRowHeight(APx: Integer): Double;

{ S1（設計書 TCsheet_Extension_Design.md 3.5）：外のパッケージ（図形・グラフ・印刷）が、画面に差し込む口 }
type
  { 種類ごとの画面。AIndex は ASheet.Obj の番号 }
  TCsObjUIProc = procedure(ASheet: TCsheet; AIndex: Integer);
  { 図の上での編集者を作る（その物で編集できなければ nil） }
  TCsObjEditorFactory = function(ASheet: TCsheet; AIndex: Integer): TCsObjEditor;
  { シートの命令（挿入の「図形」「グラフ」、ファイルの「印刷プレビュー」など） }
  TCsSheetCommandProc = procedure(ASheet: TCsheet);
  TCsSheetCommandEnabled = function(ASheet: TCsheet): Boolean;
  TCsSheetCommand = record
    Group, Caption, Hint: string;
    Proc: TCsSheetCommandProc;
    Enabled: TCsSheetCommandEnabled;       // nil なら、いつも使える
  end;

{ 種類 AKind の物の、編集（右クリックの「編集」・Enter）と、ダブルクリック（nil なら編集）を登録する。同じ種類は置き換える }
procedure CsRegisterObjUI(const AKind: string; AEdit: TCsObjUIProc; ADblClick: TCsObjUIProc = nil);
{ 種類 AKind の物の、図の上での編集（ダブルクリック・Enter）を登録する。同じ種類は置き換える }
procedure CsRegisterObjEditor(const AKind: string; AFactory: TCsObjEditorFactory);
{ 命令を登録する。右クリックのメニューに、組（AGroup。'' なら組なし）の子のメニューとして足す。
  ボタン列（TCsheetToolbar）は、作るときに組ごとのボタンを足す（ボタン列を作る前に登録する）。番号を返す }
function CsRegisterSheetCommand(const AGroup, ACaption, AHint: string; AProc: TCsSheetCommandProc;
  AEnabled: TCsSheetCommandEnabled = nil): Integer;
function CsSheetCommandCount: Integer;
function CsSheetCommand(AIndex: Integer): TCsSheetCommand;
procedure CsRunSheetCommand(AIndex: Integer; ASheet: TCsheet);

implementation

uses
  uregexpr, LConvEncoding, zipper, laz2_dom, laz2_xmlread, uCsPaintLcl, uCsLang;

resourcestring
  rsFindAndReplace = '検索と置換';
  rsSelectLockedCells = 'ロックされたセル範囲の選択';
  rsSelectUnlockedCells = 'ロックされていないセル範囲の選択';
  rsFormatCells4 = 'セルの書式設定';
  rsFormatColumns = '列の書式設定';
  rsFormatRows = '行の書式設定';
  rsInsertColumns = '列の挿入';
  rsInsertRows = '行の挿入';
  rsInsertHyperlinks = 'ハイパーリンクの挿入';
  rsDeleteColumns = '列の削除';
  rsDeleteRows = '行の削除';
  rsSort3 = '並べ替え';
  rsUseAutoFilter = 'オートフィルターの使用';
  rsSortBy = '最優先されるキー(&1)';
  rsThenBy = '次に優先されるキー(&2)';
  rsThenBy2 = '3 番目のキー(&3)';
  rsCellValueGreaterThan = 'セルの値が次の値より大きい';
  rsCellValueLessThan = 'セルの値が次の値より小さい';
  rsCellValueBetween = 'セルの値が次の値の間';
  rsCellValueEqualTo = 'セルの値が次の値に等しい';
  rsTextThatContains = '次の文字を含む';
  rsDuplicateValues = '重複する値';
  rsUniqueValues = '一意の値';
  rsTopNItems = '上位 N 項目';
  rsBottomNItems = '下位 N 項目';
  rsAboveAverage = '平均より上';
  rsBelowAverage = '平均より下';
  rsBlankCells = '空白のセル';
  rsErrorCells = 'エラーのセル';
  rsUseAFormulaEGA1 = '数式を使って決める（例：=$A1>10）';
  rsColorScaleGreenYellowRed = 'カラースケール（緑・黄・赤）';
  rsColorScaleWhiteGreen = 'カラースケール（白・緑）';
  rsDataBarBlue = 'データバー（青）';
  rsDataBarGreen = 'データバー（緑）';
  rsDataBarRed = 'データバー（赤）';
  rsIconSetArrows = 'アイコンセット（3 つの矢印）';
  rsIconSetTrafficLights = 'アイコンセット（3 つの信号）';
  rsIconSetSymbols = 'アイコンセット（3 つの記号）';
  rsIconSetRatings = 'アイコンセット（5 段の評価）';
  rsLightRedFillWithDarkRed = '濃い赤の文字、明るい赤の背景';
  rsYellowFillWithDarkYellowText = '濃い黄色の文字、黄色の背景';
  rsGreenFillWithDarkGreenText = '濃い緑の文字、緑の背景';
  rsLightRedFill = '明るい赤の背景';
  rsRedText = '赤の文字';
  rsBold2 = '太字';
  rsGeneral2 = '標準';
  rsNumber3 = '数値';
  rsCurrency2 = '通貨';
  rsAccounting = '会計';
  rsDate3 = '日付';
  rsTime2 = '時刻';
  rsPercentage2 = 'パーセンテージ';
  rsText2 = '文字列';
  rsCustom = 'ユーザー定義';
  rsLight2 = '淡い';
  rsMedium3 = '中間';
  rsDark2 = '濃い';
  rsBottomBorder = '下罫線';
  rsTopBorder = '上罫線';
  rsLeftBorder = '左罫線';
  rsRightBorder = '右罫線';
  rsNoBorder = '枠なし';
  rsAllBorders = '格子';
  rsOutsideBorders = '外枠';
  rsThickOutsideBorders = '太い外枠';
  rsBottomDoubleBorder = '下二重罫線';
  rsThickBottomBorder = '下太罫線';
  rsTopAndBottomBorder = '上罫線＋下罫線';
  rsTopAndThickBottomBorder = '上罫線＋下太罫線';
  rsTopAndDoubleBottomBorder = '上罫線＋下二重罫線';
  rsMoreBorders = 'その他の罫線...';
  rsTheCellYouAreTryingTo = '変更しようとしているセルは、保護されているシートにあります。変更するには、シートの保護を解除してください。';
  rsFormulasUnsupportedReferencesOr = '式（未対応の参照・形）';
  rsFormulasUnsupportedFunctions = '式（未対応の関数）';
  rsCellColumnDRowDIs = 'セル（列 %d・行 %d）は、シートの外です';
  rsMergeIndexIsOutOfRange = '結合の番号が範囲外です';
  rsNoSortKey = '並べ替えのキーがありません';
  rsTheKeyRowIsOutsideThe = 'キーの行が範囲の外です';
  rsTheKeyColumnIsOutsideThe = 'キーの列が範囲の外です';
  rsARangeContainingMergedCellsCannot = '結合セルを含む範囲は、並べ替えられません';
  rsInsert = '挿入';
  rsDelete = '削除';
  rsShiftCellsRight = '右方向にシフト';
  rsShiftCellsDown = '下方向にシフト';
  rsEntireRow = '行全体';
  rsEntireColumn = '列全体';
  rsCancel = 'キャンセル';
  rsUnhide = '再表示';
  rsTheConfirmationPasswordDoesNot = '確認のパスワードが一致しません。';
  rsProtectSheet = 'シートの保護';
  rsPasswordToUnprotectSheetOptional = 'シートの保護を解除するためのパスワード（省略可）：';
  rsReenterPassword = 'パスワードの確認：';
  rsAllowAllUsersOfThisWorksheet = 'このシートのすべてのユーザーに許可する操作：';
  rsPassword = 'パスワード：';
  rsNone = '（なし）';
  rsRow = '行 ';
  rsColumn = '列 ';
  rsMyDataHasHeadersFirstColumn = '先頭の列を見出しとして使う(&H)';
  rsMyDataHasHeaders = '先頭の行を見出しとして使う(&H)';
  rsSort = '並べ替え';
  rsSortLeftToRight = '列を並べ替える（左から右）(&L)';
  rsAscending = '昇順';
  rsDescending = '降順';
  rsCaseSensitive = '大文字と小文字を区別する(&C)';
  rsInsertHyperlink = 'ハイパーリンクの挿入';
  rsEditHyperlink = 'ハイパーリンクの編集';
  rsAddressURLOrFileInsideThe = 'リンク先（URL・ファイル。ブックの中は #Sheet2!A1）(&E)：';
  rsTextToDisplay = '表示する文字(&T)：';
  rsSeries = '連続データ';
  rsSeriesIn = '範囲';
  rsRows = '行(&R)';
  rsColumns = '列(&C)';
  rsType = '種類';
  rsLinear = '加算(&L)';
  rsGrowth = '乗算(&G)';
  rsDatE = '日付(&F)';
  rsAutoFill = 'オートフィル(&A)';
  rsDateUnit = '増加単位';
  rsDay = '日(&D)';
  rsWeekday = '週日(&W)';
  rsMonth = '月(&M)';
  rsYear = '年(&Y)';
  rsTrend = '傾向の予測(&T)';
  rsStepValue = '増分値(&S)：';
  rsStOpValue = '停止値(&O)：';
  rsEnterANumberForTheStep = '増分値には、数を入れてください。';
  rsEnterANumberOrADate = '停止値には、数か日付を入れてください。';
  rsConditionalFormatting = '条件付き書式';
  rsRuleKind = '規則の種類(&K)：';
  rsValueTwoForBetweenACount = '値（間のときは 2 つ。上位・下位は数。数式は = から）(&V)：';
  rsFormat = '書式(&F)：';
  rsInsertComment = 'コメントの挿入';
  rsEditComment = 'コメントの編集';
  rsMergingCellsKeepsOnlyTheUpper = 'セルを結合すると、左上のセルの値だけが残り、ほかのセルの値は消えます。続けますか？';
  rsCannotInsertCellsWithContentWould = '内容が押し出されるため、挿入できません。';
  rsCannotDeleteAMergedCellWould = '結合セルを分けるため、削除できません。';
  rsRowHeight = '行の高さ';
  rsColumnWidth = '列の幅';
  rsUnprotectSheet = 'シート保護の解除';
  rsThePasswordYouSuppliedIsNot = 'パスワードが正しくありません。';
  rsCuT = '切り取り(&T)';
  rsCopy = 'コピー(&C)';
  rsPaste = '貼り付け(&P)';
  rsPasteSpecial = '形式を選択して貼り付け(&S)';
  rsAll = 'すべて';
  rsValues = '値のみ';
  rsFormats = '書式のみ';
  rsInsert2 = '挿入(&I)...';
  rsDelete2 = '削除(&D)...';
  rsClearCoNtents = '数式と値のクリア(&N)';
  rsInsertCoMment2 = 'コメントの挿入(&M)...';
  rsEditCoMment2 = 'コメントの編集(&M)...';
  rsDeleteComment = 'コメントの削除';
  rsLInk = 'リンク(&I)...';
  rsEditHyperlink2 = 'ハイパーリンクの編集(&H)...';
  rsRemoveHyperlink = 'ハイパーリンクの削除(&R)';
  rsConDitionalFormatting2 = '条件付き書式(&D)...';
  rsClearConditionalFormatting = '条件付き書式のクリア';
  rsSOrt2 = '並べ替え(&O)';
  rsCustomSort = 'ユーザー設定の並べ替え(&U)...';
  rsFormatCells = 'セルの書式設定(&F)...';
  rsInsert3 = '挿入(&I)';
  rsDelete3 = '削除(&D)';
  rsGroupObjs = 'グループ化(&G)';
  rsUngroupObj = 'グループ化を解除(&U)';
  rsColumnWidth2 = '列の幅(&W)...';
  rsHide = '非表示(&H)';
  rsUnhide2 = '再表示(&U)';
  rsFreezeUpToThisColumn = 'この列までを固定';
  rsRowHeight2 = '行の高さ(&R)...';
  rsFreezeUpToThisRow = 'この行までを固定';
  rsUnfreeze = '固定の解除';
  rsNotAFormulaCell = '数式のセルではありません';
  rsInvalidResultKind = '結果の種類が正しくありません';
  rsSIsNotAValidCell = '「%s」は、番地として正しくありません';
  rsTheFormulaHasAnError = '式に誤りがあります。';
  rsThereIsACircularReferenceThe = '循環参照があります。結果は 0 になります。';
  rsASingleSheetCanBeSaved = 'シート 1 枚の保存・読み込みは、.cxls と .csv だけです（xlsx などは TCsheetBook で）：';
  rsSheetName = 'シート名「';
  rsIsNotValid = '」が正しくありません';
  rsFormatCells2 = 'セルの書式設定';
  rsNumber = '表示形式';
  rsCategory = '分類(C):';
  rsDecimalPlaces = '小数点以下の桁数(D):';
  rsUseSeparator = '桁区切り(,)を使用する(U)';
  rsNegativeNumbers = '負の数の表示形式(N):';
  rsShowNegativeNumbersInRed = '負の数を赤で表示する';
  rsSymbol = '記号(S):';
  rsAlignment = '配置';
  rsHorizontal = '横位置(H):';
  rsGeneral = '標準';
  rsLeft = '左詰め';
  rsCenter = '中央揃え';
  rsRight = '右詰め';
  rsVertical = '縦位置(V):';
  rsTop = '上詰め';
  rsBottom = '下詰め';
  rsWrapText = '折り返して全体を表示する(W)';
  rsFont = 'フォント';
  rsFont2 = 'フォント名(F):';
  rsSize = 'サイズ(S):';
  rsBold = '太字(B)';
  rsItalic = '斜体(I)';
  rsUnderline = '下線(U)';
  rsStrikethrough = '取り消し線(K)';
  rsColor = '色(C):';
  rsPreviewAaBbCc = 'プレビュー  AaBbCc あいう';
  rsBorder = '罫線';
  rsPresets = 'プリセット';
  rsNone2 = 'なし';
  rsOutline = '外枠';
  rsAll2 = '格子';
  rsTop2 = '上' + '';
  rsBottom2 = '下' + '';
  rsLeft2 = '左' + '';
  rsRight2 = '右' + '';
  rsStyle = '線のスタイル(S):';
  rsThin = '細い線';
  rsMedium = '中' + '';
  rsThick = '太い線';
  rsDashed = '破線';
  rsDotted = '点線';
  rsDouble = '二重線';
  rsFill = '塗りつぶし';
  rsBackgroundColor = '背景色(C):';
  rsSample = 'サンプル: ';
  rsTheFillColorsDifferChoosingOne = '範囲の中の背景色が、ばらばらです。選ぶと、全部が同じになります。';
  rsFindWhat = '検索する文字';
  rsReplaceWith = '置換後の文字';
  rsMatchCase = '大文字小文字を区別';
  rsWholeCell = 'セル全体';
  rsRegularExpression = '正規表現';
  rsSelectionOnly = '選択範囲だけ';
  rsFindNext = '次を検索';
  rsReplaceAll = 'すべて置換';
  rsClose = '閉じる';
  rsNotFound = '見つかりません';
  rsDReplaced = '%d 件を置換しました';
  rsInsertFunctionShiftF3 = '関数の挿入 (Shift+F3)';
  rsReady = '準備完了';
  rsLoading = '読み込み中';
  rsSaving = '書き込み中';
  rsEnter = '入力';
  rsAverageSCountDSumS = '平均: %s　データの個数: %d　合計: %s';
  rsMoveLeft = '左へ移動';
  rsMoveRight = '右へ移動';
  rsHide2 = '非表示';
  rsUnhide3 = '再表示...';
  rsInsertFunction = '関数の挿入';
  rsSearchForAFunction = '関数の検索(S):';
  rsTypeWhatYouWantToDo = 'したいことや関数の名前を入れて、[検索開始] を押す';
  rsGo = '検索開始(G)';
  rsCategory2 = '関数の分類(C):';
  rsMostRecentlyUsed = '最近使用した関数';
  rsAll3 = 'すべて表示';
  rsSelectAFunction = '関数名(N):';
  rsNoFunctionsFoundTryOtherWords = '見つかりませんでした。別の言葉で探してください。';
  rsExample = '例：';
  rsSheetIndexIsOutOfRange = 'シートの番号が範囲外です';
  rsInvalidSheetName = 'シート名が正しくありません';
  rsUnprotectWorkbook = 'ブック保護の解除';
  rsProtectWorkbookPasswordIsOptional = 'ブックの保護（パスワードは省略可）';
  rsConfirmPassword = 'パスワードの確認';
  rsDeleteThisSheetThisCannotBe = 'シートを削除します。元に戻せません。';
  rsThemeColors = 'テーマの色';
  rsStandardColors = '標準の色';
  rsRecentColors = '最近使用した色';
  rsMoreColors = 'その他の色...';
  rsNoFill = '塗りつぶしなし';
  rsAutomatic = '自動';
  rsBorders = '罫線（';
  rsMsg = '）' + '';
  rsRenameSheet = 'シート名の変更';
  rsThisNameCannotBeUsedFor = 'この名前は、シート名に使えません（空・31 文字より長い・: \ / ? * [ ] を含む・先頭か末尾が '' ）。';
  rsFillColor = '塗りつぶしの色';
  rsFontColor = '文字の色';
  rsBorders2 = '罫線';
  rsFontSize = 'フォントサイズ';
  rsNumber2 = '数値';
  rsCurrency = '通貨';
  rsDate2 = '日付';
  rsTime = '時刻';
  rsPercentage = 'パーセンテージ';
  rsText = '文字列';
  rsNumberFormat = '表示形式';
  rsIncreaseFontSize = 'フォントサイズの拡大';
  rsDecreaseFontSize = 'フォントサイズの縮小';
  rsCurrencyCtrlShift = '通貨表示形式 (Ctrl+Shift+4)';
  rsJapanese = '¥ 日本語';
  rsEnglishUnitedStates = '$ 英語 (米国)';
  rsEuro = '€ ユーロ';
  rsEnglishUnitedKingdom = '£ 英語 (英国)';
  rsMoreCurrencyFormats = 'その他の通貨表示形式...';
  rsPercentStyle = 'パーセントスタイル (Ctrl+Shift+5)';
  rsCommaStyle = '桁区切りスタイル';
  rsMergeCenter = 'セルを結合して中央揃え';
  rsBoldCtrlB = '太字 (Ctrl+B)';
  rsItalicCtrlI = '斜体 (Ctrl+I)';
  rsIncreaseDecimal = '小数点以下の表示桁数を増やす';
  rsDecreaseDecimal = '小数点以下の表示桁数を減らす';
  rsFormatPainter = '書式のコピー／貼り付け';
  rsUndoCtrlZ = '元に戻す (Ctrl+Z)';
  rsRedoCtrlY = 'やり直し (Ctrl+Y)';
  rsPasteCtrlV = '貼り付け (Ctrl+V)';
  rsPaste2 = '貼り付け';
  rsValues2 = '値' + '';
  rsFormatting = '書式設定';
  rsPasteValues = '値の貼り付け';
  rsOtherPasteOptions = 'その他の貼り付けオプション';
  rsCutCtrlX = '切り取り (Ctrl+X)';
  rsCopyCtrlC = 'コピー (Ctrl+C)';
  rsUnderlineCtrlU = '下線 (Ctrl+U)';
  rsStrikethroughCtrl = '取り消し線 (Ctrl+5)';
  rsAlignTop = '上揃え';
  rsMiddleAlign = '上下中央揃え';
  rsAlignBottom = '下揃え';
  rsAlignLeft = '左揃え';
  rsAlignRight = '右揃え';
  rsDecreaseIndent = 'インデントを減らす';
  rsIncreaseIndent = 'インデントを増やす';
  rsWrapText2 = '折り返して全体を表示する';
  rsMergeAcross = '横方向に結合';
  rsMergeCells = 'セルの結合';
  rsUnmergeCells = 'セル結合の解除';
  rsFormatAsTable = 'テーブルとして書式設定';
  rsInsertCells = 'セルの挿入...';
  rsInsertSheetRows = 'シートの行を挿入';
  rsInsertSheetColumns = 'シートの列を挿入';
  rsInsertSheet = 'シートの挿入';
  rsDeleteCells = 'セルの削除...';
  rsDeleteSheetRows = 'シートの行を削除';
  rsDeleteSheetColumns = 'シートの列を削除';
  rsDeleteSheet = 'シートの削除';
  rsFormat2 = '書式';
  rsRowHeight3 = '行の高さ...';
  rsAutoFitRowHeight = '行の高さの自動調整';
  rsColumnWidth3 = '列の幅...';
  rsAutoFitColumnWidth = '列の幅の自動調整';
  rsHideRows = '行を非表示';
  rsUnhideRows = '行の再表示';
  rsHideColumns = '列を非表示';
  rsUnhideColumns = '列の再表示';
  rsProtectSheet2 = 'シートの保護...';
  rsLockCell = 'セルのロック';
  rsFormatCells3 = 'セルの書式設定...';
  rsCellSize = 'セルのサイズ';
  rsVisibility = '表示設定';
  rsHideSheet = 'シートを非表示';
  rsUnhideSheet = 'シートの再表示...';
  rsOrganizeSheets = 'シートの整理';
  rsRenameSheet2 = 'シート名の変更...';
  rsMoveSheetLeft = 'シートを左へ移動';
  rsMoveSheetRight = 'シートを右へ移動';
  rsProtection = '保護';
  rsProtectWorkbook = 'ブックの保護...';
  rsFreezePanes = 'ウィンドウ枠の固定';
  rsFreezePanes2 = '選んだセルの左と上を固定';
  rsFreezeTopRow = '先頭の行を固定';
  rsFreezeFirstColumn = '先頭の列を固定';
  rsUnfreezePanes = '固定の解除';
  rsAutoSumSum = 'オート SUM (合計)';
  rsSum = '合計';
  rsAverage = '平均';
  rsCountNumbers = '数値の個数';
  rsMax = '最大値';
  rsMin = '最小値';
  rsMoreFunctionsShiftF3 = 'その他の関数... (Shift+F3)';
  rsClear = 'クリア';
  rsClearAll = 'すべてクリア';
  rsClearFormats = '書式のクリア';
  rsClearContents2 = '数式と値のクリア';
  rsFill2 = 'フィル';
  rsDownCtrlD = '下方向へコピー (Ctrl+D)';
  rsRightCtrlR = '右方向へコピー (Ctrl+R)';
  rsUp = '上方向へコピー';
  rsLeft3 = '左方向へコピー';
  rsSeries2 = '連続データの作成...';
  rsSortAToZ = '昇順';
  rsSortZToA = '降順';
  rsCustomSort2 = 'ユーザー設定の並べ替え...';
  rsFindSelectCtrlF = '検索と置換 (Ctrl+F)';
  rsGroupIndexIsOutOfRange = '組の番号が範囲外です';
  rsLight = '淡い';
  rsMedium2 = '中間';
  rsDark = '濃い';
  rsRange = '範囲(R):';
  rsHeaderRow = '見出し行(H)';
  rsBandedRows = '縞模様（行）(B)';
  rsFirstColumn = '最初の列(F)';
  rsTotalRow = '集計行(T)';
  rsTheRangeIsNotValidEnter = '範囲が正しくありません。A1:D10 のように入れてください。';
  rsPictureIndexDIsOutOf = '画像の番号 %d が範囲の外です';
  rsCommandIndexDIsOutOf = '命令の番号 %d が範囲の外です';
  rsObjectIndexDIsOutOf = '物の番号 %d が範囲の外です';
  rsNoObject = '物がありません';
  rsEdit = '編集(&E)...';
  rsORder = '順序(&R)';
  rsBringToFRont = '最前面へ移動(&R)';
  rsBringForward = '前面へ移動(&F)';
  rsSendToBacK = '最背面へ移動(&K)';
  rsSendBackward = '背面へ移動(&B)';

var
  CsClipFormat: TClipboardFormat;
  CsObjClipFormat: TClipboardFormat;


function CsRange(ACol1, ARow1, ACol2, ARow2: Integer): TCsRange;
begin
  Result := uCsData.CsRange(ACol1, ARow1, ACol2, ARow2);
end;

function CsDefaultStyle: TCsStyle;
begin
  Result := uCsData.CsDefaultStyle;
end;

function CsPatch(AFields: TCsStyleFields): TCsStylePatch;
begin
  Result := uCsData.CsPatch(AFields);
end;

function CsCondRule(AKind: TCsCondKind; const ARange: TCsRange): TCsCondRule;
begin
  Result := uCsData.CsCondRule(AKind, ARange);
end;

procedure CsSetIcons(var R: TCsCondRule; ASet: TCsIconSet);
begin
  uCsData.CsSetIcons(R, ASet);
end;

function CsIconSetName(ASet: TCsIconSet): string;
begin
  Result := uCsData.CsIconSetNames[ASet];
end;

function CsCondRuleText(const R: TCsCondRule): string;
begin
  Result := uCsData.CsCondRuleText(R);
end;

function CsSortSpec(AIndex: Integer; AAscending: Boolean): TCsSortSpec;
begin
  Result := uCsData.CsSortSpec(AIndex, AAscending);
end;

function CsPasswordHash(const APassword: string): string;
begin
  Result := uCsData.CsPasswordHash(APassword);
end;

function CsMakeImage(const AData: RawByteString; ACol, ARow: Integer): TCsImage;
begin
  Result := uCsData.CsMakeImage(AData, ACol, ARow);
end;

function CsLoadImageFile(const AFileName: string; ACol, ARow: Integer): TCsImage;
begin
  Result := uCsData.CsLoadImageFile(AFileName, ACol, ARow);
end;

function CsRichRun(AStart, ALen: Integer): TCsRichRun;
begin
  Result := uCsData.CsRichRun(AStart, ALen);
end;

function CsRichFontRun(AStart, ALen: Integer; ABold, AItalic: Boolean; AColor: TCsColor; ASize: Double;
  const AFontName: string): TCsRichRun;
begin
  Result := uCsData.CsRichFontRun(AStart, ALen, ABold, AItalic, AColor, ASize, AFontName);
end;

function CsPasswordOk(const AHash, APassword: string): Boolean;
begin
  Result := uCsData.CsPasswordOk(AHash, APassword);
end;

function CsProtectedMsg: string;
begin
  Result := rsTheCellYouAreTryingTo;
end;

function CsSortOptions(const AKeys: array of TCsSortSpec; AHasHeader: Boolean; AMatchCase: Boolean; AByCols: Boolean): TCsSortOptions;
begin
  Result := uCsData.CsSortOptions(AKeys, AHasHeader, AMatchCase, AByCols);
end;

function CsRangeText(const R: TCsRange): string;
begin
  Result := uCsData.CsRangeText(R);
end;

{ CsSameCell・セルの辞書（TCsCellMap）は uCsData（段階 D1） }

{ ---------- 値の種類・数の表示（uCsData へ移した。段階 D3。uses uCsheet だけで使えるように、受け渡す） ---------- }

procedure CsParseInput(const AText: string; AToday: TDateTime; AIsText: Boolean; out ACell: TCsCell;
  out ACat: TCsNumCategory; out AFmt: string);
begin
  uCsData.CsParseInput(AText, AToday, AIsText, ACell, ACat, AFmt);
end;

function CsFormatNumber(ANum: Double; const AFmt: string): string;
begin
  Result := uCsData.CsFormatNumber(ANum, AFmt);
end;

function CsCellText(const ACell: TCsCell; const AStyle: TCsStyle): string;
begin
  Result := uCsData.CsCellText(ACell, AStyle);
end;

function CsCellTextC(const ACell: TCsCell; const AStyle: TCsStyle; out AColor: TColor): string;
begin
  Result := uCsData.CsCellTextC(ACell, AStyle, AColor);
end;

function CsFormatValue(ANum: Double; const AFmt: string; out AColor: TColor): string;
begin
  Result := uCsData.CsFormatValue(ANum, AFmt, AColor);
end;

function CsFormatText(const AText, AFmt: string; out AColor: TColor): string;
begin
  Result := uCsData.CsFormatText(AText, AFmt, AColor);
end;

function CsDateTimeToSerial(ADate: TDateTime): Double;
begin
  Result := uCsData.CsDateTimeToSerial(ADate);
end;

function CsSerialToDateTime(ASerial: Double): TDateTime;
begin
  Result := uCsData.CsSerialToDateTime(ASerial);
end;

function CsColWidthToPx(AChars: Double; ADigitW: Integer): Integer;
begin
  Result := uCsData.CsColWidthToPx(AChars, ADigitW);
end;

function CsPxToColWidth(APx: Integer; ADigitW: Integer): Double;
begin
  Result := uCsData.CsPxToColWidth(APx, ADigitW);
end;

function CsRowHeightToPx(APoints: Double): Integer;
begin
  Result := uCsData.CsRowHeightToPx(APoints);
end;

function CsPxToRowHeight(APx: Integer): Double;
begin
  Result := uCsData.CsPxToRowHeight(APx);
end;

{ CsStyleKey は uCsData（段階 D3） }

var
  { テーブルのスタイルの画面で、前に選んだもの（設計書 7.4.6。アプリを閉じると忘れる） }
  CsLastTableStyle: Integer = 8;
  CsLastTableOptions: TCsTableOptions = [toHeader, toBanded];

{$I uCsheet_formula.inc}
{$I uCsheet_ops.inc}
{ 段階 F9 の残し：画像の取っ手の位置（uCsheet_draw.inc・uCsheet_image.inc で使う） }
function CsImgHandlePt(const R: TRect; AIdx: Integer): TPoint;
var
  Mx, My: Integer;
begin
  Mx := (R.Left + R.Right) div 2;
  My := (R.Top + R.Bottom) div 2;
  case AIdx of
    0: Result := Point(R.Left, R.Top);
    1: Result := Point(Mx, R.Top);
    2: Result := Point(R.Right, R.Top);
    3: Result := Point(R.Right, My);
    4: Result := Point(R.Right, R.Bottom);
    5: Result := Point(Mx, R.Bottom);
    6: Result := Point(R.Left, R.Bottom);
  else
    Result := Point(R.Left, My);
  end;
end;

{$I uCsheet_format.inc}
{$I uCsheet_draw.inc}
{$I uCsheet_undo.inc}
{$I uCsheet_file.inc}
{$I uCsheet_xlsx.inc}
{$I uCsheet_parts.inc}
{$I uCsheet_icons.inc}
{$I uCsheet_funcdlg.inc}
{$I uCsheet_book.inc}
{$I uCsheet_table.inc}
{$I uCsheet_image.inc}
{$I uCsheet_obj.inc}

initialization
  CsClipFormat := RegisterClipboardFormat('CXSheetCells');
  CsObjClipFormat := RegisterClipboardFormat('CXSheetObject');
  CsColorToRGBHook := @CsheetColorToRGB;


finalization
  CsFreeIcons;

end.
